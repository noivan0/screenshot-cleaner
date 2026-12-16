import SwiftUI

/// Pro 페이월. 주간 구독은 없다 (차별화의 핵심).
/// 가격: 연 ₩29,000 / 평생 ₩49,000.
/// StoreKit 상품이 로드되면 실제 표시 가격을 쓰고, 아니면 정의 가격을 보여준다.
struct PaywallView: View {
    @EnvironmentObject private var store: StoreService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("paywall.title")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        Text("paywall.subtitle")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        PaywallBenefitRow(
                            icon: "text.viewfinder",
                            textKey: "paywall.benefit_ocr"
                        )
                        PaywallBenefitRow(
                            icon: "photo.on.rectangle",
                            textKey: "paywall.benefit_free"
                        )
                        PaywallBenefitRow(
                            icon: "eye.slash",
                            textKey: "paywall.benefit_privacy"
                        )
                        PaywallBenefitRow(
                            icon: "calendar.badge.clock",
                            textKey: "paywall.benefit_no_weekly"
                        )
                    }

                    // 연간
                    PaywallPlanCard(
                        titleKey: "paywall.yearly_title",
                        priceText: store.yearlyPriceText(),
                        detailKey: "paywall.yearly_detail",
                        isLoading: store.isLoadingProducts,
                        action: {
                            if let product = store.yearlyProduct {
                                Task { await store.purchase(product) }
                            }
                        },
                        isDisabled: store.yearlyProduct == nil
                    )

                    // 평생
                    PaywallPlanCard(
                        titleKey: "paywall.lifetime_title",
                        priceText: store.lifetimePriceText(),
                        detailKey: "paywall.lifetime_detail",
                        isLoading: store.isLoadingProducts,
                        action: {
                            if let product = store.lifetimeProduct {
                                Task { await store.purchase(product) }
                            }
                        },
                        isDisabled: store.lifetimeProduct == nil
                    )

                    if store.yearlyProduct == nil && store.lifetimeProduct == nil {
                        Text("paywall.store_unavailable")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if let error = store.purchaseError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    if store.isPro {
                        Label("paywall.already_pro", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }

                    Button("paywall.restore") {
                        Task { await store.restore() }
                    }
                    .font(.footnote)

                    Text("paywall.footnote")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("action.close") { dismiss() }
                }
            }
        }
    }
}

private struct PaywallBenefitRow: View {
    let icon: String
    let textKey: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            Text(textKey)
                .font(.subheadline)
        }
    }
}

private struct PaywallPlanCard: View {
    let titleKey: String
    let priceText: String
    let detailKey: String
    let isLoading: Bool
    let action: () -> Void
    let isDisabled: Bool

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(titleKey)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(detailKey)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isLoading {
                    ProgressView()
                } else {
                    Text(priceText)
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.6 : 1)
    }
}
