import SwiftUI

/// OCR 텍스트 검색. 검색 전에 색인이 필요하면 먼저 색인한다.
/// 무료는 월 20회까지만 새로 색인하고, 그 뒤는 Pro 페이월을 띄운다.
struct SearchView: View {
    @Binding var showingPaywall: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @EnvironmentObject private var ocrService: OCRService
    @EnvironmentObject private var store: StoreService

    @State private var query = ""
    @State private var results: [ScreenshotItem] = []
    @State private var hasSearched = false
    @State private var detailItem: ScreenshotItem?
    @State private var quotaError = false

    private var unindexedCount: Int {
        photoLibrary.screenshots.filter { !ocrService.isIndexed($0) }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 검색창
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("search.placeholder", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { runSearch() }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                            hasSearched = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(10)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding()

                // 색인 상태
                HStack {
                    if ocrService.isIndexing {
                        ProgressView(value: ocrService.indexProgress)
                            .frame(width: 120)
                        Text("search.indexing")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else if unindexedCount > 0 {
                        Text(String(format: String(localized: "search.unindexed_format"), unindexedCount))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("search.index_now") {
                            Task { await ocrService.indexAll(photoLibrary.screenshots) }
                        }
                        .font(.footnote)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        Text("search.indexed_all")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !store.isPro {
                        Text(String(format: String(localized: "search.free_remaining_format"), UsageLimits.ocrRemainingThisMonth))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)

                if !hasSearched {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "text.viewfinder")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("search.hint")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    Spacer()
                } else if results.isEmpty {
                    Spacer()
                    Text("search.no_results")
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    List(results) { item in
                        Button {
                            detailItem = item
                        } label: {
                            HStack(spacing: 12) {
                                SearchResultThumbnail(item: item)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.shortDateString)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                    if let text = ocrService.cachedText(for: item.id) {
                                        Text(snippet(of: text, matching: query))
                                            .font(.subheadline)
                                            .lineLimit(2)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("search.title")
            .sheet(item: $detailItem) { item in
                ScreenshotDetailView(item: item)
            }
            .alert("ocr.quota_exceeded", isPresented: $quotaError) {
                Button("paywall.upgrade") {
                    showingPaywall = true
                }
                Button("action.cancel", role: .cancel) {}
            }
        }
    }

    private func runSearch() {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return }
        // 아직 색인되지 않은 장이 있으면, 먼저 색인을 시도한다.
        // 무료 한도가 바닥나면 페이월을 띄운다.
        if unindexedCount > 0 && !store.isPro && UsageLimits.ocrRemainingThisMonth <= 0 {
            quotaError = true
            return
        }
        results = ocrService.search(query: needle, in: photoLibrary.screenshots)
        hasSearched = true
    }

    /// 검색어 주변만 잘라 보여준다.
    private func snippet(of text: String, matching query: String) -> String {
        let lower = text.lowercased()
        let needle = query.lowercased()
        guard let range = lower.range(of: needle) else {
            return String(text.prefix(80))
        }
        let start = text.index(range.lowerBound, offsetBy: -20, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 40, limitedBy: text.endIndex) ?? text.endIndex
        var snippet = String(text[start..<end])
        if start != text.startIndex { snippet = "…" + snippet }
        if end != text.endIndex { snippet += "…" }
        return snippet.replacingOccurrences(of: "\n", with: " ")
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
                    .aspectFill()
            } else {
                Color(.systemGray5)
            }
        }
        .frame(width: 54, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .task {
            thumbnail = await photoLibrary.thumbnail(
                for: item,
                size: CGSize(width: 108, height: 192)
            )
        }
    }
}
