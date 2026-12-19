import StoreKit
import SwiftUI

/// Pro 페이월. 평생(1회 결제)이 전면, 연간(자동갱신)은 앵커 병행.
/// 주간 구독은 없다. 상품 미로드 시 가격은 표시하지 않고 버튼을 끈다.
/// 자동갱신 고지·약관/개인정보 링크·복원을 포함한다(App Review 3.1.2).
struct PaywallView: View {
    @EnvironmentObject private var store: StoreService
    @Environment(\.dismiss) private var dismiss
    @State private var restoreFoundNothing = false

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
                            icon: "trash",
                            textKey: "paywall.benefit_delete"
                        )
                        PaywallBenefitRow(
                            icon: "lock.shield",
                            textKey: "paywall.benefit_vault"
                        )
                        PaywallBenefitRow(
                            icon: "text.viewfinder",
                            textKey: "paywall.benefit_search_free"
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

                    // 평생 — 전면 상품
                    PaywallPlanCard(
                        titleKey: "paywall.lifetime_title",
                        priceText: store.lifetimePriceText().map {
                            String(
                                format: String(localized: "paywall.lifetime_price_format"),
                                $0
                            )
                        },
                        detailKey: "paywall.lifetime_detail",
                        isLoading: store.isLoadingProducts,
                        isHighlighted: true,
                        action: {
                            if let product = store.lifetimeProduct {
                                Task { await purchaseAndClose(product) }
                            }
                        },
                        isDisabled: store.lifetimeProduct == nil && !store.hasPurchasableProducts
                    )

                    // 연간 — 앵커
                    PaywallPlanCard(
                        titleKey: "paywall.yearly_title",
                        priceText: store.yearlyPriceText().map {
                            String(
                                format: String(localized: "paywall.yearly_price_format"),
                                $0
                            )
                        },
                        detailKey: "paywall.yearly_detail",
                        isLoading: store.isLoadingProducts,
                        isHighlighted: false,
                        action: {
                            if let product = store.yearlyProduct {
                                Task { await purchaseAndClose(product) }
                            }
                        },
                        isDisabled: store.yearlyProduct == nil && !store.hasPurchasableProducts
                    )

                    if !store.hasPurchasableProducts
                        && !store.isLoadingProducts {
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

                    // 자동갱신 고지
                    Text("paywall.disclosure")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 16) {
                        Button("paywall.restore") {
                            Task {
                                await store.restore()
                                if store.isPro {
                                    dismiss()
                                } else if store.purchaseError == nil {
                                    restoreFoundNothing = true
                                }
                            }
                        }
                        if let manageURL = URL(
                            string: "https://apps.apple.com/account/subscriptions"
                        ) {
                            Link("paywall.manage_subscription",
                                 destination: manageURL)
                        }
                        if let termsURL = URL(string: "https://kimdoosi.com/sievly/terms") {
                            Link("paywall.terms", destination: termsURL)
                        }
                        if let privacyURL = URL(string: "https://kimdoosi.com/sievly/privacy") {
                            Link("paywall.privacy_policy", destination: privacyURL)
                        }
                    }
                    .font(.footnote)

                    if restoreFoundNothing {
                        Text("paywall.restore_none")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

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
            .task {
                if store.products.isEmpty {
                    await store.loadProducts()
                }
            }
            .onChange(of: store.isPro) { _, isPro in
                if isPro { dismiss() }
            }
        }
    }

    private func purchaseAndClose(_ product: Product) async {
        await store.purchase(product)
        if store.isPro { dismiss() }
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
            Text(LocalizedStringKey(textKey))
                .font(.subheadline)
        }
    }
}

private struct PaywallPlanCard: View {
    let titleKey: String
    let priceText: String?
    let detailKey: String
    let isLoading: Bool
    let isHighlighted: Bool
    let action: () -> Void
    let isDisabled: Bool

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(LocalizedStringKey(titleKey))
                            .font(.headline)
                            .foregroundStyle(.primary)
                        if isHighlighted {
                            Text("paywall.best_value")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.accentColor)
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                    }
                    Text(LocalizedStringKey(detailKey))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isLoading {
                    ProgressView()
                } else if let priceText {
                    // 실제 스토어 가격만 표시한다. 미로드면 가격 없음.
                    Text(priceText)
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isHighlighted ? Color.accentColor : Color.clear,
                            lineWidth: 2)
            )
        }
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.6 : 1)
    }
}
