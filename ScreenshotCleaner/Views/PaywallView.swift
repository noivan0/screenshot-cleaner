import StoreKit
import SwiftUI

/// Pro 페이월. 평생(1회 결제)이 전면, 연간(자동갱신)은 앵커 병행.
/// 주간 구독은 없다. 상품 미로드 시 가격은 표시하지 않고 CTA를 끈다.
/// 자동갱신 고지·약관/개인정보 링크·복원을 포함한다(App Review 3.1.2).
struct PaywallView: View {
    @EnvironmentObject private var store: StoreService
    @Environment(\.dismiss) private var dismiss
    @State private var restoreFoundNothing = false
    @State private var selectedPlan: Plan = .lifetime

    private enum Plan {
        case lifetime
        case yearly
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.space6) {
                    header
                    benefits
                    plans
                    notices
                }
                .padding(.horizontal, DS.space4)
                .padding(.top, DS.space2)
                .padding(.bottom, DS.space6)
            }
            .background(DS.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(DS.secondary)
                            .frame(width: 30, height: 30)
                            .background(DS.card)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel(Text("action.close"))
                }
            }
            .safeAreaInset(edge: .bottom) {
                ctaBar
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

    // MARK: - 머리말·혜택

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.space3) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(DS.accent)
                .frame(width: 56, height: 56)
                .background(DS.accentTint)
                .clipShape(RoundedRectangle(cornerRadius: DS.radiusCard))
            Text("paywall.title")
                .font(.title.weight(.bold))
            Text("paywall.subtitle")
                .font(.body)
                .foregroundStyle(DS.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 0) {
            benefitRow(icon: "trash", textKey: "paywall.benefit_delete")
            divider
            benefitRow(icon: "lock.shield", textKey: "paywall.benefit_vault")
            divider
            benefitRow(icon: "text.viewfinder", textKey: "paywall.benefit_search_free")
            divider
            benefitRow(icon: "eye.slash", textKey: "paywall.benefit_privacy")
            divider
            benefitRow(icon: "calendar.badge.clock", textKey: "paywall.benefit_no_weekly")
        }
        .padding(.horizontal, DS.space4)
        .padding(.vertical, DS.space2)
        .dsCard()
    }

    private var divider: some View {
        Divider()
            .padding(.leading, 42)
    }

    private func benefitRow(icon: String, textKey: String) -> some View {
        HStack(spacing: DS.space3) {
            DSRowIcon(systemImage: icon)
            Text(LocalizedStringKey(textKey))
                .font(.subheadline)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, DS.space3)
    }

    // MARK: - 플랜

    private var plans: some View {
        VStack(spacing: DS.space3) {
            planCard(
                plan: .lifetime,
                titleKey: "paywall.lifetime_title",
                priceText: store.lifetimePriceText().map {
                    String(
                        format: String(localized: "paywall.lifetime_price_format"),
                        $0
                    )
                },
                detailKey: "paywall.lifetime_detail",
                badgeKey: "paywall.best_value"
            )
            planCard(
                plan: .yearly,
                titleKey: "paywall.yearly_title",
                priceText: store.yearlyPriceText().map {
                    String(
                        format: String(localized: "paywall.yearly_price_format"),
                        $0
                    )
                },
                detailKey: "paywall.yearly_detail",
                badgeKey: nil
            )
        }
    }

    private func planCard(
        plan: Plan,
        titleKey: String,
        priceText: String?,
        detailKey: String,
        badgeKey: String?
    ) -> some View {
        let isSelected = selectedPlan == plan
        return Button {
            selectedPlan = plan
        } label: {
            HStack(alignment: .center, spacing: DS.space3) {
                Image(systemName: isSelected
                    ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? DS.accent : DS.secondary)
                VStack(alignment: .leading, spacing: DS.space1) {
                    HStack(spacing: DS.space2) {
                        Text(LocalizedStringKey(titleKey))
                            .font(.headline)
                            .foregroundStyle(DS.ink)
                        if let badgeKey {
                            Text(LocalizedStringKey(badgeKey))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(DS.accent)
                                .padding(.horizontal, DS.space2)
                                .frame(height: 20)
                                .background(DS.accentTint)
                                .clipShape(Capsule())
                        }
                    }
                    Text(LocalizedStringKey(detailKey))
                        .font(.footnote)
                        .foregroundStyle(DS.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if store.isLoadingProducts {
                    ProgressView()
                } else if let priceText {
                    // 실제 스토어 가격만 표시한다. 미로드면 가격 없음.
                    Text(priceText)
                        .font(.headline)
                        .foregroundStyle(DS.ink)
                        .monospacedDigit()
                }
            }
            .padding(DS.space4)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusCard))
            .overlay(
                RoundedRectangle(cornerRadius: DS.radiusCard)
                    .strokeBorder(
                        isSelected ? DS.accent : DS.hairline,
                        lineWidth: isSelected ? 2 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 고지·링크

    private var notices: some View {
        VStack(alignment: .leading, spacing: DS.space3) {
            if !store.hasPurchasableProducts && !store.isLoadingProducts {
                Text("paywall.store_unavailable")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
            }
            if let error = store.purchaseError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(DS.destructive)
            }
            if store.isPro {
                Label("paywall.already_pro", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DS.success)
            }
            Text("paywall.disclosure")
                .font(.footnote)
                .foregroundStyle(DS.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.space4) {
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
                if let termsURL = URL(string: "https://kimdoosi.com/sievly/terms") {
                    Link("paywall.terms", destination: termsURL)
                }
                if let privacyURL = URL(string: "https://kimdoosi.com/sievly/privacy") {
                    Link("paywall.privacy_policy", destination: privacyURL)
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(DS.accent)
            if let manageURL = URL(
                string: "https://apps.apple.com/account/subscriptions"
            ) {
                Link("paywall.manage_subscription", destination: manageURL)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DS.accent)
            }
            if restoreFoundNothing {
                Text("paywall.restore_none")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
            }
            Text("paywall.footnote")
                .font(.footnote)
                .foregroundStyle(DS.secondary)
        }
    }

    // MARK: - 하단 CTA

    private var selectedProduct: Product? {
        selectedPlan == .lifetime ? store.lifetimeProduct : store.yearlyProduct
    }

    private var ctaBar: some View {
        VStack(spacing: DS.space2) {
            Button {
                if let product = selectedProduct {
                    Task { await purchaseAndClose(product) }
                }
            } label: {
                Text("paywall.cta")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(selectedProduct == nil && !store.hasPurchasableProducts)
            .opacity(
                selectedProduct == nil && !store.hasPurchasableProducts
                    ? 0.5 : 1
            )
        }
        .padding(.horizontal, DS.space4)
        .padding(.top, DS.space3)
        .padding(.bottom, DS.space2)
        .background(.bar)
    }

    private func purchaseAndClose(_ product: Product) async {
        await store.purchase(product)
        if store.isPro { dismiss() }
    }
}
