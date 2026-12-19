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

    private var hasAccess: Bool {
        photoLibrary.authorization == .authorized
            || photoLibrary.authorization == .limited
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if hasAccess {
                    header
                }
                content
            }
            .background(DS.background)
            .navigationTitle("duplicates.title")
            .safeAreaInset(edge: .bottom) {
                if !selectedIDs.isEmpty {
                    reviewBar
                }
            }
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

    private var scanTitleKey: String {
        engine.phase == .done ? "duplicates.rescan" : "duplicates.scan"
    }

    // MARK: - 머리말·요약

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.space4) {
            if engine.phase == .done {
                summaryCard
            } else {
                Text("duplicates.subtitle")
                    .font(.subheadline)
                    .foregroundStyle(DS.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if engine.phase == .scanning {
                VStack(alignment: .leading, spacing: DS.space2) {
                    ProgressView(value: engine.progress)
                        .tint(DS.accent)
                    HStack {
                        Text(String(
                            format: String(localized: "duplicates.scanning_format"),
                            engine.scannedCount,
                            engine.totalCount
                        ))
                        .font(.footnote)
                        .foregroundStyle(DS.secondary)
                        .monospacedDigit()
                        Spacer()
                        Button("action.cancel", role: .cancel) {
                            engine.cancelScan()
                        }
                        .font(.footnote.weight(.semibold))
                    }
                }
            } else {
                HStack(spacing: DS.space3) {
                    Button {
                        engine.scan()
                    } label: {
                        Label(
                            LocalizedStringKey(scanTitleKey),
                            systemImage: "square.stack.3d.up"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, DS.space4)
                        .frame(height: 40)
                        .background(DS.accentFill)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    if engine.phase == .done && !engine.groups.isEmpty {
                        Button("duplicates.select_suggested") {
                            selectedIDs = engine.suggestedDeletionIDs
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.accent)
                        .padding(.horizontal, DS.space4)
                        .frame(height: 40)
                        .background(DS.accentTint)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }

            if engine.phase == .done && engine.skippedCount > 0 {
                Text(String(
                    format: String(localized: "duplicates.skipped_format"),
                    engine.skippedCount
                ))
                .font(.footnote)
                .foregroundStyle(DS.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.space4)
        .padding(.top, DS.space2)
        .padding(.bottom, DS.space4)
    }

    private var summaryCard: some View {
        HStack(spacing: DS.space4) {
            VStack(alignment: .leading, spacing: DS.space1) {
                Text("duplicates.free_up_to")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DS.secondary)
                Text(ByteCountFormatter.string(
                    fromByteCount: engine.totalReclaimableBytes,
                    countStyle: .file
                ))
                .font(.title.weight(.bold))
                .monospacedDigit()
                Text(String(
                    format: String(localized: "duplicates.groups_format"),
                    engine.groups.count
                ))
                .font(.footnote)
                .foregroundStyle(DS.secondary)
            }
            Spacer()
            Image(systemName: "square.stack.3d.up.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(DS.accent)
                .frame(width: 56, height: 56)
                .background(DS.accentTint)
                .clipShape(RoundedRectangle(cornerRadius: DS.radiusCard))
        }
        .padding(DS.space4)
        .dsCard()
    }

    // MARK: - 목록

    @ViewBuilder
    private var content: some View {
        if !hasAccess {
            permissionState
        } else if engine.phase == .done
            && engine.groups.isEmpty && engine.largeFiles.isEmpty {
            DSEmptyState(
                systemImage: "checkmark.circle.fill",
                titleKey: "duplicates.empty_title",
                messageKey: "duplicates.empty_body"
            )
            .frame(maxHeight: .infinity)
        } else if engine.phase != .done {
            Spacer()
        } else {
            List {
                if !engine.groups.isEmpty {
                    Section("duplicates.similar_section") {
                        ForEach(engine.groups) { group in
                            groupRow(group)
                                .listRowInsets(EdgeInsets(
                                    top: DS.space3, leading: DS.space4,
                                    bottom: DS.space3, trailing: DS.space4
                                ))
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
            .scrollContentBackground(.hidden)
            .contentMargins(.bottom, 96, for: .scrollContent)
        }
    }

    private var permissionState: some View {
        Group {
            if photoLibrary.authorization == .denied
                || photoLibrary.authorization == .restricted {
                DSEmptyState(
                    systemImage: "photo.on.rectangle.angled",
                    titleKey: "duplicates.title",
                    messageKey: "duplicates.no_permission",
                    actionTitleKey: "library.open_settings"
                ) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } else {
                DSEmptyState(
                    systemImage: "photo.on.rectangle.angled",
                    titleKey: "duplicates.title",
                    messageKey: "duplicates.no_permission",
                    actionTitleKey: "library.grant_permission"
                ) {
                    Task { await photoLibrary.requestAuthorization() }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func groupRow(_ group: DuplicateEngine.SimilarGroup) -> some View {
        VStack(alignment: .leading, spacing: DS.space3) {
            HStack {
                Text(String(
                    format: String(localized: "duplicates.group_count_format"),
                    group.items.count
                ))
                .font(.subheadline.weight(.semibold))
                Spacer()
                Text(ByteCountFormatter.string(
                    fromByteCount: group.reclaimableBytes,
                    countStyle: .file
                ))
                .font(.subheadline)
                .foregroundStyle(DS.secondary)
                .monospacedDigit()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: DS.space2) {
                    ForEach(group.items) { item in
                        candidateCell(item, isKeeper: item.id == group.keeperID)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func candidateCell(
        _ item: DuplicateEngine.PhotoCandidate,
        isKeeper: Bool
    ) -> some View {
        let isSelected = selectedIDs.contains(item.id)
        return Button {
            toggle(item.id)
        } label: {
            VStack(spacing: DS.space2) {
                ZStack(alignment: .topTrailing) {
                    AssetThumbnail(candidate: item)
                        .frame(width: 72, height: 96)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: DS.radiusThumb))
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.radiusThumb)
                                .strokeBorder(
                                    isSelected ? DS.destructive : DS.hairline,
                                    lineWidth: isSelected ? 2.5 : 0.5
                                )
                        )
                    if isSelected {
                        Image(systemName: "trash.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(DS.destructive)
                            .clipShape(Circle())
                            .padding(DS.space2)
                    }
                }
                if isKeeper {
                    Label("duplicates.keeper_badge", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DS.success)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else if item.isFavorite {
                    Label("duplicates.favorite_badge", systemImage: "heart.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DS.destructive)
                        .lineLimit(1)
                } else {
                    Text(ByteCountFormatter.string(
                        fromByteCount: item.byteSize,
                        countStyle: .file
                    ))
                    .font(.caption)
                    .foregroundStyle(DS.secondary)
                    .monospacedDigit()
                }
            }
            .frame(width: 84)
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
            HStack(spacing: DS.space3) {
                AssetThumbnail(candidate: item)
                    .frame(width: 52, height: 52)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(DS.hairline, lineWidth: 0.5)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(ByteCountFormatter.string(
                        fromByteCount: item.byteSize,
                        countStyle: .file
                    ))
                    .font(.body.weight(.medium))
                    .foregroundStyle(DS.ink)
                    .monospacedDigit()
                    if let date = item.creationDate {
                        Text(date, style: .date)
                            .font(.footnote)
                            .foregroundStyle(DS.secondary)
                    }
                }
                Spacer()
                if item.isFavorite {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(DS.destructive)
                }
                Image(systemName: selectedIDs.contains(item.id)
                    ? "checkmark.circle.fill"
                    : "circle")
                    .font(.title3)
                    .foregroundStyle(
                        selectedIDs.contains(item.id)
                            ? DS.destructive : DS.secondary
                    )
            }
            .contentShape(Rectangle())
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

    private var reviewBar: some View {
        VStack(alignment: .leading, spacing: DS.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(
                    format: String(localized: "duplicates.selected_format"),
                    selectedIDs.count,
                    ByteCountFormatter.string(
                        fromByteCount: selectedBytes,
                        countStyle: .file
                    )
                ))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                if !store.isPro {
                    Text(String(
                        format: String(localized: "duplicates.quota_remaining_format"),
                        UsageLimits.deletionsRemainingThisMonth
                    ))
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
                }
            }
            HStack(spacing: DS.space3) {
                Button("duplicates.clear_selection") {
                    selectedIDs.removeAll()
                }
                .font(.headline)
                .foregroundStyle(DS.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(DS.card)
                .clipShape(RoundedRectangle(cornerRadius: DS.radiusButton))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.radiusButton)
                        .strokeBorder(DS.hairline, lineWidth: 0.5)
                )
                .buttonStyle(.plain)

                Button {
                    if PureLogic.canDelete(
                        count: selectedIDs.count,
                        usedThisMonth: UsageLimits.deletionsUsedThisMonth,
                        isPro: store.isPro
                    ) {
                        showingDeleteConfirm = true
                    } else {
                        showingQuotaAlert = true
                    }
                } label: {
                    Label("duplicates.review_delete", systemImage: "trash")
                }
                .buttonStyle(PrimaryButtonStyle(tint: DS.destructive))
            }
        }
        .padding(.horizontal, DS.space4)
        .padding(.top, DS.space3)
        .padding(.bottom, DS.space2)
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
                DS.background
            }
        }
        .task(id: candidate.id) {
            if let data = candidate.demoImageData {
                thumbnail = UIImage(data: data)
            } else {
                thumbnail = await photoLibrary.thumbnail(
                    for: candidate.screenshotItem,
                    size: CGSize(width: 252, height: 336)
                )
            }
        }
    }
}
