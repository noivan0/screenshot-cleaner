import Foundation

/// 무료 범위 사용량 추적. 서버 없이 UserDefaults만 쓴다.
/// - OCR 검색: 무료 월 20회 (MVP_SPEC). Pro는 무제한.
/// - 분류·삭제: 무료 무제한.
enum UsageLimits {
    /// 무료 OCR 월 한도.
    static let freeOCRPerMonth = 20

    private static let ocrCountKeyPrefix = "ocr_free_used_"

    /// "2026-12" 형태의 현재 월 키.
    private static var currentMonthKey: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: Date())
    }

    private static var ocrCountKey: String { ocrCountKeyPrefix + currentMonthKey }

    /// 이번 달 무료 OCR 사용 횟수.
    static var ocrUsedThisMonth: Int {
        UserDefaults.standard.integer(forKey: ocrCountKey)
    }

    /// 이번 달 무료 OCR 남은 횟수.
    static var ocrRemainingThisMonth: Int {
        max(0, freeOCRPerMonth - ocrUsedThisMonth)
    }

    /// 무료 OCR 1회 소비. 월이 바뀌면 키가 달라져 자동 초기화된다.
    static func consumeFreeOCR() {
        UserDefaults.standard.set(ocrUsedThisMonth + 1, forKey: ocrCountKey)
    }
}
