import Photos
import SwiftUI
import UIKit

/// 비슷한 사진·큰 파일 정리 화면.
/// 자동으로 지우지 않는다 — 고른 사진은 아래 검토 바에서 한 번 더 확인한 뒤에만
/// PhotoLibraryService 경유로 삭제된다(시스템 확인창 포함).
struct DuplicatesView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var ocrService: OCRService
    @EnvironmentObject private var store: StoreService
    @StateObject private var engine = DuplicateEngine()

    @State private var selectedIDs: Set<String> = []
    @State private var showingDeleteConfirm = false
    @State private var showingQuotaAlert = false
    @State private var deleteFailed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                content
                if !selectedIDs.isEmpty {
                    reviewBar
                }
            }
            .navigationTitle("duplicates.title")
            .alert("duplicates.confirm_title", isPresented: $showingDeleteConfirm) {
                Button("action.delete", role: .destructive) {
                    Task { await deleteSelected() }
                }
                Button("action.cancel", role: .cancel) {}
            } message: {
                Text(String(
                    format: String(localized: "duplicates.confirm_message_format"),
                    selectedIDs.count,
                    ByteCountFormatter.string(
                        fromByteCount: selectedBytes,
                        countStyle: .file
                    )
                ))
            }
            .alert("duplicates.quota_title", isPresented: $showingQuotaAlert) {
                Button("paywall.upgrade") { showingPaywall = true }
                Button("action.cancel", role: .cancel) {}
            } message: {
                Text(String(
                    format: String(localized: "duplicates.quota_message_format"),
                    UsageLimits.deletionsRemainingThisMonth
                ))
            }
            .alert("delete.failed", isPresented: $deleteFailed) {
                Button("action.ok", role: .cancel) {}
            }
            .task {
                #if DEBUG
                if DemoSeed.isEnabled && DemoSeed.runsDuplicateScan
                    && engine.phase == .idle {
                    let demo = DemoSeed.duplicateEntries()
                    engine.seedDemoResults(
                        groups: demo.groups, largeFiles: demo.largeFiles
                    )
                }
                #endif
            }
            .onChange(of: engine.scanGeneration) { _, _ in
                // 스캔이 끝나면 대표·즐겨찾기를 뺀 나머지를 기본 선택으로 잡는다.
                selectedIDs = engine.suggestedDeletionIDs
            }
        }
    }

    // MARK: - 머리말·상태

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if engine.phase != .done {
                Text("duplicates.subtitle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if engine.phase == .scanning {
                ProgressView(value: engine.progress)
                Text(String(
                    format: String(localized: "duplicates.scanning_format"),
                    engine.scannedCount,
                    engine.totalCount
                ))
                .font(.footnote)
                .foregroundStyle(.secondary)
                Button("action.cancel", role: .cancel) {
                    engine.cancelScan()
                }
                .buttonStyle(.bordered)
            } else {
                HStack(spacing: 12) {
                    Button(LocalizedStringKey(engine.phase == .done ? "duplicates.rescan" : "duplicates.scan")) {
                        engine.scan()
                    }
                    .buttonStyle(.borderedProminent)

                    if engine.phase == .done && !engine.groups.isEmpty {
                        Button("duplicates.select_suggested") {
                            selectedIDs = engine.suggestedDeletionIDs
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            if engine.phase == .done {
                Text(summaryText)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                if engine.skippedCount > 0 {
                    Text(String(
                        format: String(localized: "duplicates.skipped_format"),
                        engine.skippedCount
                    ))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    private var summaryText: String {
        let groupsText = String(
            format: String(localized: "duplicates.groups_format"),
            engine.groups.count
        )
        let bytesText = String(
            format: String(localized: "duplicates.reclaimable_format"),
            ByteCountFormatter.string(
                fromByteCount: engine.totalReclaimableBytes,
                countStyle: .file
            )
        )
        return "\(groupsText) · \(bytesText)"
    }

    // MARK: - 목록

    @ViewBuilder
    private var content: some View {
        if photoLibrary.authorization != .authorized
            && photoLibrary.authorization != .limited {
            // 권한이 없으면 "정리할 사진 없음"으로 오인시키지 않는다.
            Spacer()
            Image(systemName: "photo.on.rectangle.angled")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("duplicates.no_permission")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.top, 8)
            if photoLibrary.authorization == .denied
                || photoLibrary.authorization == .restricted {
                Button("library.open_settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
            } else {
                Button("library.grant_permission") {
                    Task { await photoLibrary.requestAuthorization() }
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
            }
            Spacer()
        } else if engine.phase == .done && engine.groups.isEmpty && engine.largeFiles.isEmpty {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(.green)
            Text("duplicates.empty_title")
                .font(.headline)
                .padding(.top, 8)
            Text("duplicates.empty_body")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Spacer()
        } else {
            List {
                if !engine.groups.isEmpty {
                    Section("duplicates.similar_section") {
                        ForEach(engine.groups) { group in
                            groupRow(group)
                        }
                    }
                }
                if !engine.largeFiles.isEmpty {
                    Section {
                        ForEach(engine.largeFiles) { item in
                            largeFileRow(item)
                        }
                    } header: {
                        Text("duplicates.large_section")
                    } footer: {
                        Text("duplicates.large_hint")
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    private func groupRow(_ group: DuplicateEngine.SimilarGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(String(
                    format: String(localized: "duplicates.group_count_format"),
                    group.items.count
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                Spacer()
                Text(ByteCountFormatter.string(
                    fromByteCount: group.reclaimableBytes,
                    countStyle: .file
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(group.items) { item in
                        candidateCell(item, isKeeper: item.id == group.keeperID)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.vertical, 4)
    }

    private func candidateCell(
        _ item: DuplicateEngine.PhotoCandidate,
        isKeeper: Bool
    ) -> some View {
        let isSelected = selectedIDs.contains(item.id)
        return Button {
            toggle(item.id)
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    AssetThumbnail(candidate: item)
                        .frame(width: 72, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    if isSelected {
                        Color.red.opacity(0.35)
                            .frame(width: 72, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Image(systemName: "trash.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.white, .red)
                            .padding(4)
                    }
                }
                if isKeeper {
                    Label("duplicates.keeper_badge", systemImage: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(.green)
                } else if item.isFavorite {
                    Label("duplicates.favorite_badge", systemImage: "heart.fill")
                        .font(.caption2)
                        .foregroundStyle(.pink)
                } else {
                    Text(ByteCountFormatter.string(
                        fromByteCount: item.byteSize,
                        countStyle: .file
                    ))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(isKeeper
            ? String(localized: "duplicates.keeper_badge")
            : ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file)))
    }

    private func largeFileRow(_ item: DuplicateEngine.PhotoCandidate) -> some View {
        Button {
            toggle(item.id)
        } label: {
            HStack(spacing: 12) {
                AssetThumbnail(candidate: item)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(ByteCountFormatter.string(
                        fromByteCount: item.byteSize,
                        countStyle: .file
                    ))
                    .foregroundStyle(.primary)
                    if let date = item.creationDate {
                        Text(date, style: .date)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if item.isFavorite {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.pink)
                }
                Image(systemName: selectedIDs.contains(item.id)
                    ? "checkmark.circle.fill"
                    : "circle")
                    .font(.title3)
                    .foregroundStyle(selectedIDs.contains(item.id) ? .red : .secondary)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 검토 바·삭제

    private var selectedBytes: Int64 {
        let allItems = engine.groups.flatMap { $0.items } + engine.largeFiles
        var seen = Set<String>()
        var total: Int64 = 0
        for item in allItems where selectedIDs.contains(item.id) {
            if seen.insert(item.id).inserted {
                total += item.byteSize
            }
        }
        return total
    }

    /// 큰 글자에서도 버튼이 찌그러지지 않게 정보와 버튼을 두 줄로 쌓는다.
    private var reviewBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(
                    format: String(localized: "duplicates.selected_format"),
                    selectedIDs.count,
                    ByteCountFormatter.string(
                        fromByteCount: selectedBytes,
                        countStyle: .file
                    )
                ))
                .font(.subheadline)
                if !store.isPro {
                    Text(String(
                        format: String(localized: "duplicates.quota_remaining_format"),
                        UsageLimits.deletionsRemainingThisMonth
                    ))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 12) {
                Button("duplicates.clear_selection") {
                    selectedIDs.removeAll()
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("duplicates.review_delete") {
                    if PureLogic.canDelete(
                        count: selectedIDs.count,
                        usedThisMonth: UsageLimits.deletionsUsedThisMonth,
                        isPro: store.isPro
                    ) {
                        showingDeleteConfirm = true
                    } else {
                        showingQuotaAlert = true
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
        }
        .padding()
        .background(.bar)
    }

    private func toggle(_ id: String) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func deleteSelected() async {
        // 실행 직전에 한도를 다시 확인한다(검토 바를 누른 뒤 상태가
        // 바뀌었을 수 있다).
        guard PureLogic.canDelete(
            count: selectedIDs.count,
            usedThisMonth: UsageLimits.deletionsUsedThisMonth,
            isPro: store.isPro
        ) else {
            showingQuotaAlert = true
            return
        }
        let allItems = engine.groups.flatMap { $0.items } + engine.largeFiles
        var seen = Set<String>()
        let targets = allItems.filter {
            selectedIDs.contains($0.id) && seen.insert($0.id).inserted
        }
        let items = targets.map { $0.screenshotItem }
        let result = await photoLibrary.delete(items)
        if result == .deleted {
            UsageLimits.consumeDeletions(count: items.count, isPro: store.isPro)
            ocrService.purgeCache(for: items.map { $0.id })
            engine.removeDeleted(ids: Set(targets.map { $0.id }))
            selectedIDs.removeAll()
            photoLibrary.refreshAfterDeletion()
        } else if result == .failed {
            deleteFailed = true
        }
    }
}

/// 자산 썸네일. 기존 PhotoLibraryService 경로를 그대로 쓴다.
private struct AssetThumbnail: View {
    let candidate: DuplicateEngine.PhotoCandidate
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @State private var thumbnail: UIImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(.systemGray5)
            }
        }
        .clipped()
        .task(id: candidate.id) {
            if let data = candidate.demoImageData {
                thumbnail = UIImage(data: data)
            } else {
                thumbnail = await photoLibrary.thumbnail(
                    for: candidate.screenshotItem,
                    size: CGSize(width: 216, height: 288)
                )
            }
        }
    }
}
