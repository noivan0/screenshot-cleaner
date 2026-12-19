import SwiftUI

/// 설정: Pro 상태, 무료 삭제 잔량, 개인정보 안내, 복원.
struct SettingsView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var store: StoreService

    var body: some View {
        NavigationStack {
            List {
                Section {
                    proCard
                        .listRowInsets(EdgeInsets(
                            top: DS.space3, leading: DS.space4,
                            bottom: DS.space3, trailing: DS.space4
                        ))
                    if !store.isPro {
                        HStack(spacing: DS.space3) {
                            DSRowIcon(systemImage: "trash")
                            Text("settings.delete_free")
                            Spacer()
                            Text(String(
                                format: String(localized: "settings.delete_free_format"),
                                UsageLimits.deletionsRemainingThisMonth,
                                UsageLimits.freeDeletionsPerMonth
                            ))
                            .foregroundStyle(DS.secondary)
                            .monospacedDigit()
                        }
                    }
                }

                Section("settings.storage_title") {
                    HStack(spacing: DS.space3) {
                        DSRowIcon(systemImage: "photo.on.rectangle")
                        Text("settings.screenshots")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: DS.space2)
                        Text(photoLibrary.storageSummary)
                            .foregroundStyle(DS.secondary)
                            .monospacedDigit()
                            .font(.subheadline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }

                Section("settings.about_title") {
                    Text("settings.about_body")
                        .font(.subheadline)
                        .foregroundStyle(DS.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Section("settings.privacy_title") {
                    Text("settings.privacy_body")
                        .font(.subheadline)
                        .foregroundStyle(DS.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let privacyURL = URL(string: "https://kimdoosi.com/sievly/privacy") {
                        Link(destination: privacyURL) {
                            linkRow(
                                icon: "hand.raised",
                                titleKey: "paywall.privacy_policy"
                            )
                        }
                    }
                    if let termsURL = URL(string: "https://kimdoosi.com/sievly/terms") {
                        Link(destination: termsURL) {
                            linkRow(
                                icon: "doc.text",
                                titleKey: "paywall.terms"
                            )
                        }
                    }
                }

                Section {
                    Button {
                        Task { await store.restore() }
                    } label: {
                        HStack(spacing: DS.space3) {
                            DSRowIcon(systemImage: "arrow.counterclockwise")
                            Text("settings.restore")
                                .foregroundStyle(DS.ink)
                        }
                    }
                    if let error = store.purchaseError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(DS.destructive)
                    }
                }

                Section {
                    HStack {
                        Text("settings.version")
                            .foregroundStyle(DS.secondary)
                        Spacer()
                        Text(versionString)
                            .foregroundStyle(DS.secondary)
                            .monospacedDigit()
                    }
                    .font(.subheadline)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.bottom, 96, for: .scrollContent)
            .background(DS.background)
            .navigationTitle("settings.title")
        }
    }

    private var proCard: some View {
        HStack(spacing: DS.space3) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(DS.accent)
                .frame(width: 48, height: 48)
                .background(DS.accentTint)
                .clipShape(RoundedRectangle(cornerRadius: DS.radiusThumb))
            VStack(alignment: .leading, spacing: DS.space1) {
                HStack(spacing: DS.space2) {
                    Text("settings.pro_status")
                        .font(.headline)
                    if store.isPro {
                        Label("settings.pro_active", systemImage: "checkmark.seal.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(DS.success)
                    }
                }
                Text("settings.pro_card_body")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !store.isPro {
                Button("settings.upgrade") {
                    showingPaywall = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, DS.space4)
                .frame(height: 36)
                .background(DS.accentFill)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            }
        }
    }

    private func linkRow(icon: String, titleKey: String) -> some View {
        HStack(spacing: DS.space3) {
            DSRowIcon(systemImage: icon)
            Text(LocalizedStringKey(titleKey))
                .foregroundStyle(DS.ink)
            Spacer()
            Image(systemName: "arrow.up.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(DS.secondary)
        }
    }

    private var versionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
