import Foundation

/// 스크린샷 목적별 분류. OCR 텍스트의 키워드로 온디바이스 판정한다.
/// 서버로 텍스트를 보내지 않는다.
enum ScreenshotCategory: String, CaseIterable, Identifiable {
    case all
    case receipt
    case ticket
    case code
    case chat
    case other

    var id: String { rawValue }

    /// Localizable 키.
    var titleKey: String { "category.\(rawValue)" }

    /// OCR 텍스트에서 키워드로 분류한다.
    /// 판정은 단위 테스트로 검증된 PureLogic.classify 하나로 통일한다
    /// (화면마다 다른 키워드 표를 쓰면 같은 사진이 다르게 분류된다).
    static func detect(from text: String) -> ScreenshotCategory {
        switch PureLogic.classify(text: text) {
        case .receipt: return .receipt
        case .ticket: return .ticket
        case .code: return .code
        case .chat: return .chat
        case .other: return .other
        }
    }
}
