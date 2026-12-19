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

    /// OCR 텍스트에서 키워드로 분류한다. 아무 키워드도 없으면 .other.
    static func detect(from text: String) -> ScreenshotCategory {
        let lower = text.lowercased()
        let hasAny: ([String]) -> Bool = { keywords in
            keywords.contains { lower.contains($0) }
        }
        if hasAny(["영수증", "결제", "주문", "receipt", "total", "합계", "금액", "카드", "領収書", "合計", "注文", "支払"]) {
            return .receipt
        }
        if hasAny(["티켓", "예매", "탑승", "ticket", "boarding", "예약", "좌석", "입장", "チケット", "予約", "搭乗", "座席"]) {
            return .ticket
        }
        if hasAny(["인증", "코드", "code", "verification", "otp", "비밀번호", "인증번호", "認証", "コード", "パスワード"]) {
            return .code
        }
        if hasAny(["채팅", "대화", "chat", "카톡", "메시지", "톡", "チャット", "メッセージ"]) {
            return .chat
        }
        return .other
    }
}
