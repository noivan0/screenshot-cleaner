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
                    HStack {
                        Text("settings.pro_status")
                        Spacer()
                        if store.isPro {
                            Label("settings.pro_active", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        } else {
                            Button("settings.upgrade") {
                                showingPaywall = true
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    if !store.isPro {
                        HStack {
                            Text("settings.delete_free")
                            Spacer()
                            Text(String(format: String(localized: "settings.delete_free_format"), UsageLimits.deletionsRemainingThisMonth, UsageLimits.freeDeletionsPerMonth))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("settings.about_title") {
                    Text("settings.about_body")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Section("settings.storage_title") {
                    HStack {
                        Text("settings.screenshots")
                        Spacer()
                        Text(photoLibrary.storageSummary)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("settings.privacy_title") {
                    Text("settings.privacy_body")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let privacyURL = URL(string: "https://kimdoosi.com/sievly/privacy") {
                        Link("paywall.privacy_policy", destination: privacyURL)
                    }
                    if let termsURL = URL(string: "https://kimdoosi.com/sievly/terms") {
                        Link("paywall.terms", destination: termsURL)
                    }
                }

                Section {
                    Button("settings.restore") {
                        Task { await store.restore() }
                    }
                    if let error = store.purchaseError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    HStack {
                        Text("settings.version")
                        Spacer()
                        Text(versionString)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("settings.title")
        }
    }

    private var versionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
