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
///
/// 수만 장 규모 전제:
/// - 목록 읽기는 스크린샷 하위 유형 술어로 좁혀 백그라운드에서 열거한다.
/// - 용량 합계는 원본 데이터를 읽지 않고 자산 리소스 크기만 더한다
///   (iCloud에만 있는 사진도 크기가 잡히고, 메모리도 쓰지 않는다).
@MainActor
final class PhotoLibraryService: ObservableObject {
    @Published private(set) var authorization: PHAuthorizationStatus = .notDetermined
    @Published private(set) var screenshots: [ScreenshotItem] = []
    @Published private(set) var isLoading = false
    /// 스크린샷 전체 원본 용량 합계 (바이트).
    @Published private(set) var totalBytes: Int64 = 0
    @Published private(set) var isMeasuringSize = false

    /// "보관"으로 분류한 스크린샷의 localIdentifier 집합. UserDefaults에 저장.
    @Published var keptIdentifiers: Set<String> = [] {
        didSet { saveKeptIdentifiers() }
    }

    private let keptKey = "kept_screenshot_identifiers"
    private let imageManager = PHImageManager.default()
    private let thumbnailCache = NSCache<NSString, UIImage>()
    private var loadGeneration = 0
    #if DEBUG
    /// 데모 시드 모드에서는 실제 사진첩을 읽지 않는다.
    private(set) var isDemoMode = false
    #endif

    init() {
        if let saved = UserDefaults.standard.array(forKey: keptKey) as? [String] {
            keptIdentifiers = Set(saved)
        }
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        thumbnailCache.countLimit = 400
    }

    private func saveKeptIdentifiers() {
        #if DEBUG
        if isDemoMode { return }
        #endif
        UserDefaults.standard.set(Array(keptIdentifiers), forKey: keptKey)
    }

    // MARK: - 권한·목록

    func requestAuthorization() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if authorization == .authorized || authorization == .limited {
            await loadScreenshots()
        }
    }

    /// 설정에서 권한을 바꾸고 돌아온 경우를 따라잡는다.
    /// 상태가 실제로 바뀌었을 때만 목록을 다시 읽는다.
    func refreshAuthorization() async {
        #if DEBUG
        if isDemoMode { return }
        #endif
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard current != authorization else { return }
        authorization = current
        if current == .authorized || current == .limited {
            await loadScreenshots()
        } else {
            screenshots = []
            totalBytes = 0
        }
    }

    /// 스크린샷만 모아 최신순으로 읽는다. 열거는 백그라운드에서 한다.
    func loadScreenshots() async {
        #if DEBUG
        if isDemoMode { return }
        #endif
        guard authorization == .authorized || authorization == .limited else { return }
        isLoading = true
        loadGeneration += 1
        let generation = loadGeneration
        defer { if generation == loadGeneration { isLoading = false } }

        let items = await Task.detached(priority: .userInitiated) {
            Self.fetchScreenshotItems()
        }.value
        guard generation == loadGeneration else { return }
        screenshots = items
        measureTotalSize()
    }

    private nonisolated static func fetchScreenshotItems() -> [ScreenshotItem] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        // 전체 사진을 열거해 거르지 않고 스크린샷만 가져온다.
        options.predicate = NSPredicate(
            format: "(mediaSubtypes & %d) != 0",
            PHAssetMediaSubtype.photoScreenshot.rawValue
        )
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var items: [ScreenshotItem] = []
        items.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            items.append(ScreenshotItem(asset: asset))
        }
        return items
    }

    // MARK: - 썸네일·원본

    func thumbnail(for item: ScreenshotItem, size: CGSize) async -> UIImage? {
        if let data = item.demoImageData {
            return UIImage(data: data)
        }
        guard let asset = item.asset else { return nil }
        let key = "\(item.id)_\(Int(size.width))x\(Int(size.height))" as NSString
        if let cached = thumbnailCache.object(forKey: key) { return cached }
        let cache = thumbnailCache
        return await withCheckedContinuation { continuation in
            let once = OnceResume<UIImage?>(continuation)
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.resizeMode = .fast
            // 그리드에서 iCloud 원본을 대량으로 내려받지 않는다.
            options.isNetworkAccessAllowed = false
            imageManager.requestImage(
                for: asset,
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
    /// 사용자가 직접 연 사진이므로 iCloud 원본 다운로드까지 허용한다
    /// (안 그러면 iCloud에만 있는 스크린샷이 빈 화면으로 남는다).
    func fullImage(for item: ScreenshotItem) async -> UIImage? {
        if let data = item.demoImageData {
            return UIImage(data: data)
        }
        guard let asset = item.asset else { return nil }
        return await withCheckedContinuation { continuation in
            let once = OnceResume<UIImage?>(continuation)
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            imageManager.requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { image, _ in
                once.resume(image)
            }
        }
    }

    // MARK: - 용량 합계

    /// 자산 리소스 크기만 더한다. 원본 데이터를 읽지 않으므로 빠르고,
    /// iCloud에만 있는 사진도 합계에 들어간다.
    private func measureTotalSize() {
        let items = screenshots
        isMeasuringSize = true
        let generation = loadGeneration
        Task {
            let total = await Task.detached(priority: .utility) {
                items.reduce(Int64(0)) { partial, item in
                    if item.isDemo { return partial + item.demoByteSize }
                    guard let asset = item.asset else { return partial }
                    return partial + Self.assetByteSize(asset)
                }
            }.value
            guard generation == loadGeneration else { return }
            totalBytes = total
            isMeasuringSize = false
        }
    }

    /// 자산의 원본 파일 크기 합. PHAssetResource에는 공개 크기 속성이
    /// 없어 KVC로 읽는다. 읽지 못하면 0으로 둔다(합계에서만 빠진다).
    nonisolated static func assetByteSize(_ asset: PHAsset) -> Int64 {
        PHAssetResource.assetResources(for: asset).reduce(Int64(0)) { partial, resource in
            let size = (resource.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
            return partial + size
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
    /// 삭제된 사진은 '최근 삭제된 항목'에 30일간 남는다.
    func delete(_ items: [ScreenshotItem]) async -> DeleteResult {
        guard !items.isEmpty else { return .failed }
        let realItems = items.filter { $0.asset != nil }
        if !realItems.isEmpty {
            let assets = realItems.compactMap { $0.asset } as NSArray
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(assets)
                }
            } catch {
                let nsError = error as NSError
                if nsError.domain == PHPhotosErrorDomain,
                   nsError.code == 3072 { // PHPhotosErrorUserCancelled
                    return .cancelled
                }
                return .failed
            }
        }
        let deletedIDs = Set(items.map { $0.id })
        screenshots.removeAll { deletedIDs.contains($0.id) }
        keptIdentifiers.subtract(deletedIDs)
        return .deleted
    }

    // MARK: - 표시용

    /// "스크린샷 128장 · 342 MB" 형태의 합계 문장.
    var storageSummary: String {
        let countText = String(
            format: String(localized: "library.count_format"),
            screenshots.count
        )
        if isMeasuringSize && totalBytes == 0 && !screenshots.isEmpty {
            return "\(countText) · \(String(localized: "library.measuring"))"
        }
        return "\(countText) · \(ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))"
    }

    /// 삭제 후 합계를 다시 측정한다.
    func refreshAfterDeletion() {
        measureTotalSize()
    }

    #if DEBUG
    /// 데모 시드 전용: 실제 사진첩 대신 데모 항목을 채운다.
    func seedDemoItems(_ items: [ScreenshotItem], keptIDs: Set<String>) {
        isDemoMode = true
        authorization = .authorized
        screenshots = items
        keptIdentifiers = keptIDs
        totalBytes = items.reduce(Int64(0)) { $0 + $1.demoByteSize }
        isMeasuringSize = false
    }
    #endif
}
