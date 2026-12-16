import Foundation
import Photos

/// 사진첩의 스크린샷 1장을 가리키는 값 타입.
/// OCR 텍스트·보관 여부는 서비스가 별도로 들고, 이 모델은 자산 식별만 한다.
struct ScreenshotItem: Identifiable, Hashable {
    let asset: PHAsset

    var id: String { asset.localIdentifier }
    var creationDate: Date? { asset.creationDate }
    var pixelWidth: Int { asset.pixelWidth }
    var pixelHeight: Int { asset.pixelHeight }

    /// "2026-12-16 14:02" 형태의 짧은 날짜 표기.
    var shortDateString: String {
        guard let date = creationDate else { return "" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
