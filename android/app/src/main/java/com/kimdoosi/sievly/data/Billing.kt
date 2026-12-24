package com.kimdoosi.sievly.data

import android.app.Activity
import android.content.Context
import android.os.Build
import com.gaa.sdk.auth.GaaSignInClient
import com.gaa.sdk.base.StoreEnvironment
import com.gaa.sdk.iap.AcknowledgeParams
import com.gaa.sdk.iap.IapResult
import com.gaa.sdk.iap.PurchaseClient
import com.gaa.sdk.iap.PurchaseClient.ProductType
import com.gaa.sdk.iap.PurchaseClient.ResponseCode
import com.gaa.sdk.iap.PurchaseClientStateListener
import com.gaa.sdk.iap.PurchaseData
import com.gaa.sdk.iap.PurchaseFlowParams
import com.gaa.sdk.iap.PurchasesUpdatedListener
import com.kimdoosi.sievly.BuildConfig
import com.samsung.android.sdk.iap.lib.constants.HelperDefine
import com.samsung.android.sdk.iap.lib.helper.IapHelper
import kotlin.coroutines.resume
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * 과금 경계. 단일 바이너리에서 설치 스토어 기준으로 결제를 분기한다.
 *
 * - 원스토어 설치: 원스토어 IAP SDK v21 (21.04.00)
 * - 갤럭시 스토어 설치: Samsung IAP SDK 6.6.0 (기존 경로 그대로)
 * - 출처 불명(직접 설치·샌드박스 테스트): 원스토어 연결을 먼저 시도하고
 *   닿지 않으면 삼성 경로로 폴백한다. 샌드박스 결제 테스트는 직접 설치한
 *   APK로 진행되므로 이 폴백이 없으면 원스토어 검증 자체가 불가능하다.
 *
 * 상품 ID는 스토어 공통: 평생 ₩49,000 / 연간 ₩29,000. 주간 구독 없음.
 * 평생권은 양쪽 모두 acknowledge만 호출한다(consume 금지 — 호출하면
 * 재구매 가능해지고 소유 조회에서 사라진다). 구독도 동일하다.
 * 원스토어는 구매 후 3일 이내 acknowledge/consume이 없으면 자동 환불된다.
 * 인터넷 권한은 스토어 결제 통신 전용이며, 사진·OCR 데이터는 전송하지 않는다.
 */
interface BillingRepository {
    val isPro: Boolean
    suspend fun refreshEntitlement(): Boolean
    suspend fun purchase(productId: String, activity: Activity?): PurchaseResult
    suspend fun restore(activity: Activity?): PurchaseResult
}

sealed interface PurchaseResult {
    data object Success : PurchaseResult
    data object Cancelled : PurchaseResult
    /** 스토어 결제에 닿지 못함 — 사용자에게 정직하게 안내한다. */
    data object StoreNotAvailableYet : PurchaseResult
    data class Failed(val message: String) : PurchaseResult
}

object Products {
    const val LIFETIME = "com.kimdoosi.sievly.pro.lifetime"
    const val YEARLY = "com.kimdoosi.sievly.pro.yearly"
    val ALL = setOf(LIFETIME, YEARLY)
}

private const val PREFS_NAME = "billing"
private const val KEY_IS_PRO = "is_pro"
private const val GALAXY_INSTALLER = "com.sec.android.app.samsungapps"

/** 설치 스토어 기준으로 결제 구현을 고르는 진입점. */
fun createBillingRepository(context: Context): BillingRepository =
    StoreRoutingBillingRepository(context)

private enum class StoreRoute { ONESTORE, SAMSUNG, UNKNOWN }

private class StoreRoutingBillingRepository(context: Context) : BillingRepository {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val samsung by lazy { SamsungBillingRepository(appContext) }
    private val oneStore by lazy { OneStoreBillingRepository(appContext) }

    override val isPro: Boolean get() = prefs.getBoolean(KEY_IS_PRO, false)

    private fun route(): StoreRoute {
        val storeType = runCatching { StoreEnvironment.getStoreType(appContext) }.getOrNull()
        if (storeType == StoreEnvironment.StoreType.ONESTORE) return StoreRoute.ONESTORE
        val installer = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                appContext.packageManager
                    .getInstallSourceInfo(appContext.packageName).installingPackageName
            } else {
                @Suppress("DEPRECATION")
                appContext.packageManager.getInstallerPackageName(appContext.packageName)
            }
        }.getOrNull()
        return when {
            installer == GALAXY_INSTALLER -> StoreRoute.SAMSUNG
            storeType == StoreEnvironment.StoreType.VENDING ||
                storeType == StoreEnvironment.StoreType.ETC -> StoreRoute.SAMSUNG
            else -> StoreRoute.UNKNOWN
        }
    }

    override suspend fun refreshEntitlement(): Boolean = when (route()) {
        StoreRoute.ONESTORE -> oneStore.refreshEntitlement()
        StoreRoute.SAMSUNG -> samsung.refreshEntitlement()
        StoreRoute.UNKNOWN -> {
            // 어느 스토어에서 샀는지 모르므로 한쪽의 "없음"으로 권한을 지우지 않는다.
            val one = oneStore.queryEntitlement()
            if (one == true) {
                true
            } else {
                val sam = samsung.queryEntitlement()
                when {
                    sam == true -> true
                    one == false && sam == false -> {
                        prefs.edit().putBoolean(KEY_IS_PRO, false).apply()
                        false
                    }
                    else -> isPro // 양쪽 다 닿지 못하면 오프라인 캐시 유지
                }
            }
        }
    }

    override suspend fun purchase(productId: String, activity: Activity?): PurchaseResult =
        when (route()) {
            StoreRoute.ONESTORE -> oneStore.purchase(productId, activity)
            StoreRoute.SAMSUNG -> samsung.purchase(productId, activity)
            StoreRoute.UNKNOWN -> {
                val result = oneStore.purchase(productId, activity)
                if (result == PurchaseResult.StoreNotAvailableYet) {
                    samsung.purchase(productId, activity)
                } else {
                    result
                }
            }
        }

    override suspend fun restore(activity: Activity?): PurchaseResult = when (route()) {
        StoreRoute.ONESTORE -> oneStore.restore(activity)
        StoreRoute.SAMSUNG -> samsung.restore(activity)
        StoreRoute.UNKNOWN -> {
            val result = oneStore.restore(activity)
            if (result == PurchaseResult.Success) result else samsung.restore(activity)
        }
    }
}

class SamsungBillingRepository(context: Context) : BillingRepository {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val iap: IapHelper = IapHelper.getInstance(appContext).apply {
        // 출시 빌드는 PRODUCTION이 기본값. 테스트 모드는 셀러 포털
        // Registering 상태에서 라이선스 테스터로만 검증한다.
        setOperationMode(HelperDefine.OperationMode.OPERATION_MODE_PRODUCTION)
        setShowErrorDialog(false)
    }

    @Volatile
    override var isPro: Boolean = prefs.getBoolean(KEY_IS_PRO, false)
        private set

    private fun setPro(value: Boolean) {
        isPro = value
        prefs.edit().putBoolean(KEY_IS_PRO, value).apply()
    }

    /** 소유 조회. 스토어에 닿지 못하면 null(권한 캐시를 지우지 않기 위함). */
    suspend fun queryEntitlement(): Boolean? = suspendCancellableCoroutine<Boolean?> { cont ->
        val started = iap.getOwnedList(HelperDefine.PRODUCT_TYPE_ALL) { error, owned ->
            val result = if (error.errorCode == IapHelper.IAP_ERROR_NONE) {
                val pro = owned.any { it.itemId in Products.ALL }
                // 미확인 구매는 확인 처리해 환불 자동취소를 막는다.
                val unacked = owned.filter {
                    it.acknowledgedStatus ==
                        HelperDefine.AcknowledgedStatus.NOT_ACKNOWLEDGED
                }
                if (unacked.isNotEmpty()) {
                    iap.acknowledgePurchases(
                        unacked.joinToString(",") { it.purchaseId },
                    ) { _, _ -> }
                }
                pro
            } else {
                null
            }
            if (cont.isActive) cont.resume(result)
        }
        if (!started && cont.isActive) cont.resume(null)
    }

    override suspend fun refreshEntitlement(): Boolean {
        val queried = queryEntitlement()
        if (queried != null) setPro(queried)
        // 스토어에 닿지 못하면 캐시된 권한을 유지한다(오프라인 사용 보장).
        return isPro
    }

    override suspend fun purchase(productId: String, activity: Activity?): PurchaseResult =
        suspendCancellableCoroutine<PurchaseResult> { cont ->
            val started = iap.startPayment(productId, null, null) { error, purchase ->
                val result = when {
                    error.errorCode == IapHelper.IAP_ERROR_NONE && purchase != null -> {
                        setPro(true)
                        iap.acknowledgePurchases(purchase.purchaseId) { _, _ -> }
                        PurchaseResult.Success
                    }
                    error.errorCode == IapHelper.IAP_PAYMENT_IS_CANCELED ->
                        PurchaseResult.Cancelled
                    error.errorCode == IapHelper.IAP_ERROR_ALREADY_PURCHASED -> {
                        setPro(true)
                        PurchaseResult.Success
                    }
                    // 결과 미수신: 구매가 완료됐을 수 있어 소유 목록으로 재확인한다.
                    error.errorCode == IapHelper.IAP_ERROR_CONFIRM_INBOX ->
                        PurchaseResult.StoreNotAvailableYet
                    else -> PurchaseResult.Failed(
                        error.errorString ?: "Billing error ${error.errorCode}",
                    )
                }
                if (cont.isActive) cont.resume(result)
            }
            if (!started && cont.isActive) cont.resume(PurchaseResult.StoreNotAvailableYet)
        }

    override suspend fun restore(activity: Activity?): PurchaseResult {
        val before = isPro
        val after = refreshEntitlement()
        return if (after || before) PurchaseResult.Success
        else PurchaseResult.StoreNotAvailableYet
    }
}

/**
 * 원스토어 IAP SDK v21 연동.
 *
 * 평생권 = 관리형 상품(ProductType.INAPP), 연간 = 구독형 상품(ProductType.SUBS,
 * 결제기간 연간으로 콘솔 등록). 둘 다 acknowledge만 하고 consume은 절대 하지 않는다.
 * 라이선스 키(공개키)는 콘솔 등록 후 발급되므로 빌드 환경변수
 * SIEVLY_ONESTORE_LICENSE_KEY로 주입한다. 비어 있으면 서명 검증 없이 동작한다
 * (공식 가이드상 옵션, 권장). 키를 넣은 뒤 재빌드하면 검증이 켜진다.
 */
class OneStoreBillingRepository(context: Context) : BillingRepository {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Volatile
    override var isPro: Boolean = prefs.getBoolean(KEY_IS_PRO, false)
        private set

    private fun setPro(value: Boolean) {
        isPro = value
        prefs.edit().putBoolean(KEY_IS_PRO, value).apply()
    }

    // 진행 중인 구매 1건. 결과는 PurchasesUpdatedListener로 돌아온다.
    @Volatile
    private var pendingPurchase: ((PurchaseResult) -> Unit)? = null

    private val purchasesListener = PurchasesUpdatedListener { result, purchases ->
        val owned = purchases.orEmpty().filter {
            it.productId in Products.ALL &&
                it.purchaseState == PurchaseData.PurchaseState.PURCHASED
        }
        if (result.isSuccess && owned.isNotEmpty()) {
            setPro(true)
            owned.filter { !it.isAcknowledged }.forEach { acknowledge(it) }
        }
        val callback = pendingPurchase
        pendingPurchase = null
        callback?.invoke(
            when {
                result.isSuccess && owned.isNotEmpty() -> PurchaseResult.Success
                result.responseCode == RESPONSE_USER_CANCELED ->
                    PurchaseResult.Cancelled
                result.responseCode == ResponseCode.RESULT_ITEM_ALREADY_OWNED -> {
                    setPro(true)
                    PurchaseResult.Success
                }
                result.responseCode == ResponseCode.RESULT_NEED_LOGIN ||
                    result.responseCode == ResponseCode.RESULT_NEED_UPDATE ||
                    result.responseCode == ResponseCode.RESULT_SERVICE_UNAVAILABLE ||
                    result.responseCode == ResponseCode.ERROR_SERVICE_DISCONNECTED ->
                    PurchaseResult.StoreNotAvailableYet
                result.isSuccess -> PurchaseResult.StoreNotAvailableYet
                else -> PurchaseResult.Failed(
                    result.message ?: "Billing error ${result.responseCode}",
                )
            },
        )
    }

    private val client: PurchaseClient by lazy {
        PurchaseClient.newBuilder(appContext)
            .setListener(purchasesListener)
            .apply {
                if (BuildConfig.ONESTORE_LICENSE_KEY.isNotBlank()) {
                    setBase64PublicKey(BuildConfig.ONESTORE_LICENSE_KEY)
                }
            }
            .build()
    }

    /** 원스토어 서비스 연결. 성공하면 null, 실패하면 응답 코드를 돌려준다. */
    private suspend fun ensureConnected(): Int? {
        if (client.connectionState == PurchaseClient.ConnectionState.CONNECTED) return null
        return withTimeoutOrNull(CONNECT_TIMEOUT_MS) {
            suspendCancellableCoroutine<Int?> { cont ->
                client.startConnection(object : PurchaseClientStateListener {
                    override fun onSetupFinished(result: IapResult) {
                        if (cont.isActive) {
                            cont.resume(if (result.isSuccess) null else result.responseCode)
                        }
                    }

                    override fun onServiceDisconnected() {
                        // 다음 요청에서 재연결한다.
                    }
                })
            }
        } ?: ResponseCode.ERROR_SERVICE_TIMEOUT
    }

    private suspend fun queryPurchases(
        productType: String,
    ): Pair<IapResult, List<PurchaseData>> =
        suspendCancellableCoroutine<Pair<IapResult, List<PurchaseData>>> { cont ->
        client.queryPurchasesAsync(productType) { result, purchases ->
            if (cont.isActive) cont.resume(result to purchases.orEmpty())
        }
    }

    private fun acknowledge(purchase: PurchaseData) {
        val params = AcknowledgeParams.newBuilder()
            .setPurchaseData(purchase)
            .build()
        client.acknowledgeAsync(params) { _, _ -> }
    }

    /** 소유 조회. 연결·조회 실패 시 null(권한 캐시를 지우지 않기 위함). */
    suspend fun queryEntitlement(): Boolean? {
        if (ensureConnected() != null) return null
        val (inappResult, inapp) = queryPurchases(ProductType.INAPP)
        val (subsResult, subs) = queryPurchases(ProductType.SUBS)
        if (!inappResult.isSuccess || !subsResult.isSuccess) return null
        val owned = (inapp + subs).filter {
            it.productId in Products.ALL &&
                it.purchaseState == PurchaseData.PurchaseState.PURCHASED
        }
        // 3일 이내 미확인 구매는 자동 환불되므로 조회 시점에 확인 처리한다.
        owned.filter { !it.isAcknowledged }.forEach { acknowledge(it) }
        return owned.isNotEmpty()
    }

    override suspend fun refreshEntitlement(): Boolean {
        val queried = queryEntitlement()
        if (queried != null) setPro(queried)
        return isPro
    }

    override suspend fun purchase(productId: String, activity: Activity?): PurchaseResult {
        if (activity == null) return PurchaseResult.StoreNotAvailableYet
        val type = if (productId == Products.YEARLY) ProductType.SUBS else ProductType.INAPP

        var connectError = ensureConnected()
        if (connectError == ResponseCode.RESULT_NEED_UPDATE) {
            if (launchUpdateOrInstall(activity)) connectError = ensureConnected()
        }
        if (connectError != null) return PurchaseResult.StoreNotAvailableYet

        // 이미 로그인돼 있으면 조용히 붙고, 아니면 구매 흐름에서 로그인 요구가 온다.
        silentSignIn(activity)

        var result = launchPurchase(activity, productId, type)
        if (result == PurchaseResult.StoreNotAvailableYet) {
            // 로그인 필요/모듈 업데이트 필요일 수 있어 한 번씩 해소 후 재시도한다.
            if (launchSignIn(activity)) {
                result = launchPurchase(activity, productId, type)
            }
        }
        return result
    }

    private suspend fun launchPurchase(
        activity: Activity,
        productId: String,
        productType: String,
    ): PurchaseResult = withContext(Dispatchers.Main) {
        suspendCancellableCoroutine<PurchaseResult> { cont ->
            pendingPurchase = { result -> if (cont.isActive) cont.resume(result) }
            cont.invokeOnCancellation { pendingPurchase = null }
            val params = PurchaseFlowParams.newBuilder()
                .setProductId(productId)
                .setProductType(productType)
                .setQuantity(1)
                .build()
            val launched = client.launchPurchaseFlow(activity, params)
            if (!launched.isSuccess) {
                // 동기 실패는 리스너로 오지 않는다.
                pendingPurchase = null
                if (cont.isActive) {
                    cont.resume(
                        when (launched.responseCode) {
                            RESPONSE_USER_CANCELED -> PurchaseResult.Cancelled
                            ResponseCode.RESULT_ITEM_ALREADY_OWNED -> {
                                setPro(true)
                                PurchaseResult.Success
                            }
                            ResponseCode.RESULT_NEED_LOGIN,
                            ResponseCode.RESULT_NEED_UPDATE,
                            ResponseCode.RESULT_SERVICE_UNAVAILABLE,
                            ResponseCode.ERROR_SERVICE_DISCONNECTED,
                            -> PurchaseResult.StoreNotAvailableYet
                            else -> PurchaseResult.Failed(
                                launched.message
                                    ?: "Billing error ${launched.responseCode}",
                            )
                        },
                    )
                }
            }
        }
    }

    private suspend fun silentSignIn(activity: Activity): Boolean =
        withTimeoutOrNull(CONNECT_TIMEOUT_MS) {
            suspendCancellableCoroutine<Boolean> { cont ->
                GaaSignInClient.getClient(activity).silentSignIn { result ->
                    if (cont.isActive) cont.resume(result.isSuccessful)
                }
            }
        } ?: false

    private suspend fun launchSignIn(activity: Activity): Boolean =
        withContext(Dispatchers.Main) {
            suspendCancellableCoroutine<Boolean> { cont ->
                GaaSignInClient.getClient(activity).launchSignInFlow(activity) { result ->
                    if (cont.isActive) cont.resume(result.isSuccessful)
                }
            }
        }

    private suspend fun launchUpdateOrInstall(activity: Activity): Boolean =
        withContext(Dispatchers.Main) {
            suspendCancellableCoroutine<Boolean> { cont ->
                client.launchUpdateOrInstallFlow(activity) { result ->
                    if (cont.isActive) cont.resume(result.isSuccess)
                }
            }
        }

    override suspend fun restore(activity: Activity?): PurchaseResult {
        if (activity != null) silentSignIn(activity)
        var queried = queryEntitlement()
        if (queried == null && activity != null && launchSignIn(activity)) {
            queried = queryEntitlement()
        }
        if (queried != null) setPro(queried)
        return if (isPro) PurchaseResult.Success
        else PurchaseResult.StoreNotAvailableYet
    }

    private companion object {
        const val CONNECT_TIMEOUT_MS = 10_000L

        // 공식 레퍼런스의 USER_CANCELED(값 1). SDK 21.04.00 상수로는 노출되지 않는다.
        const val RESPONSE_USER_CANCELED = 1
    }
}
