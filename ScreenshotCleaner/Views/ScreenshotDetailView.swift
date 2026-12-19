import SwiftUI

/// 스크린샷 상세: 원본 이미지 + 날짜 + OCR 텍스트 + 삭제/보관.
struct ScreenshotDetailView: View {
    let item: ScreenshotItem
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var ocrService: OCRService
    @EnvironmentObject private var store: StoreService
    @Environment(\.dismiss) private var dismiss

    @State private var fullImage: UIImage?
    @State private var ocrText: String?
    @State private var isRecognizing = false
    @State private var showingDeleteConfirm = false
    @State private var deleteFailed = false
    @State private var showingPaywall = false
    @State private var recognizeFailed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ZStack {
                        Color(.systemGray6)
                        if let fullImage {
                            Image(uiImage: fullImage)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } else {
                            ProgressView()
                                .frame(height: 300)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.shortDateString)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(String(format: String(localized: "detail.size_format"), item.pixelWidth, item.pixelHeight))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let category = ocrService.category(for: item) {
                            Text(LocalizedStringKey(category.titleKey))
                                .font(.subheadline)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color(.systemGray5))
                                .clipShape(Capsule())
                        }
                    }

                    Divider()

                    Text("detail.ocr_title")
                        .font(.headline)
                    if let ocrText {
                        if ocrText.isEmpty {
                            Text("detail.ocr_empty")
                                .foregroundStyle(.secondary)
                        } else {
                            Text(ocrText)
                                .font(.body)
                                .textSelection(.enabled)
                        }
                    } else if isRecognizing {
                        ProgressView()
                    } else {
                        Button("detail.recognize") {
                            Task { await recognize() }
                        }
                        .buttonStyle(.bordered)
                    }

                    HStack(spacing: 12) {
                        Button(role: .destructive) {
                            if UsageLimits.canDelete(count: 1, isPro: store.isPro) {
                                showingDeleteConfirm = true
                            } else {
                                showingPaywall = true
                            }
                        } label: {
                            Label("action.delete", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            if photoLibrary.isKept(item) {
                                photoLibrary.unmarkKept(item)
                            } else {
                                photoLibrary.markKept(item)
                            }
                        } label: {
                            Label(
                                LocalizedStringKey(photoLibrary.isKept(item) ? "action.unkeep" : "action.keep"),
                                systemImage: "bookmark"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
            }
            .navigationTitle("detail.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("action.done") { dismiss() }
                }
            }
            .task {
                fullImage = await photoLibrary.fullImage(for: item)
                ocrText = ocrService.cachedText(for: item.id)
            }
            .alert("delete.confirm_title", isPresented: $showingDeleteConfirm) {
                Button("action.delete", role: .destructive) {
                    Task {
                        switch await photoLibrary.delete([item]) {
                        case .deleted:
                            UsageLimits.consumeDeletions(count: 1, isPro: store.isPro)
                            ocrService.purgeCache(for: [item.id])
                            photoLibrary.refreshAfterDeletion()
                            dismiss()
                        case .cancelled:
                            break
                        case .failed:
                            deleteFailed = true
                        }
                    }
                }
                Button("action.cancel", role: .cancel) {}
            } message: {
                Text("delete.confirm_message_single")
            }
            .alert("delete.failed", isPresented: $deleteFailed) {
                Button("action.ok", role: .cancel) {}
            }
            .alert("ocr.failed", isPresented: $recognizeFailed) {
                Button("action.ok", role: .cancel) {}
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
        }
    }

    private func recognize() async {
        isRecognizing = true
        defer { isRecognizing = false }
        do {
            ocrText = try await ocrService.recognize(item, allowNetwork: true)
        } catch {
            recognizeFailed = true
        }
    }
}
