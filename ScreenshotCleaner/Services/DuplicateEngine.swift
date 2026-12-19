import Foundation
import Photos
import UIKit

/// 비슷한 사진 그룹 + 큰 파일 목록을 만든다. 전부 온디바이스.
/// 이 엔진은 후보만 제공한다 — 실제 삭제는 기존 PhotoLibraryService.delete
/// 경유로만 일어나고(시스템 확인창 포함), 여기서 직접 지우지 않는다.
@MainActor
final class DuplicateEngine: ObservableObject {

    /// 후보 사진 1장. 삭제 실행에 필요한 PHAsset을 함께 들고 있다.
    /// DEBUG 데모 시드에서는 PHAsset 없이 이미지 데이터를 직접 든다
    /// (캡처용 시뮬레이터에서 사진 권한 프롬프트 없이 보여주기 위함).
    struct PhotoCandidate: Identifiable {
        let asset: PHAsset?
        let byteSize: Int64
        let isEdited: Bool
        private let demoID: String?
        private let demoDate: Date?
        private let demoPixelWidth: Int
        private let demoPixelHeight: Int
        let demoImageData: Data?

        init(asset: PHAsset, byteSize: Int64, isEdited: Bool) {
            self.asset = asset
            self.byteSize = byteSize
            self.isEdited = isEdited
            self.demoID = nil
            self.demoDate = nil
            self.demoPixelWidth = 0
            self.demoPixelHeight = 0
            self.demoImageData = nil
        }

        init(
            demoID: String,
            date: Date,
            pixelWidth: Int,
            pixelHeight: Int,
            byteSize: Int64,
            imageData: Data
        ) {
            self.asset = nil
            self.byteSize = byteSize
            self.isEdited = false
            self.demoID = demoID
            self.demoDate = date
            self.demoPixelWidth = pixelWidth
            self.demoPixelHeight = pixelHeight
            self.demoImageData = imageData
        }

        var id: String { asset?.localIdentifier ?? demoID ?? "" }
        var creationDate: Date? { asset?.creationDate ?? demoDate }
        var pixelWidth: Int { asset?.pixelWidth ?? demoPixelWidth }
        var pixelHeight: Int { asset?.pixelHeight ?? demoPixelHeight }
        var isFavorite: Bool { asset?.isFavorite ?? false }
        var isScreenshot: Bool {
            asset?.mediaSubtypes.contains(.photoScreenshot) ?? false
        }

        var screenshotItem: ScreenshotItem {
            if let asset { return ScreenshotItem(asset: asset) }
            return ScreenshotItem(
                demoID: id,
                date: creationDate ?? Date(),
                pixelWidth: pixelWidth,
                pixelHeight: pixelHeight,
                imageData: demoImageData ?? Data(),
                byteSize: byteSize
            )
        }

        var keeperCandidate: PureLogic.KeeperCandidate {
            PureLogic.KeeperCandidate(
                id: id,
                pixelWidth: pixelWidth,
                pixelHeight: pixelHeight,
                byteSize: byteSize,
                isFavorite: isFavorite,
                isEdited: isEdited,
                creationDate: creationDate
            )
        }
    }

    /// 비슷한 사진 묶음. keeperID 1장은 남기는 것을 기본으로 제안한다.
    struct SimilarGroup: Identifiable {
        let id: String
        let items: [PhotoCandidate]
        let keeperID: String

        /// 기본 삭제 제안: 대표와 즐겨찾기를 뺀 나머지.
        var suggestedDeletionIDs: [String] {
            items
                .filter { $0.id != keeperID && !$0.isFavorite }
                .map { $0.id }
        }

        var reclaimableBytes: Int64 {
            PureLogic.reclaimableBytes(
                candidates: items.map { $0.keeperCandidate },
                keeperID: keeperID
            )
        }
    }

    enum Phase: Equatable {
        case idle
        case scanning
        case done
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var groups: [SimilarGroup] = []
    @Published private(set) var largeFiles: [PhotoCandidate] = []
    @Published private(set) var scannedCount = 0
    @Published private(set) var totalCount = 0
    /// iCloud에만 있어 기기에서 읽지 못한 장수. 조용히 빠뜨리지 않고 드러낸다.
    @Published private(set) var skippedCount = 0
    /// 스캔이 끝날 때마다 1씩 오른다. 화면이 기본 선택을 다시 잡는 신호.
    @Published private(set) var scanGeneration = 0

    private var scanTask: Task<Void, Never>?

    /// 기본 제안 삭제 대상 전체(그룹 기준). 큰 파일은 사용자가 직접 고른다.
    var suggestedDeletionIDs: Set<String> {
        Set(groups.flatMap { $0.suggestedDeletionIDs })
    }

    var totalReclaimableBytes: Int64 {
        groups.reduce(Int64(0)) { $0 + $1.reclaimableBytes }
    }

    var progress: Double {
        guard totalCount > 0 else { return 0 }
        return Double(scannedCount) / Double(totalCount)
    }

    // MARK: - 스캔

    /// 사진첩 전체(스크린샷만이 아니라 모든 사진)를 훑는다.
    /// - Parameters:
    ///   - maxDistance: 비슷하다고 볼 해밍거리 상한. 6이면 거의 같은 사진,
    ///     10이면 연사·약간 다른 구도까지 묶인다.
    ///   - largeFileMinBytes: 큰 파일로 볼 최소 용량.
    ///   - largeFileLimit: 큰 파일 목록 상한.
    func scan(
        maxDistance: Int = 6,
        largeFileMinBytes: Int64 = 5_000_000,
        largeFileLimit: Int = 100
    ) {
        guard phase != .scanning else { return }
        phase = .scanning
        scannedCount = 0
        skippedCount = 0
        totalCount = 0

        scanTask = Task {
            // 수만 장 열거가 화면을 멈추지 않게 백그라운드에서 가져온다.
            let assets = await Task.detached(priority: .userInitiated) {
                let options = PHFetchOptions()
                options.sortDescriptors = [
                    NSSortDescriptor(key: "creationDate", ascending: false)
                ]
                let result = PHAsset.fetchAssets(with: .image, options: options)
                var collected: [PHAsset] = []
                collected.reserveCapacity(result.count)
                result.enumerateObjects { asset, _, _ in
                    collected.append(asset)
                }
                return collected
            }.value
            if Task.isCancelled {
                self.phase = .idle
                return
            }
            self.totalCount = assets.count
            let outcome = await Self.collectHashes(assets: assets) { done, skipped in
                await MainActor.run {
                    self.scannedCount = done
                    self.skippedCount = skipped
                }
            }
            if Task.isCancelled {
                self.phase = .idle
                return
            }
            let built = await Task.detached(priority: .userInitiated) {
                Self.buildResults(
                    entries: outcome,
                    maxDistance: maxDistance,
                    largeFileMinBytes: largeFileMinBytes,
                    largeFileLimit: largeFileLimit
                )
            }.value
            self.groups = built.groups
            self.largeFiles = built.largeFiles
            self.phase = .done
            self.scanGeneration += 1
        }
    }

    #if DEBUG
    /// 데모 시드 전용: 실제 사진첩을 읽지 않고 결과를 채운다.
    func seedDemoResults(
        groups demoGroups: [[PhotoCandidate]],
        largeFiles demoLarge: [PhotoCandidate]
    ) {
        groups = demoGroups.map { items in
            let keeperID = PureLogic.pickKeeper(
                from: items.map { $0.keeperCandidate }
            )?.id ?? items.first?.id ?? ""
            return SimilarGroup(
                id: items.map { $0.id }.sorted().joined(separator: "|"),
                items: items,
                keeperID: keeperID
            )
        }
        largeFiles = demoLarge
        totalCount = demoGroups.flatMap { $0 }.count + demoLarge.count
        scannedCount = totalCount
        skippedCount = 0
        phase = .done
        scanGeneration += 1
    }
    #endif

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        if phase == .scanning { phase = .idle }
    }

    /// 삭제가 끝난 사진을 결과에서 걷어낸다. 그룹이 1장만 남으면 그룹을 없앤다.
    func removeDeleted(ids: Set<String>) {
        guard !ids.isEmpty else { return }
        groups = groups.compactMap { group in
            let remaining = group.items.filter { !ids.contains($0.id) }
            guard remaining.count > 1 else { return nil }
            let keeperID: String
            if remaining.contains(where: { $0.id == group.keeperID }) {
                keeperID = group.keeperID
            } else {
                keeperID = PureLogic.pickKeeper(
                    from: remaining.map { $0.keeperCandidate }
                )?.id ?? remaining[0].id
            }
            return SimilarGroup(id: group.id, items: remaining, keeperID: keeperID)
        }
        largeFiles.removeAll { ids.contains($0.id) }
    }

    // MARK: - 백그라운드 수집

    private struct Entry {
        let candidate: PhotoCandidate
        let hash: UInt64?
    }

    /// 썸네일 해시와 용량을 병렬로 모은다(동시 16장).
    /// 네트워크(iCloud 다운로드)는 쓰지 않는다 — 기기에 없는 사진은 skipped로 센다.
    private nonisolated static func collectHashes(
        assets: [PHAsset],
        progress: @Sendable (Int, Int) async -> Void
    ) async -> [Entry] {
        var entries: [Entry] = []
        entries.reserveCapacity(assets.count)
        var skipped = 0
        let chunkSize = 16
        var index = 0
        while index < assets.count {
            if Task.isCancelled { break }
            let chunk = Array(assets[index..<min(index + chunkSize, assets.count)])
            let chunkEntries = await withTaskGroup(of: Entry.self) { group in
                for asset in chunk {
                    group.addTask {
                        await makeEntry(for: asset)
                    }
                }
                var collected: [Entry] = []
                for await entry in group {
                    collected.append(entry)
                }
                return collected
            }
            skipped += chunkEntries.filter { $0.hash == nil }.count
            entries.append(contentsOf: chunkEntries)
            index += chunk.count
            await progress(entries.count, skipped)
        }
        return entries
    }

    private nonisolated static func makeEntry(for asset: PHAsset) async -> Entry {
        let resources = PHAssetResource.assetResources(for: asset)
        let byteSize = PhotoLibraryService.assetByteSize(asset)
        let isEdited = resources.contains { $0.type == .adjustmentData }
        let hash = await dHash(for: asset)
        return Entry(
            candidate: PhotoCandidate(asset: asset, byteSize: byteSize, isEdited: isEdited),
            hash: hash
        )
    }

    /// 작은 썸네일을 받아 9×8 그레이스케일로 줄여 dHash를 계산한다.
    private nonisolated static func dHash(for asset: PHAsset) async -> UInt64? {
        guard let image = await thumbnail(for: asset) else { return nil }
        guard let pixels = grayPixels(from: image) else { return nil }
        return PureLogic.dHash(grayPixels: pixels)
    }

    /// continuation은 정확히 1회만 resume한다.
    /// highQualityFormat은 콜백이 1회지만, 방어적으로 가드를 둔다.
    private nonisolated static func thumbnail(for asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let guardBox = ResumeGuard()
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 72, height: 64),
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                if guardBox.claim() {
                    continuation.resume(returning: image)
                }
            }
        }
    }

    /// 이미지를 가운데 기준으로 채워(crop) 9×8 그레이스케일 픽셀로 만든다.
    private nonisolated static func grayPixels(from image: UIImage) -> [UInt8]? {
        guard let cgImage = image.cgImage else { return nil }
        let width = PureLogic.dHashWidth
        let height = PureLogic.dHashHeight
        var pixels = [UInt8](repeating: 0, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        // 원본 비율을 유지하며 9×8 캔버스를 덮도록 그린다(넘치는 부분은 잘린다).
        let sourceWidth = CGFloat(cgImage.width)
        let sourceHeight = CGFloat(cgImage.height)
        guard sourceWidth > 0, sourceHeight > 0 else { return nil }
        let scale = max(CGFloat(width) / sourceWidth, CGFloat(height) / sourceHeight)
        let drawWidth = sourceWidth * scale
        let drawHeight = sourceHeight * scale
        let drawRect = CGRect(
            x: (CGFloat(width) - drawWidth) / 2,
            y: (CGFloat(height) - drawHeight) / 2,
            width: drawWidth,
            height: drawHeight
        )
        context.interpolationQuality = .medium
        context.draw(cgImage, in: drawRect)
        return pixels
    }

    // MARK: - 결과 조립 (순수 로직 경유)

    private nonisolated static func buildResults(
        entries: [Entry],
        maxDistance: Int,
        largeFileMinBytes: Int64,
        largeFileLimit: Int
    ) -> (groups: [SimilarGroup], largeFiles: [PhotoCandidate]) {
        let hashed = entries.filter { $0.hash != nil }
        let hashes = hashed.map { $0.hash ?? 0 }
        let clusters = PureLogic.clusterIndices(hashes: hashes, maxDistance: maxDistance)

        var groups: [SimilarGroup] = clusters.map { indices in
            let items = indices
                .map { hashed[$0].candidate }
                .sorted {
                    ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast)
                }
            let keeperID = PureLogic.pickKeeper(
                from: items.map { $0.keeperCandidate }
            )?.id ?? items[0].id
            return SimilarGroup(
                id: items.map { $0.id }.sorted().joined(separator: "|"),
                items: items,
                keeperID: keeperID
            )
        }
        groups.sort { $0.reclaimableBytes > $1.reclaimableBytes }

        let largeFiles = entries
            .map { $0.candidate }
            .filter { $0.byteSize >= largeFileMinBytes }
            .sorted { $0.byteSize > $1.byteSize }
            .prefix(max(0, largeFileLimit))

        return (groups, Array(largeFiles))
    }
}

/// continuation 이중 resume 방지용 1회 클레임 가드.
private final class ResumeGuard: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}
