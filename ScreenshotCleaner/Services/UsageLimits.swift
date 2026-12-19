import Foundation

/// 무료 범위 사용량 추적. 서버 없이 UserDefaults만 쓴다.
/// - 찾기(OCR 색인·검색): 무료 무제한. 쿼터 없음.
/// - 비우기(삭제 행동): 무료 월 50장. Pro는 무제한.
/// 카운터는 삭제가 실제로 성공한 뒤에만 소비한다(취소·실패는 미소비).
/// 재설치하면 초기화된다(온디바이스 전용 설계의 수용 범위).
enum UsageLimits {
    /// 무료 삭제 월 한도(장).
    static let freeDeletionsPerMonth = 50

    private static let deletionCountKeyPrefix = "deletions_free_used_"

    /// "2026-12" 형태의 현재 월 키. 로케일·달력 영향 없이 고정한다.
    private static var currentMonthKey: String {
        let parts = Calendar(identifier: .gregorian)
            .dateComponents([.year, .month], from: Date())
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    private static var deletionCountKey: String {
        deletionCountKeyPrefix + currentMonthKey
    }

    /// 이번 달 무료로 삭제한 장수.
    static var deletionsUsedThisMonth: Int {
        UserDefaults.standard.integer(forKey: deletionCountKey)
    }

    /// 이번 달 무료 삭제 남은 장수.
    static var deletionsRemainingThisMonth: Int {
        max(0, freeDeletionsPerMonth - deletionsUsedThisMonth)
    }

    /// 이 장수를 지금 삭제할 수 있는가. 부분 삭제는 하지 않는다:
    /// 한도를 넘는 일괄 삭제는 전부 막고 페이월로 보낸다.
    static func canDelete(count: Int, isPro: Bool) -> Bool {
        isPro || count <= deletionsRemainingThisMonth
    }

    /// 삭제 성공 후 소비 기록. Pro는 기록하지 않는다.
    static func consumeDeletions(count: Int, isPro: Bool) {
        guard !isPro, count > 0 else { return }
        UserDefaults.standard.set(deletionsUsedThisMonth + count,
                                  forKey: deletionCountKey)
    }
}
