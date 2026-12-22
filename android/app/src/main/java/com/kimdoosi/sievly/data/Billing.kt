package com.kimdoosi.sievly.data

/**
 * 과금 경계. 갤럭시 스토어 IAP(Samsung IAP SDK) 연동 전 단계로,
 * 상품 ID·상태 구조만 확정하고 실제 결제는 만들지 않는다(허위 결제 금지).
 * 연동 시 이 인터페이스의 구현만 교체한다.
 *
 * 상품: 평생 $39.99(₩49,000) / 연간 $19.99(₩29,000). 주간 구독 없음.
 * 갤럭시 스토어 수익 배분 개발자 80%.
 */
interface BillingRepository {
    val isPro: Boolean
    suspend fun purchase(productId: String): PurchaseResult
    suspend fun restore(): PurchaseResult
}

sealed interface PurchaseResult {
    data object Success : PurchaseResult
    data object Cancelled : PurchaseResult
    /** 스토어 과금이 아직 열리지 않음 — 사용자에게 정직하게 안내한다. */
    data object StoreNotAvailableYet : PurchaseResult
    data class Failed(val message: String) : PurchaseResult
}

object Products {
    const val LIFETIME = "com.kimdoosi.sievly.pro.lifetime"
    const val YEARLY = "com.kimdoosi.sievly.pro.yearly"
}

/**
 * 갤럭시 스토어 출시 전 구현. 어떤 경로로도 Pro를 켜지 않고,
 * 결제가 일어난 것처럼 보이게 하지 않는다.
 */
class GalaxyBillingPendingRepository : BillingRepository {
    override val isPro: Boolean = false
    override suspend fun purchase(productId: String): PurchaseResult =
        PurchaseResult.StoreNotAvailableYet

    override suspend fun restore(): PurchaseResult =
        PurchaseResult.StoreNotAvailableYet
}
