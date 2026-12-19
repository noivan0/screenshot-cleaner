import Foundation
import Photos
import UIKit

/// 삭제 결과. 시스템 확인창 취소와 실제 실패를 구분한다.
enum DeleteResult {
    case deleted
    case cancelled
    case failed
}

/// 사진첩 접근 + 스크린샷 목록 + 썸네일 + 삭제 + 보관 표시.
/// 전부 온디바이스. 사진 데이터를 서버로 보내지 않는다.
@MainActor
final class PhotoLibraryService: ObservableObject {
    @Published private(set) var authorization: PHAuthorizationStatus = .notDetermined
    @Published private(set) var screenshots: [ScreenshotItem] = []
    @Published private(set) var isLoading = false
    /// 스크린샷 전체 원본 용량 합계 (바이트). 백그라운드에서 차곡차곡 계산한다.
    @Published private(set) var totalBytes: Int64 = 0
    @Published private(set) var isMeasuringSize = false

    /// "보관"으로 분류한 스크린샷의 localIdentifier 집합. UserDefaults에 저장.
    @Published var keptIdentifiers: Set<String> = [] {
        didSet { saveKeptIdentifiers() }
    }

    private let keptKey = "kept_screenshot_identifiers"
    private let imageManager = PHImageManager.default()
    private let thumbnailCache = NSCache<NSString, UIImage>()
    private var sizeMeasurementTask: Task<Void, Never>?
    private var sizeGeneration = 0

    init() {
        if let saved = UserDefaults.standard.array(forKey: keptKey) as? [String] {
            keptIdentifiers = Set(saved)
        }
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    private func saveKeptIdentifiers() {
        UserDefaults.standard.set(Array(keptIdentifiers), forKey: keptKey)
    }

    // MARK: - 권한·목록

    func requestAuthorization() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if authorization == .authorized || authorization == .limited {
            await loadScreenshots()
        }
    }

    /// 스크린샷만 모아 최신순으로 읽는다.
    func loadScreenshots() async {
        guard authorization == .authorized || authorization == .limited else { return }
        isLoading = true
        defer { isLoading = false }

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var items: [ScreenshotItem] = []
        result.enumerateObjects { asset, _, _ in
            if asset.mediaSubtypes.contains(.photoScreenshot) {
                items.append(ScreenshotItem(asset: asset))
            }
        }
        screenshots = items
        measureTotalSize()
    }

    // MARK: - 썸네일

    func thumbnail(for item: ScreenshotItem, size: CGSize) async -> UIImage? {
        let key = "\(item.id)_\(Int(size.width))x\(Int(size.height))" as NSString
        if let cached = thumbnailCache.object(forKey: key) { return cached }
        let cache = thumbnailCache
        return await withCheckedContinuation { continuation in
            let once = OnceResume<UIImage?>(continuation)
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            imageManager.requestImage(
                for: item.asset,
                targetSize: size,
                contentMode: .aspectFill,
                options: options
            ) { image, info in
                // opportunistic은 degraded -> 최종본 순으로 여러 번 온다.
                // degraded는 캐싱도 resume도 하지 않고 최종본을 기다린다.
                let degraded = (info?[PHImageResultIsDegradedKey] as? NSNumber)?.boolValue ?? false
                if degraded { return }
                if let image {
                    cache.setObject(image, forKey: key)
                }
                once.resume(image)
            }
        }
    }

    /// 상세 화면용 원본에 가까운 이미지.
    func fullImage(for item: ScreenshotItem) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let once = OnceResume<UIImage?>(continuation)
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = false
            imageManager.requestImage(
                for: item.asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { image, _ in
                once.resume(image)
            }
        }
    }

    // MARK: - 용량 합계

    /// 원본 이미지 데이터를 한 장씩 읽어 바이트 합계를 누적한다.
    /// 사진첩이 크면 수십 초가 걸릴 수 있어 백그라운드 태스크로 돌리고,
    /// 중간 합계를 published로 갱신해 화면에 "계산 중" 상태를 보여준다.
    private func measureTotalSize() {
        sizeMeasurementTask?.cancel()
        sizeGeneration += 1
        let generation = sizeGeneration
        totalBytes = 0
        isMeasuringSize = true
        let items = screenshots
        sizeMeasurementTask = Task {
            var total: Int64 = 0
            for item in items {
                if Task.isCancelled || generation != self.sizeGeneration { return }
                if let bytes = await self.originalDataLength(for: item.asset) {
                    total += bytes
                    if generation == self.sizeGeneration {
                        self.totalBytes = total
                    }
                }
            }
            if generation == self.sizeGeneration {
                self.isMeasuringSize = false
            }
        }
    }

    private func originalDataLength(for asset: PHAsset) async -> Int64? {
        await withCheckedContinuation { continuation in
            let once = OnceResume<Int64?>(continuation)
            let options = PHImageRequestOptions()
            options.version = .original
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = false
            options.isSynchronous = false
            imageManager.requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                once.resume(data.map { Int64($0.count) })
            }
        }
    }

    // MARK: - 분류·삭제

    func markKept(_ item: ScreenshotItem) {
        keptIdentifiers.insert(item.id)
    }

    func unmarkKept(_ item: ScreenshotItem) {
        keptIdentifiers.remove(item.id)
    }

    func isKept(_ item: ScreenshotItem) -> Bool {
        keptIdentifiers.contains(item.id)
    }

    /// 사진첩에서 실제로 삭제한다. iOS가 시스템 확인창을 띄운다.
    /// 확인창에서 취소하면 .cancelled(실패 알림을 띄우지 않는다).
    func delete(_ items: [ScreenshotItem]) async -> DeleteResult {
        guard !items.isEmpty else { return .failed }
        let assets = items.map { $0.asset } as NSArray
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
            let deletedIDs = Set(items.map { $0.id })
            screenshots.removeAll { deletedIDs.contains($0.id) }
            keptIdentifiers.subtract(deletedIDs)
            return .deleted
        } catch {
            let nsError = error as NSError
            if nsError.domain == PHPhotosErrorDomain,
               nsError.code == 3072 // PHPhotosErrorUserCancelled {
                return .cancelled
            }
            return .failed
        }
    }

    // MARK: - 표시용

    /// "스크린샷 128장 · 342 MB" 형태의 합계 문장.
    var storageSummary: String {
        let countText = String(
            format: String(localized: "library.count_format"),
            screenshots.count
        )
        if isMeasuringSize && totalBytes == 0 {
            return "\(countText) · \(String(localized: "library.measuring"))"
        }
        return "\(countText) · \(ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))"
    }

    /// 이번 삭제 확정으로 아낄 용량(원본 기준 근사치)은 삭제 직전 합계에서 계산한다.
    /// MVP에서는 삭제 후 합계를 다시 측정한다.
    func refreshAfterDeletion() {
        measureTotalSize()
    }
}
