import Foundation
import StoreKit

/// StoreKit 2 기반 Pro 결제. 상품 ID만 정의하고, App Store Connect에
/// 상품이 만들어지기 전에는 products가 비어 있어도 컴파일·실행된다.
/// (스토어 연결 없이 빌드 가능 — 실제 결제는 $99 가입 + 상품 등록 후.)
@MainActor
final class StoreService: ObservableObject {
    /// App Store Connect 상품 ID. 제출 전 Connect에 동일 ID로 상품을 만든다.
    static let yearlyProductID = "com.kimdoosi.screenshotcleaner.pro.yearly"
    static let lifetimeProductID = "com.kimdoosi.screenshotcleaner.pro.lifetime"

    /// StoreKit에서 가격을 못 가져올 때 화면에 보여줄 정의 가격.
    /// MVP_SPEC·PLAN.md 권고안: 연 ₩29,000 / 평생 ₩49,000.
    static let yearlyFallbackPrice = "₩29,000"
    static let lifetimeFallbackPrice = "₩49,000"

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

    var yearlyProduct: Product? {
        products.first { $0.id == Self.yearlyProductID }
    }

    var lifetimeProduct: Product? {
        products.first { $0.id == Self.lifetimeProductID }
    }

    func yearlyPriceText() -> String {
        yearlyProduct?.displayPrice ?? Self.yearlyFallbackPrice
    }

    func lifetimePriceText() -> String {
        lifetimeProduct?.displayPrice ?? Self.lifetimeFallbackPrice
    }

    /// App Store Connect 상품을 읽는다. 상품이 아직 없으면 빈 배열로 둔다.
    func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            products = try await Product.products(for: [
                Self.yearlyProductID,
                Self.lifetimeProductID,
            ])
        } catch {
            products = []
        }
    }

    /// 현재 보유 권한으로 Pro 여부를 갱신한다.
    func updateEntitlements() async {
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.yearlyProductID ||
               transaction.productID == Self.lifetimeProductID {
                // 구독은 만료 여부를 본다. 평생결제는 만료가 없다.
                if transaction.productID == Self.yearlyProductID {
                    if transaction.expirationDate == nil || transaction.expirationDate! > Date() {
                        pro = true
                    }
                } else {
                    pro = true
                }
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
        do {
            try await AppStore.sync()
            await updateEntitlements()
        } catch {
            purchaseError = String(localized: "store.restore_failed")
        }
    }
}
