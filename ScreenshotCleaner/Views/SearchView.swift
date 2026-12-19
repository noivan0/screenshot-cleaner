import SwiftUI
import UIKit

/// OCR 텍스트 검색. 찾기(색인·검색)는 무료 무제한이다.
/// 검색 시 미색인 장이 있으면 자동으로 먼저 색인한 뒤 결과를 보여준다.
struct SearchView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var ocrService: OCRService
    @EnvironmentObject private var store: StoreService

    @State private var query = ""
    @State private var results: [ScreenshotItem] = []
    @State private var hasSearched = false
    @State private var detailItem: ScreenshotItem?
    @State private var searchIncomplete = false
    @State private var isSearching = false
    @FocusState private var searchFocused: Bool

    private var hasAccess: Bool {
        photoLibrary.authorization == .authorized
            || photoLibrary.authorization == .limited
    }

    private var unindexedCount: Int {
        photoLibrary.screenshots.filter { !ocrService.isIndexed($0) }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchField
                indexStatus
                content
            }
            .background(DS.background)
            .navigationTitle("search.title")
            .sheet(item: $detailItem) { item in
                ScreenshotDetailView(item: item)
            }
            #if DEBUG
            .task {
                if DemoSeed.isEnabled, let demoQuery = DemoSeed.demoSearchQuery {
                    query = demoQuery
                    await runSearch()
                }
            }
            #endif
        }
    }

    // MARK: - 검색창·색인 상태

    private var searchField: some View {
        HStack(spacing: DS.space2) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.secondary)
            TextField("search.placeholder", text: $query)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { Task { await runSearch() } }
            if !query.isEmpty {
                Button {
                    query = ""
                    results = []
                    hasSearched = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DS.secondary)
                }
                .accessibilityLabel(Text("action.cancel"))
            }
        }
        .padding(.horizontal, DS.space3)
        .frame(height: 44)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: DS.radiusButton))
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusButton)
                .strokeBorder(
                    searchFocused ? DS.accent.opacity(0.55) : DS.hairline,
                    lineWidth: searchFocused ? 1.5 : 0.5
                )
        )
        .padding(.horizontal, DS.space4)
        .padding(.top, DS.space2)
    }

    private var indexStatus: some View {
        HStack(spacing: DS.space2) {
            if ocrService.isIndexing {
                ProgressView(value: ocrService.indexProgress)
                    .frame(width: 96)
                    .tint(DS.accent)
                Text("search.indexing")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
            } else if unindexedCount > 0 {
                Image(systemName: "text.viewfinder")
                    .font(.footnote)
                    .foregroundStyle(DS.accent)
                Text(String(
                    format: String(localized: "search.unindexed_format"),
                    unindexedCount
                ))
                .font(.footnote)
                .foregroundStyle(DS.secondary)
                Spacer()
                Button("search.index_now") {
                    Task { await ocrService.indexAll(photoLibrary.screenshots) }
                }
                .font(.footnote.weight(.semibold))
            } else if photoLibrary.screenshots.isEmpty {
                Text("library.empty")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(DS.success)
                Text("search.indexed_all")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.space4)
        .padding(.vertical, DS.space3)
    }

    // MARK: - 본문 상태

    @ViewBuilder
    private var content: some View {
        if !hasAccess {
            permissionState
        } else if isSearching {
            VStack(spacing: DS.space3) {
                ProgressView()
                    .tint(DS.accent)
                Text("search.indexing")
                    .font(.footnote)
                    .foregroundStyle(DS.secondary)
            }
            .frame(maxHeight: .infinity)
        } else if !hasSearched {
            emptyState
        } else if results.isEmpty {
            DSEmptyState(
                systemImage: "magnifyingglass",
                titleKey: "search.title",
                messageKey: "search.no_results"
            )
            .frame(maxHeight: .infinity)
        } else {
            resultsList
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: DS.space6) {
                VStack(spacing: DS.space3) {
                    Image(systemName: "text.viewfinder")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(DS.accent)
                        .frame(width: 88, height: 88)
                        .background(DS.accentTint)
                        .clipShape(Circle())
                    Text("search.empty_title")
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                    Text("search.hint")
                        .font(.subheadline)
                        .foregroundStyle(DS.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, DS.space8)

                if !photoLibrary.screenshots.isEmpty {
                    VStack(alignment: .leading, spacing: DS.space3) {
                        Text("search.recent")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DS.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: DS.space2) {
                                ForEach(
                                    Array(photoLibrary.screenshots.prefix(8))
                                ) { item in
                                    Button {
                                        detailItem = item
                                    } label: {
                                        SearchResultThumbnail(item: item)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(spacing: DS.space3) {
                    Text("search.try_title")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DS.secondary)
                    HStack(spacing: DS.space2) {
                        exampleChip("search.example_receipt")
                        exampleChip("search.example_boarding")
                        exampleChip("search.example_code")
                    }
                }
            }
            .padding(.horizontal, DS.space6)
            .padding(.bottom, DS.space8)
            .frame(maxWidth: .infinity)
        }
    }

    private func exampleChip(_ titleKey: String) -> some View {
        Button {
            query = String(localized: String.LocalizationValue(titleKey))
            Task { await runSearch() }
        } label: {
            Text(LocalizedStringKey(titleKey))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(DS.accent)
                .padding(.horizontal, DS.space3)
                .frame(height: 36)
                .background(DS.accentTint)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var permissionState: some View {
        Group {
            if photoLibrary.authorization == .denied
                || photoLibrary.authorization == .restricted {
                DSEmptyState(
                    systemImage: "photo.on.rectangle.angled",
                    titleKey: "search.title",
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
                    titleKey: "search.title",
                    messageKey: "library.no_permission",
                    actionTitleKey: "library.grant_permission"
                ) {
                    Task { await photoLibrary.requestAuthorization() }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var resultsList: some View {
        List {
            Section {
                ForEach(results) { item in
                    Button {
                        detailItem = item
                    } label: {
                        resultRow(item)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(
                        top: DS.space2, leading: DS.space4,
                        bottom: DS.space2, trailing: DS.space4
                    ))
                }
            } header: {
                VStack(alignment: .leading, spacing: DS.space1) {
                    Text(String(
                        format: String(localized: "search.results_format"),
                        results.count
                    ))
                    .monospacedDigit()
                    if searchIncomplete {
                        Text("search.incomplete")
                            .font(.footnote)
                            .foregroundStyle(DS.accent)
                            .textCase(nil)
                    }
                }
            }
            Section {
                HStack(alignment: .top, spacing: DS.space3) {
                    Image(systemName: "eye.slash")
                        .foregroundStyle(DS.accent)
                    Text("search.hint")
                        .font(.footnote)
                        .foregroundStyle(DS.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 96, for: .scrollContent)
    }

    private func resultRow(_ item: ScreenshotItem) -> some View {
        HStack(alignment: .top, spacing: DS.space3) {
            SearchResultThumbnail(item: item)
            VStack(alignment: .leading, spacing: DS.space1) {
                if let category = ocrService.category(for: item),
                   category != .all {
                    Text(LocalizedStringKey(category.titleKey))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DS.accent)
                }
                if let text = ocrService.cachedText(for: item.id) {
                    Text(highlightedSnippet(of: text, matching: query))
                        .font(.subheadline)
                        .foregroundStyle(DS.ink)
                        .lineLimit(3)
                }
                Text(item.shortDateString)
                    .font(.caption)
                    .foregroundStyle(DS.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(DS.secondary)
                .padding(.top, DS.space1)
        }
        .contentShape(Rectangle())
    }

    /// 검색어와 일치하는 부분을 액센트 굵은 글자로 표시한다.
    private func highlightedSnippet(of text: String, matching query: String) -> AttributedString {
        let snippet = PureLogic.snippet(of: text, matching: query)
        var attributed = AttributedString(snippet)
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return attributed }
        var searchRange = attributed.startIndex..<attributed.endIndex
        while let range = attributed[searchRange].range(
            of: needle,
            options: .caseInsensitive
        ) {
            attributed[range].foregroundColor = DS.accent
            attributed[range].font = .subheadline.weight(.bold)
            searchRange = range.upperBound..<attributed.endIndex
        }
        return attributed
    }

    private func runSearch() async {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, !isSearching else { return }
        isSearching = true
        defer { isSearching = false }
        // 미색인 장이 있으면 자동으로 색인한 뒤 검색한다(무료 무제한).
        if unindexedCount > 0 {
            await ocrService.indexAll(photoLibrary.screenshots)
        }
        // 색인 실패로 남은 장이 있으면 결과가 불완전함을 명시한다.
        searchIncomplete = unindexedCount > 0
        results = ocrService.search(query: needle, in: photoLibrary.screenshots)
        hasSearched = true
    }
}

private struct SearchResultThumbnail: View {
    let item: ScreenshotItem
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
        .frame(width: 52, height: 84)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(DS.hairline, lineWidth: 0.5)
        )
        .task(id: item.id) {
            thumbnail = await photoLibrary.thumbnail(
                for: item,
                size: CGSize(width: 156, height: 252)
            )
        }
    }
}
