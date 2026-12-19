import Photos
import SwiftUI
import UIKit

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
    @EnvironmentObject private var store: StoreService

    @State private var filter: ReviewFilter = .all
    @State private var category: ScreenshotCategory = .all
    @State private var isSelecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var showingReview = false
    @State private var showingDeleteConfirm = false
    @State private var detailItem: ScreenshotItem?
    @State private var deleteFailed = false

    private let columns = [
        GridItem(.flexible(), spacing: DS.space2),
        GridItem(.flexible(), spacing: DS.space2),
        GridItem(.flexible(), spacing: DS.space2),
    ]

    private var hasAccess: Bool {
        photoLibrary.authorization == .authorized
            || photoLibrary.authorization == .limited
    }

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
            Group {
                if !hasAccess {
                    permissionState
                } else {
                    VStack(spacing: 0) {
                        summaryRow
                        filterBar
                        categoryBar
                        if photoLibrary.authorization == .limited {
                            limitedNote
                        }
                        gridOrEmpty
                    }
                }
            }
            .background(DS.background)
            .navigationTitle("library.title")
            .toolbar {
                if hasAccess {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            isSelecting.toggle()
                            if !isSelecting { selectedIDs.removeAll() }
                        } label: {
                            Text(LocalizedStringKey(
                                isSelecting ? "action.done" : "action.select"
                            ))
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        if isSelecting {
                            Button(role: .destructive) {
                                requestDeleteConfirm()
                            } label: {
                                Text(String(
                                    format: String(localized: "action.delete_count_format"),
                                    selectedIDs.count
                                ))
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
            }
            .safeAreaInset(edge: .bottom) {
                if isSelecting && !selectedIDs.isEmpty {
                    selectionBar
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
                Text(String(
                    format: String(localized: "delete.confirm_message_format"),
                    selectedIDs.count
                ))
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
            #if DEBUG
            .task {
                if DemoSeed.isEnabled && DemoSeed.showsReview {
                    showingReview = true
                }
            }
            #endif
        }
    }

    // MARK: - 머리말·필터

    private var summaryRow: some View {
        HStack(spacing: DS.space2) {
            Text(photoLibrary.storageSummary)
                .font(.subheadline)
                .foregroundStyle(DS.secondary)
                .monospacedDigit()
            if photoLibrary.isMeasuringSize {
                ProgressView()
                    .controlSize(.small)
            }
            Spacer()
        }
        .padding(.horizontal, DS.space4)
        .padding(.top, DS.space2)
        .padding(.bottom, DS.space3)
    }

    private var filterBar: some View {
        Picker("library.filter", selection: $filter) {
            ForEach(ReviewFilter.allCases, id: \.self) { value in
                Text(LocalizedStringKey(value.titleKey)).tag(value)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, DS.space4)
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.space2) {
                ForEach(ScreenshotCategory.allCases) { value in
                    DSChip(
                        titleKey: value.titleKey,
                        isSelected: category == value
                    ) {
                        category = value
                    }
                }
            }
            .padding(.horizontal, DS.space4)
            .padding(.vertical, DS.space3)
        }
    }

    private var limitedNote: some View {
        HStack(spacing: DS.space3) {
            Image(systemName: "info.circle")
                .foregroundStyle(DS.accent)
            Text("library.limited_note")
                .font(.footnote)
                .foregroundStyle(DS.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("library.limited_change") {
                presentLimitedLibraryPicker()
            }
            .font(.footnote.weight(.semibold))
        }
        .padding(DS.space3)
        .dsCard()
        .padding(.horizontal, DS.space4)
        .padding(.bottom, DS.space3)
    }

    // MARK: - 그리드·빈 상태

    @ViewBuilder
    private var gridOrEmpty: some View {
        if filteredItems.isEmpty {
            DSEmptyState(
                systemImage: "checkmark.circle",
                titleKey: photoLibrary.screenshots.isEmpty
                    ? "library.empty" : "library.empty_filtered",
                messageKey: "search.hint"
            )
            .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: DS.space4) {
                    ForEach(filteredItems) { item in
                        ScreenshotCell(
                            item: item,
                            category: ocrService.category(for: item),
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
                                requestDeleteConfirm()
                            }
                        }
                    }
                }
                .padding(.horizontal, DS.space4)
                .padding(.bottom, DS.space6)
            }
        }
    }

    private var permissionState: some View {
        Group {
            if photoLibrary.authorization == .denied
                || photoLibrary.authorization == .restricted {
                DSEmptyState(
                    systemImage: "photo.on.rectangle.angled",
                    titleKey: "library.title",
                    messageKey: "library.no_permission",
                    actionTitleKey: "library.open_settings"
                ) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } else {
                DSEmptyState(
                    systemImage: "photo.on.rectangle.angled",
                    titleKey: "library.title",
                    messageKey: "library.no_permission",
                    actionTitleKey: "library.grant_permission"
                ) {
                    Task { await photoLibrary.requestAuthorization() }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var selectionBar: some View {
        HStack(spacing: DS.space3) {
            Text(String(
                format: String(localized: "library.selected_format"),
                selectedIDs.count
            ))
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            Spacer()
            Button(role: .destructive) {
                requestDeleteConfirm()
            } label: {
                Label("action.delete", systemImage: "trash")
                    .font(.headline)
                    .padding(.horizontal, DS.space4)
                    .frame(height: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(DS.destructive)
        }
        .padding(.horizontal, DS.space4)
        .padding(.vertical, DS.space3)
        .background(.bar)
    }

    // MARK: - 동작

    /// 제한된 접근에서 선택한 사진을 다시 고르는 시스템 화면.
    private func presentLimitedLibraryPicker() {
        guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
              let root = scene.windows.first(where: { $0.isKeyWindow })?
                .rootViewController
        else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: root)
    }

    private func toggleSelection(_ item: ScreenshotItem) {
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }

    /// 무료 삭제 한도(월 50장)를 넘으면 확인창 대신 페이월을 띄운다.
    private func requestDeleteConfirm() {
        if UsageLimits.canDelete(count: selectedIDs.count, isPro: store.isPro) {
            showingDeleteConfirm = true
        } else {
            showingPaywall = true
        }
    }

    private func deleteSelected() async {
        let items = photoLibrary.screenshots.filter { selectedIDs.contains($0.id) }
        guard UsageLimits.canDelete(count: items.count, isPro: store.isPro) else {
            showingPaywall = true
            return
        }
        switch await photoLibrary.delete(items) {
        case .deleted:
            UsageLimits.consumeDeletions(count: items.count, isPro: store.isPro)
            ocrService.purgeCache(for: items.map { $0.id })
            selectedIDs.removeAll()
            isSelecting = false
            photoLibrary.refreshAfterDeletion()
        case .cancelled:
            break // 시스템 확인창 취소는 실패가 아니다.
        case .failed:
            deleteFailed = true
        }
    }
}
