package com.kimdoosi.sievly.data

import android.content.Context
import com.samsung.android.sdk.iap.lib.constants.HelperDefine
import com.samsung.android.sdk.iap.lib.helper.IapHelper
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * 과금 경계. 갤럭시 스토어 Samsung IAP SDK 6.6.0 연동.
 *
 * 상품: 평생 $39.99 / 연간 $19.99. 주간 구독 없음.
 * 평생권은 item 타입으로 등록하고 acknowledge만 호출한다(consume 금지 —
 * 호출하면 재구매 가능해진다). 구독도 동일하게 acknowledge만 한다.
 * 인터넷 권한은 스토어 결제 통신 전용이며, 사진·OCR 데이터는 전송하지 않는다.
 */
interface BillingRepository {
    val isPro: Boolean
    suspend fun refreshEntitlement(): Boolean
    suspend fun purchase(productId: String): PurchaseResult
    suspend fun restore(): PurchaseResult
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
}

class SamsungBillingRepository(context: Context) : BillingRepository {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("billing", Context.MODE_PRIVATE)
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

    override suspend fun refreshEntitlement(): Boolean =
        suspendCancellableCoroutine { cont ->
            val started = iap.getOwnedList(HelperDefine.PRODUCT_TYPE_ALL) { error, owned ->
                if (error.errorCode == IapHelper.IAP_ERROR_NONE) {
                    val pro = owned.any {
                        it.itemId == Products.LIFETIME || it.itemId == Products.YEARLY
                    }
                    setPro(pro)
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
                }
                // 스토어에 닿지 못하면 캐시된 권한을 유지한다(오프라인 사용 보장).
                if (cont.isActive) cont.resume(isPro)
            }
            if (!started && cont.isActive) cont.resume(isPro)
        }

    override suspend fun purchase(productId: String): PurchaseResult =
        suspendCancellableCoroutine { cont ->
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

    override suspend fun restore(): PurchaseResult {
        val before = isPro
        val after = refreshEntitlement()
        return if (after || before) PurchaseResult.Success
        else PurchaseResult.StoreNotAvailableYet
    }

    private companion object {
        const val KEY_IS_PRO = "is_pro"
    }
}
