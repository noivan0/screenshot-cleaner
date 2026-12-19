import Foundation
import Photos

/// 스크린샷 1장을 가리키는 값 타입.
/// OCR 텍스트·보관 여부는 서비스가 별도로 들고, 이 모델은 자산 식별만 한다.
///
/// DEBUG 데모 시드용으로 PHAsset 없이 이미지 데이터를 직접 드는 경우도 있다
/// (스크린샷 하위 유형은 PhotoKit으로 만들 수 없어서다). 릴리스에서는
/// 데모 항목이 생기지 않는다 — 생성 경로가 전부 #if DEBUG 안에 있다.
struct ScreenshotItem: Identifiable, Hashable {
    let asset: PHAsset?
    private let demoID: String?
    private let demoDate: Date?
    private let demoPixelWidth: Int
    private let demoPixelHeight: Int
    /// 데모 항목의 이미지 데이터. 실제 항목은 nil.
    let demoImageData: Data?
    /// 데모 항목의 표시용 용량. 실제 항목은 0(서비스가 따로 측정).
    let demoByteSize: Int64

    init(asset: PHAsset) {
        self.asset = asset
        self.demoID = nil
        self.demoDate = nil
        self.demoPixelWidth = 0
        self.demoPixelHeight = 0
        self.demoImageData = nil
        self.demoByteSize = 0
    }

    init(
        demoID: String,
        date: Date,
        pixelWidth: Int,
        pixelHeight: Int,
        imageData: Data,
        byteSize: Int64
    ) {
        self.asset = nil
        self.demoID = demoID
        self.demoDate = date
        self.demoPixelWidth = pixelWidth
        self.demoPixelHeight = pixelHeight
        self.demoImageData = imageData
        self.demoByteSize = byteSize
    }

    var isDemo: Bool { asset == nil }
    var id: String { asset?.localIdentifier ?? demoID ?? "" }
    var creationDate: Date? { asset?.creationDate ?? demoDate }
    var pixelWidth: Int { asset?.pixelWidth ?? demoPixelWidth }
    var pixelHeight: Int { asset?.pixelHeight ?? demoPixelHeight }

    static func == (lhs: ScreenshotItem, rhs: ScreenshotItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    /// 로케일에 맞는 짧은 날짜 표기.
    var shortDateString: String {
        guard let date = creationDate else { return "" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
