import SwiftUI

/// 정리 모드: 카드를 한 장씩 스와이프로 분류한다.
/// - 오른쪽 스와이프: 보관 (기기 내 표시만, 사진은 그대로)
/// - 왼쪽 스와이프: 삭제 대기 목록에 추가 (확정 버튼에서 시스템 확인 후 실제 삭제)
/// - 위로 스와이프 / 건너뛰기: 다음 장
struct ReviewView: View {
    let items: [ScreenshotItem]
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var ocrService: OCRService
    @EnvironmentObject private var store: StoreService
    @Environment(\.dismiss) private var dismiss

    @State private var index = 0
    @State private var dragOffset: CGSize = .zero
    @State private var pendingDeleteIDs: [String] = []
    @State private var showingDeleteConfirm = false
    @State private var deleteFailed = false
    @State private var showingPaywall = false
    @State private var currentImage: UIImage?

    private var currentItem: ScreenshotItem? {
        guard index < items.count else { return nil }
        return items[index]
    }

    private var remainingCount: Int {
        max(0, items.count - index)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let item = currentItem {
                    Text(String(format: String(localized: "review.remaining_format"), remainingCount))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    ZStack {
                        Color(.systemGray6)
                        if let currentImage {
                            Image(uiImage: currentImage)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } else {
                            ProgressView()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .rotationEffect(.degrees(Double(dragOffset.width / 20)))
                    .offset(dragOffset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                dragOffset = value.translation
                            }
                            .onEnded { value in
                                handleSwipe(value.translation, for: item)
                            }
                    )
                    .task(id: item.id) {
                        currentImage = nil
                        dragOffset = .zero
                        currentImage = await photoLibrary.fullImage(for: item)
                    }

                    // 스와이프 방향 안내
                    HStack(spacing: 24) {
                        Label("review.swipe_delete", systemImage: "trash")
                        Label("review.swipe_keep", systemImage: "bookmark")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                    HStack(spacing: 16) {
                        Button("review.delete") {
                            pendingDeleteIDs.append(item.id)
                            advance()
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)

                        Button("review.skip") {
                            advance()
                        }
                        .buttonStyle(.bordered)

                        Button("review.keep") {
                            photoLibrary.markKept(item)
                            advance()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.green)
                    Text("review.done")
                        .font(.headline)
                    if !pendingDeleteIDs.isEmpty {
                        Text(String(format: String(localized: "review.pending_delete_format"), pendingDeleteIDs.count))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                // 삭제 확정 바
                if !pendingDeleteIDs.isEmpty {
                    Button {
                        if UsageLimits.canDelete(count: pendingDeleteIDs.count, isPro: store.isPro) {
                            showingDeleteConfirm = true
                        } else {
                            showingPaywall = true
                        }
                    } label: {
                        Text(String(format: String(localized: "review.confirm_delete_format"), pendingDeleteIDs.count))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .padding(.horizontal)
                }
            }
            .padding()
            .navigationTitle("review.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("action.done") { dismiss() }
                }
            }
            .alert("delete.confirm_title", isPresented: $showingDeleteConfirm) {
                Button("action.delete", role: .destructive) {
                    Task { await deletePending() }
                }
                Button("action.cancel", role: .cancel) {}
            } message: {
                Text(String(format: String(localized: "delete.confirm_message_format"), pendingDeleteIDs.count))
            }
            .alert("delete.failed", isPresented: $deleteFailed) {
                Button("action.ok", role: .cancel) {}
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
        }
    }

    private func advance() {
        dragOffset = .zero
        index += 1
    }

    private func handleSwipe(_ translation: CGSize, for item: ScreenshotItem) {
        if translation.width < -120 {
            pendingDeleteIDs.append(item.id)
            advance()
        } else if translation.width > 120 {
            photoLibrary.markKept(item)
            advance()
        } else if translation.height < -120 {
            advance()
        } else {
            dragOffset = .zero
        }
    }

    private func deletePending() async {
        let items = photoLibrary.screenshots.filter { pendingDeleteIDs.contains($0.id) }
        guard UsageLimits.canDelete(count: items.count, isPro: store.isPro) else {
            showingPaywall = true
            return
        }
        switch await photoLibrary.delete(items) {
        case .deleted:
            UsageLimits.consumeDeletions(count: items.count, isPro: store.isPro)
            ocrService.purgeCache(for: items.map { $0.id })
            pendingDeleteIDs.removeAll()
            photoLibrary.refreshAfterDeletion()
            dismiss()
        case .cancelled:
            break
        case .failed:
            deleteFailed = true
        }
    }
}
