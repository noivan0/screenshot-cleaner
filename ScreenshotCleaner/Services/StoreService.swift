import Foundation
import StoreKit

/// StoreKit 2 기반 Pro 결제.
/// - 평생(비소모성)이 전면 상품, 연간(자동갱신)은 앵커 병행. 주간 구독 없음.
/// - 상품 로드 전에는 가격을 표시하지 않는다(폴백 가격 금지 — 오인 방지).
/// - 환불(revocationDate)된 트랜잭션은 권한에서 제외한다.
@MainActor
final class StoreService: ObservableObject {
    /// App Store Connect 상품 ID.
    static let lifetimeProductID = "com.kimdoosi.sievly.pro.lifetime"
    static let yearlyProductID = "com.kimdoosi.sievly.pro.yearly"

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var isLoadingProducts = false
    @Published var purchaseError: String?

    /// 트랜잭션 리스너는 앱 수명 동안 유지된다 (StoreService는 @StateObject).
    private var transactionListener: Task<Void, Never>?

    init() {
        transactionListener = Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await self.updateEntitlements()
                    await transaction.finish()
                }
            }
        }
    }

    var lifetimeProduct: Product? {
        products.first { $0.id == Self.lifetimeProductID }
    }

    var yearlyProduct: Product? {
        products.first { $0.id == Self.yearlyProductID }
    }

    /// 실제 스토어 가격만 돌려준다. 미로드면 nil(화면에 가격 미표시).
    func lifetimePriceText() -> String? {
        #if DEBUG
        // 데모 캡처 전용. 릴리스에서는 실제 스토어 가격만 표시한다.
        if DemoSeed.isEnabled && lifetimeProduct == nil { return Locale.current.language.languageCode?.identifier == "ko" ? "₩49,000" : "$39.99" }
        #endif
        return lifetimeProduct?.displayPrice
    }

    func yearlyPriceText() -> String? {
        #if DEBUG
        if DemoSeed.isEnabled && yearlyProduct == nil { return Locale.current.language.languageCode?.identifier == "ko" ? "₩29,000" : "$19.99" }
        #endif
        return yearlyProduct?.displayPrice
    }

    /// 데모 캡처에서는 상품이 없어도 가격 카드를 활성화해 보여준다.
    var hasPurchasableProducts: Bool {
        #if DEBUG
        if DemoSeed.isEnabled { return true }
        #endif
        return lifetimeProduct != nil || yearlyProduct != nil
    }

    /// App Store Connect 상품을 읽는다. 상품이 아직 없으면 빈 배열로 둔다.
    func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            products = try await Product.products(for: [
                Self.lifetimeProductID,
                Self.yearlyProductID,
            ])
        } catch {
            products = []
        }
    }

    /// 현재 보유 권한으로 Pro 여부를 갱신한다. 환불·만료는 제외한다.
    func updateEntitlements() async {
        var pro = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.productID == Self.lifetimeProductID
                    || transaction.productID == Self.yearlyProductID else { continue }
            // 환불된 거래는 권한을 주지 않는다.
            guard transaction.revocationDate == nil else { continue }
            if transaction.productID == Self.yearlyProductID {
                if let expiration = transaction.expirationDate, expiration > Date() {
                    pro = true
                }
            } else {
                pro = true
            }
        }
        isPro = pro
    }

    func purchase(_ product: Product) async {
        purchaseError = nil
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await updateEntitlements()
                } else {
                    purchaseError = String(localized: "store.purchase_failed")
                }
            case .userCancelled:
                break
            case .pending:
                purchaseError = String(localized: "store.purchase_pending")
            @unknown default:
                break
            }
        } catch {
            purchaseError = String(localized: "store.purchase_failed")
        }
    }

    func restore() async {
        purchaseError = nil
        do {
            try await AppStore.sync()
            await updateEntitlements()
        } catch {
            purchaseError = String(localized: "store.restore_failed")
        }
    }
}
