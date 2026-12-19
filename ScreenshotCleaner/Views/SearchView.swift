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
                        .onSubmit { Task { await runSearch() } }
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
                    } else if photoLibrary.screenshots.isEmpty {
                        Text("library.empty")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("search.indexed_all")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.bottom, 8)

                if hasSearched && searchIncomplete {
                    Text("search.incomplete")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                }

                if photoLibrary.authorization != .authorized
                    && photoLibrary.authorization != .limited {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("library.no_permission")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                        if photoLibrary.authorization == .denied
                            || photoLibrary.authorization == .restricted {
                            Button("library.open_settings") {
                                if let url = URL(
                                    string: UIApplication.openSettingsURLString
                                ) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        } else {
                            Button("library.grant_permission") {
                                Task {
                                    await photoLibrary.requestAuthorization()
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding()
                    Spacer()
                } else if isSearching {
                    Spacer()
                    ProgressView()
                    Text("search.indexing")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                    Spacer()
                } else if !hasSearched {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "text.viewfinder")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("search.hint")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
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
        }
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

    /// 검색어 주변만 잘라 보여준다. 판정은 PureLogic 하나로 통일한다.
    private func snippet(of text: String, matching query: String) -> String {
        PureLogic.snippet(of: text, matching: query)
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
