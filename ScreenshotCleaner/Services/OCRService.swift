import Foundation
import Photos
import Vision

enum OCRError: LocalizedError {
    case noImageData
    case recognitionFailed

    var errorDescription: String? {
        switch self {
        case .noImageData:
            return String(localized: "ocr.no_image")
        case .recognitionFailed:
            return String(localized: "ocr.failed")
        }
    }
}

/// 온디바이스 OCR (Vision). 이미지·텍스트를 서버로 보내지 않는다.
/// 찾기(색인·검색)는 무료 무제한이다. 인식 자체는 백그라운드에서 돌고,
/// 결과 캐시는 Application Support에 파일 보호를 걸어 저장한다.
@MainActor
final class OCRService: ObservableObject {
    @Published private(set) var isIndexing = false
    @Published private(set) var indexProgress: Double = 0
    @Published private(set) var indexedCount = 0
    /// 직전 색인에서 실패한 장수. 0이 아니면 검색 결과가 불완전할 수 있다.
    @Published private(set) var lastIndexFailureCount = 0

    private var cache: [String: String] = [:]
    private var categoryCache: [String: ScreenshotCategory] = [:]
    private var inFlight: [String: Task<String, Error>] = [:]
    private let cacheURL: URL

    init() {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(
            at: support, withIntermediateDirectories: true)
        cacheURL = support.appendingPathComponent("ocr_cache.json")
        // 구버전 Caches 캐시가 있으면 1회 이전한다.
        let legacy = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ocr_cache.json")
        let source = FileManager.default.fileExists(atPath: cacheURL.path)
            ? cacheURL : legacy
        if let source,
           let data = try? Data(contentsOf: source),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            cache = decoded
        }
        indexedCount = cache.count
    }

    private func saveCache() {
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheURL, options: [
                .atomic, .completeFileProtectionUntilFirstUserAuthentication,
            ])
        }
    }

    // MARK: - 조회

    func cachedText(for identifier: String) -> String? {
        cache[identifier]
    }

    func isIndexed(_ item: ScreenshotItem) -> Bool {
        cache[item.id] != nil
    }

    /// 미색인이면 nil(분류 없음). "기타"로 오염시키지 않는다.
    func category(for item: ScreenshotItem) -> ScreenshotCategory? {
        if let cached = categoryCache[item.id] { return cached }
        guard let text = cache[item.id] else { return nil }
        let category = ScreenshotCategory.detect(from: text)
        categoryCache[item.id] = category
        return category
    }

    /// 캐시된 텍스트에서 검색어를 찾는다. 대소문자 무시.
    func search(query: String, in items: [ScreenshotItem]) -> [ScreenshotItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return items.filter { item in
            guard let text = cache[item.id] else { return false }
            return PureLogic.matches(text: text, query: needle)
        }
    }

    /// 삭제된 항목의 OCR 텍스트를 캐시에서 지운다(민감정보 잔존 방지).
    func purgeCache(for identifiers: [String]) {
        var changed = false
        for id in identifiers {
            categoryCache.removeValue(forKey: id)
            if cache.removeValue(forKey: id) != nil {
                changed = true
            }
        }
        if changed {
            indexedCount = cache.count
            saveCache()
        }
    }

    // MARK: - 인식

    /// 스크린샷 1장을 OCR한다. 무료 무제한, 동시 중복 호출은 합친다.
    /// - Parameter allowNetwork: 사용자가 직접 연 사진이면 iCloud 원본
    ///   다운로드까지 허용한다. 일괄 색인에서는 끈다(대량 다운로드 방지).
    func recognize(_ item: ScreenshotItem, allowNetwork: Bool = false) async throws -> String {
        if let cached = cache[item.id] { return cached }
        if let task = inFlight[item.id] { return try await task.value }
        let task = Task {
            try await self.performRecognize(item, allowNetwork: allowNetwork)
        }
        inFlight[item.id] = task
        defer { inFlight[item.id] = nil }
        return try await task.value
    }

    private func performRecognize(
        _ item: ScreenshotItem,
        allowNetwork: Bool
    ) async throws -> String {
        let data: Data?
        if let demoData = item.demoImageData {
            data = demoData
        } else if let asset = item.asset {
            data = await requestOriginalImageData(
                for: asset,
                allowNetwork: allowNetwork
            )
        } else {
            data = nil
        }
        guard let data else { throw OCRError.noImageData }
        // Vision 동기 perform은 메인 스레드 밖에서 실행한다.
        let text = try await Task.detached(priority: .userInitiated) {
            try Self.recognizeTextSync(in: data)
        }.value
        cache[item.id] = text
        categoryCache.removeValue(forKey: item.id)
        indexedCount = cache.count
        // 일괄 색인 중에는 매 장마다 전체 캐시를 다시 쓰지 않는다.
        // indexAll이 일정 간격과 마지막에 저장한다.
        if !isIndexing { saveCache() }
        return text
    }

    /// 아직 색인되지 않은 스크린샷을 순서대로 OCR한다.
    /// 실패 장수는 lastIndexFailureCount로 남긴다(완료로 위장하지 않음).
    func indexAll(_ items: [ScreenshotItem]) async {
        guard !isIndexing else { return }
        isIndexing = true
        defer { isIndexing = false }

        let pending = items.filter { cache[$0.id] == nil }
        guard !pending.isEmpty else {
            indexProgress = 1
            lastIndexFailureCount = 0
            return
        }
        var processed = 0
        var failures = 0
        indexProgress = 0
        for item in pending {
            do {
                _ = try await recognize(item)
            } catch {
                failures += 1
            }
            processed += 1
            indexProgress = Double(processed) / Double(pending.count)
            if processed % 25 == 0 { saveCache() }
        }
        saveCache()
        lastIndexFailureCount = failures
    }

    // MARK: - 내부

    private func requestOriginalImageData(
        for asset: PHAsset,
        allowNetwork: Bool
    ) async -> Data? {
        await withCheckedContinuation { continuation in
            let once = OnceResume<Data?>(continuation)
            let options = PHImageRequestOptions()
            options.version = .original
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = allowNetwork
            PHImageManager.default().requestImageDataAndOrientation(
                for: asset, options: options
            ) { data, _, _, _ in
                once.resume(data)
            }
        }
    }

    /// 백그라운드 전용 동기 인식. completion handler 없이 perform 후 결과 읽기.
    private nonisolated static func recognizeTextSync(in imageData: Data) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let supported = (try? VNRecognizeTextRequest
            .supportedRecognitionLanguages(for: .accurate, revision: VNRecognizeTextRequestRevision3)) ?? []
        let languages = PureLogic.ocrLanguages(
            preferred: Locale.preferredLanguages,
            supported: supported
        )
        request.recognitionLanguages = languages.isEmpty
            ? ["ko-KR", "en-US", "ja-JP"] : languages
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(data: imageData, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw OCRError.recognitionFailed
        }
        let observations = request.results ?? []
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }

    #if DEBUG
    /// 데모 시드 전용: 데모 항목의 OCR 텍스트를 캐시에 채운다(저장 안 함).
    func seedDemoCache(_ texts: [String: String]) {
        for (id, text) in texts {
            cache[id] = text
            categoryCache.removeValue(forKey: id)
        }
        indexedCount = cache.count
    }
    #endif
}

/// continuation을 정확히 1회만 resume하는 가드.
/// PhotoKit opportunistic 콜백이 여러 번 와도 크래시하지 않는다.
final class OnceResume<T> {
    private var continuation: CheckedContinuation<T, Never>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: T) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
