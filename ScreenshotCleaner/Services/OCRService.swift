import Foundation
import Photos
import Vision

enum OCRError: LocalizedError {
    case quotaExceeded
    case noImageData
    case recognitionFailed

    var errorDescription: String? {
        switch self {
        case .quotaExceeded:
            return String(localized: "ocr.quota_exceeded")
        case .noImageData:
            return String(localized: "ocr.no_image")
        case .recognitionFailed:
            return String(localized: "ocr.failed")
        }
    }
}

/// 온디바이스 OCR (Vision). 이미지·텍스트를 서버로 보내지 않는다.
/// 인식 결과는 앱 샌드박스의 캐시 파일에만 저장한다.
@MainActor
final class OCRService: ObservableObject {
    @Published private(set) var isIndexing = false
    @Published private(set) var indexProgress: Double = 0
    @Published private(set) var indexedCount = 0

    /// Pro면 무료 한도를 적용하지 않는다. App이 StoreService에서 받아 설정한다.
    var isPro = false

    private var cache: [String: String] = [:]
    private let cacheURL: URL

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        cacheURL = caches.appendingPathComponent("ocr_cache.json")
        if let data = try? Data(contentsOf: cacheURL),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            cache = decoded
        }
        indexedCount = cache.count
    }

    private func saveCache() {
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    // MARK: - 조회

    func cachedText(for identifier: String) -> String? {
        cache[identifier]
    }

    func isIndexed(_ item: ScreenshotItem) -> Bool {
        cache[item.id] != nil
    }

    func category(for item: ScreenshotItem) -> ScreenshotCategory {
        guard let text = cache[item.id] else { return .other }
        return ScreenshotCategory.detect(from: text)
    }

    /// 캐시된 텍스트에서 검색어를 찾는다. 대소문자 무시.
    func search(query: String, in items: [ScreenshotItem]) -> [ScreenshotItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return [] }
        return items.filter { item in
            guard let text = cache[item.id] else { return false }
            return text.lowercased().contains(needle)
        }
    }

    // MARK: - 인식

    /// 스크린샷 1장을 OCR한다. 무료면 월 20회 한도를 소비한다.
    func recognize(_ item: ScreenshotItem) async throws -> String {
        if let cached = cache[item.id] { return cached }
        guard isPro || UsageLimits.ocrRemainingThisMonth > 0 else {
            throw OCRError.quotaExceeded
        }

        let data = await requestOriginalImageData(for: item.asset)
        guard let data else { throw OCRError.noImageData }

        let text = try await recognizeText(in: data)
        cache[item.id] = text
        indexedCount = cache.count
        saveCache()
        if !isPro {
            UsageLimits.consumeFreeOCR()
        }
        return text
    }

    /// 아직 색인되지 않은 스크린샷을 순서대로 OCR한다.
    /// 무료 한도가 바닥나면 거기서 멈추고, 멈춘 지점을 progress로 알린다.
    func indexAll(_ items: [ScreenshotItem]) async {
        guard !isIndexing else { return }
        isIndexing = true
        defer { isIndexing = false }

        let pending = items.filter { cache[$0.id] == nil }
        var done = 0
        for item in pending {
            if !isPro && UsageLimits.ocrRemainingThisMonth <= 0 { break }
            do {
                _ = try await recognize(item)
            } catch {
                // 개별 실패는 건너뛰고 계속한다.
                continue
            }
            done += 1
            indexProgress = pending.isEmpty ? 1 : Double(done) / Double(pending.count)
        }
        indexProgress = 1
    }

    // MARK: - 내부

    private func requestOriginalImageData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.version = .original
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = false
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private func recognizeText(in imageData: Data) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let text = observations
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")
                continuation.resume(returning: text)
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ko-KR", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(data: imageData, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
