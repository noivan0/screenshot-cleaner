import SwiftUI

enum ReviewFilter: String, CaseIterable {
    case all
    case unreviewed
    case kept

    var titleKey: String { "library.filter.\(rawValue)" }
}

/// 스크린샷 목록: 그리드 + 일괄 삭제 + 정리 모드(스와이프 분류) 진입.
struct LibraryView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var ocrService: OCRService

    @State private var filter: ReviewFilter = .all
    @State private var category: ScreenshotCategory = .all
    @State private var isSelecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var showingReview = false
    @State private var showingDeleteConfirm = false
    @State private var detailItem: ScreenshotItem?
    @State private var deleteFailed = false

    private let columns = [
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
    ]

    private var filteredItems: [ScreenshotItem] {
        photoLibrary.screenshots.filter { item in
            switch filter {
            case .all:
                break
            case .unreviewed:
                guard !photoLibrary.isKept(item) else { return false }
            case .kept:
                guard photoLibrary.isKept(item) else { return false }
            }
            if category != .all {
                return ocrService.category(for: item) == category
            }
            return true
        }
    }

    private var unreviewedItems: [ScreenshotItem] {
        photoLibrary.screenshots.filter { !photoLibrary.isKept($0) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 용량 요약
                HStack {
                    Text(photoLibrary.storageSummary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if photoLibrary.isMeasuringSize {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)

                // 분류 필터
                Picker("library.filter", selection: $filter) {
                    ForEach(ReviewFilter.allCases, id: \.self) { value in
                        Text(value.titleKey).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                // 목적별 카테고리 (OCR 색인된 것만 분류됨)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ScreenshotCategory.allCases) { value in
                            Button {
                                category = value
                            } label: {
                                Text(value.titleKey)
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        category == value
                                            ? Color.accentColor
                                            : Color(.systemGray5)
                                    )
                                    .foregroundStyle(
                                        category == value ? .white : .primary
                                    )
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }

                if photoLibrary.authorization != .authorized &&
                    photoLibrary.authorization != .limited {
                    // 권한 없음 안내
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("library.no_permission")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                        Button("library.grant_permission") {
                            Task { await photoLibrary.requestAuthorization() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    Spacer()
                } else if filteredItems.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("library.empty")
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(filteredItems) { item in
                                ScreenshotCell(
                                    item: item,
                                    isKept: photoLibrary.isKept(item),
                                    isSelected: selectedIDs.contains(item.id)
                                )
                                .onTapGesture {
                                    if isSelecting {
                                        toggleSelection(item)
                                    } else {
                                        detailItem = item
                                    }
                                }
                                .contextMenu {
                                    Button("action.keep") {
                                        photoLibrary.markKept(item)
                                    }
                                    Button("action.unkeep") {
                                        photoLibrary.unmarkKept(item)
                                    }
                                    Button("action.delete", role: .destructive) {
                                        selectedIDs = [item.id]
                                        showingDeleteConfirm = true
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }
            }
            .navigationTitle("library.title")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(isSelecting ? "action.done" : "action.select") {
                        isSelecting.toggle()
                        if !isSelecting { selectedIDs.removeAll() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isSelecting {
                        Button {
                            showingDeleteConfirm = true
                        } label: {
                            Text(String(format: String(localized: "action.delete_count_format"), selectedIDs.count))
                        }
                        .disabled(selectedIDs.isEmpty)
                    } else {
                        Button("library.review") {
                            showingReview = true
                        }
                        .disabled(unreviewedItems.isEmpty)
                    }
                }
            }
            .alert("delete.confirm_title", isPresented: $showingDeleteConfirm) {
                Button("action.delete", role: .destructive) {
                    Task { await deleteSelected() }
                }
                Button("action.cancel", role: .cancel) {
                    selectedIDs.removeAll()
                }
            } message: {
                Text(String(format: String(localized: "delete.confirm_message_format"), selectedIDs.count))
            }
            .alert("delete.failed", isPresented: $deleteFailed) {
                Button("action.ok", role: .cancel) {}
            }
            .sheet(isPresented: $showingReview) {
                ReviewView(items: unreviewedItems)
            }
            .sheet(item: $detailItem) { item in
                ScreenshotDetailView(item: item)
            }
            .refreshable {
                await photoLibrary.loadScreenshots()
            }
        }
    }

    private func toggleSelection(_ item: ScreenshotItem) {
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }

    private func deleteSelected() async {
        let items = photoLibrary.screenshots.filter { selectedIDs.contains($0.id) }
        let ok = await photoLibrary.delete(items)
        if ok {
            selectedIDs.removeAll()
            isSelecting = false
            photoLibrary.refreshAfterDeletion()
        } else {
            deleteFailed = true
        }
    }
}
