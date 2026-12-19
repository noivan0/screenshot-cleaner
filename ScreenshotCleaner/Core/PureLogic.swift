import Foundation

/// 순수 로직 모음. Foundation만 의존한다 — PhotoKit·SwiftUI 타입을 들이지 않는다.
/// 날짜·사용량은 주입받아 판정하므로 단위 테스트가 가능하다.
/// (향후 CleanerCore 패키지로 분리할 때 이 파일이 그대로 이동한다.)
enum PureLogic {

    // MARK: - 무료 한도 판정 (SPEC: 삭제 월 50장, 금고 10장, Pro 무제한)

    static let freeMonthlyDeleteLimit = 50
    static let freeVaultLimit = 10

    /// "2026-12" 형태의 월 키. 로케일·달력 영향을 받지 않게 POSIX로 고정한다.
    static func monthKey(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        let year = components.year ?? 0
        let month = components.month ?? 0
        return String(format: "%04d-%02d", year, month)
    }

    /// 이번 달 남은 무료 삭제 장수. Pro는 nil(무제한).
    static func deleteRemaining(usedThisMonth: Int, isPro: Bool) -> Int? {
        if isPro { return nil }
        return max(0, freeMonthlyDeleteLimit - max(0, usedThisMonth))
    }

    /// 요청 장수를 전부 삭제할 수 있는가.
    static func canDelete(count: Int, usedThisMonth: Int, isPro: Bool) -> Bool {
        if count <= 0 { return true }
        guard let remaining = deleteRemaining(usedThisMonth: usedThisMonth, isPro: isPro) else {
            return true
        }
        return count <= remaining
    }

    /// 요청 중 지금 삭제 가능한 장수(부분 허용 안내용).
    static func allowedDeleteCount(requested: Int, usedThisMonth: Int, isPro: Bool) -> Int {
        if requested <= 0 { return 0 }
        guard let remaining = deleteRemaining(usedThisMonth: usedThisMonth, isPro: isPro) else {
            return requested
        }
        return min(requested, remaining)
    }

    /// 금고에 더 넣을 수 있는가. Pro는 무제한.
    static func canAddToVault(currentCount: Int, adding: Int = 1, isPro: Bool) -> Bool {
        if isPro { return true }
        return max(0, currentCount) + max(0, adding) <= freeVaultLimit
    }

    /// 금고 남은 자리. Pro는 nil(무제한).
    static func vaultRemaining(currentCount: Int, isPro: Bool) -> Int? {
        if isPro { return nil }
        return max(0, freeVaultLimit - max(0, currentCount))
    }

    // MARK: - dHash (차이 해시)

    /// dHash 입력 규격: 가로 9 × 세로 8 그레이스케일.
    static let dHashWidth = 9
    static let dHashHeight = 8

    /// 9×8 그레이스케일 픽셀(행 우선, 0~255)에서 64비트 dHash를 만든다.
    /// 각 행에서 왼쪽 픽셀이 오른쪽보다 밝으면 1, 아니면 0.
    /// 픽셀 수가 규격과 다르면 nil.
    static func dHash(grayPixels: [UInt8]) -> UInt64? {
        guard grayPixels.count == dHashWidth * dHashHeight else { return nil }
        var hash: UInt64 = 0
        var bitIndex = 0
        for row in 0..<dHashHeight {
            let base = row * dHashWidth
            for column in 0..<(dHashWidth - 1) {
                if grayPixels[base + column] > grayPixels[base + column + 1] {
                    hash |= UInt64(1) << UInt64(bitIndex)
                }
                bitIndex += 1
            }
        }
        return hash
    }

    /// 두 해시가 다른 비트 수. 0이면 동일, 작을수록 비슷하다.
    static func hammingDistance(_ lhs: UInt64, _ rhs: UInt64) -> Int {
        (lhs ^ rhs).nonzeroBitCount
    }

    // MARK: - 유사 그룹 클러스터링 (union-find)

    /// 해밍거리 maxDistance 이하인 쌍을 같은 그룹으로 묶는다(전이적 연결 포함).
    /// 반환: 크기 2 이상인 그룹만, 각 그룹은 인덱스 오름차순,
    /// 그룹 순서는 첫 인덱스 오름차순으로 결정적이다.
    /// 쌍 비교 O(n²) — 수천 장 규모에서는 수백만 회 비교로 충분하고,
    /// 호출 측(DuplicateEngine)이 백그라운드에서 실행한다.
    static func clusterIndices(hashes: [UInt64], maxDistance: Int) -> [[Int]] {
        guard hashes.count > 1, maxDistance >= 0 else { return [] }
        var unionFind = UnionFind(count: hashes.count)
        for i in 0..<hashes.count {
            for j in (i + 1)..<hashes.count {
                if hammingDistance(hashes[i], hashes[j]) <= maxDistance {
                    unionFind.union(i, j)
                }
            }
        }
        var groupsByRoot: [Int: [Int]] = [:]
        for index in 0..<hashes.count {
            groupsByRoot[unionFind.find(index), default: []].append(index)
        }
        return groupsByRoot.values
            .filter { $0.count > 1 }
            .map { $0.sorted() }
            .sorted { ($0.first ?? 0) < ($1.first ?? 0) }
    }

    // MARK: - 대표(keeper) 선정

    /// 대표 선정 입력. 사진 프레임워크 타입 없이 값만 받는다.
    struct KeeperCandidate: Equatable {
        let id: String
        let pixelWidth: Int
        let pixelHeight: Int
        let byteSize: Int64
        let isFavorite: Bool
        let isEdited: Bool
        let creationDate: Date?

        init(
            id: String,
            pixelWidth: Int,
            pixelHeight: Int,
            byteSize: Int64,
            isFavorite: Bool,
            isEdited: Bool,
            creationDate: Date?
        ) {
            self.id = id
            self.pixelWidth = pixelWidth
            self.pixelHeight = pixelHeight
            self.byteSize = byteSize
            self.isFavorite = isFavorite
            self.isEdited = isEdited
            self.creationDate = creationDate
        }
    }

    /// 대표 점수. 즐겨찾기가 압도적으로 우선하고(사용자 의사 존중),
    /// 그다음 편집본(손댄 사진), 해상도, 용량 순으로 가중한다.
    /// 해상도·용량 기여에는 상한을 둬 즐겨찾기 가중치를 넘지 못하게 한다.
    static func keeperScore(_ candidate: KeeperCandidate) -> Int {
        var score = 0
        if candidate.isFavorite { score += 1_000_000 }
        if candidate.isEdited { score += 20_000 }
        let pixels = max(0, candidate.pixelWidth) * max(0, candidate.pixelHeight)
        score += min(pixels / 10_000, 30_000)
        score += Int(min(max(0, candidate.byteSize) / 100_000, 5_000))
        return score
    }

    /// 대표 1장을 고른다. 동점이면 용량 큰 쪽, 그다음 먼저 찍은 쪽,
    /// 마지막으로 id 사전순으로 결정적으로 가른다.
    static func pickKeeper(from candidates: [KeeperCandidate]) -> KeeperCandidate? {
        candidates.max { lhs, rhs in
            let lhsScore = keeperScore(lhs)
            let rhsScore = keeperScore(rhs)
            if lhsScore != rhsScore { return lhsScore < rhsScore }
            if lhs.byteSize != rhs.byteSize { return lhs.byteSize < rhs.byteSize }
            let lhsDate = lhs.creationDate ?? .distantFuture
            let rhsDate = rhs.creationDate ?? .distantFuture
            if lhsDate != rhsDate { return lhsDate > rhsDate }
            return lhs.id > rhs.id
        }
    }

    /// 대표를 남기고 나머지를 지울 때 아끼는 용량.
    static func reclaimableBytes(candidates: [KeeperCandidate], keeperID: String) -> Int64 {
        candidates
            .filter { $0.id != keeperID }
            .reduce(Int64(0)) { $0 + max(0, $1.byteSize) }
    }

    // MARK: - 검색 스니펫 (유니코드 안전)

    /// 텍스트가 검색어를 포함하는가. 대소문자·다이어크리틱을 무시하고
    /// 원본 문자열에서 직접 찾으므로 인덱스 변환 버그가 없다.
    static func matches(text: String, query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return false }
        return text.range(
            of: needle,
            options: [.caseInsensitive, .diacriticInsensitive]
        ) != nil
    }

    /// 검색어 주변만 잘라 보여준다. 찾지 못하면 앞부분을 보여준다.
    /// 줄바꿈·연속 공백은 한 칸으로 접는다.
    static func snippet(
        of text: String,
        matching query: String,
        contextBefore: Int = 20,
        contextAfter: Int = 40,
        fallbackLength: Int = 80
    ) -> String {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let collapsed: (String) -> String = { value in
            value
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }
        guard !needle.isEmpty,
              let range = text.range(
                  of: needle,
                  options: [.caseInsensitive, .diacriticInsensitive]
              )
        else {
            return collapsed(String(text.prefix(max(0, fallbackLength))))
        }
        let start = text.index(
            range.lowerBound,
            offsetBy: -max(0, contextBefore),
            limitedBy: text.startIndex
        ) ?? text.startIndex
        let end = text.index(
            range.upperBound,
            offsetBy: max(0, contextAfter),
            limitedBy: text.endIndex
        ) ?? text.endIndex
        var result = collapsed(String(text[start..<end]))
        if start != text.startIndex { result = "…" + result }
        if end != text.endIndex { result += "…" }
        return result
    }

    // MARK: - 카테고리 분류 (en/ko/ja 키워드)

    /// OCR 텍스트 목적 분류. 기존 ScreenshotCategory와 rawValue가 1:1로 대응한다.
    enum ContentCategory: String, CaseIterable, Equatable {
        case receipt
        case ticket
        case code
        case chat
        case other

        var titleKey: String { "category.\(rawValue)" }
    }

    /// 언어별 키워드 팩. 짧아서 오탐이 잦은 토큰(예: "톡", "line")은 넣지 않는다.
    private static let categoryKeywords: [(ContentCategory, [String])] = [
        (.receipt, [
            // en
            "receipt", "payment", "invoice", "order total", "amount due", "subtotal",
            // ko
            "영수증", "결제", "주문번호", "합계", "금액", "송금", "입금", "카드승인",
            // ja
            "レシート", "合計", "支払い", "注文番号", "金額", "領収書",
        ]),
        (.ticket, [
            // en
            "ticket", "boarding", "reservation", "seat ", "gate ", "flight",
            // ko
            "티켓", "예매", "탑승", "예약번호", "좌석", "입장권", "항공편",
            // ja
            "チケット", "予約番号", "搭乗", "座席", "入場券", "フライト",
        ]),
        (.code, [
            // en
            "verification code", "one-time", "passcode", "otp", "security code",
            // ko
            "인증번호", "인증코드", "비밀번호", "보안코드",
            // ja
            "認証コード", "確認コード", "パスワード", "ワンタイム",
        ]),
        (.chat, [
            // en
            "chat", "message", "conversation",
            // ko
            "채팅", "대화", "카톡", "메시지",
            // ja
            "チャット", "メッセージ", "トーク履歴",
        ]),
    ]

    /// 키워드 적중 수(중복 키워드는 1회만)로 점수를 매겨 가장 높은 분류를 고른다.
    /// 동점이면 receipt > ticket > code > chat 순(기존 우선순위 유지).
    /// 아무것도 적중하지 않으면 .other.
    static func classify(text: String) -> ContentCategory {
        let lower = text.lowercased()
        guard !lower.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .other
        }
        var best: ContentCategory = .other
        var bestScore = 0
        for (category, keywords) in categoryKeywords {
            let score = keywords.reduce(0) { partial, keyword in
                partial + (lower.contains(keyword) ? 1 : 0)
            }
            if score > bestScore {
                bestScore = score
                best = category
            }
        }
        return best
    }
}

/// 경로 압축 union-find. PureLogic 내부 전용.
private struct UnionFind {
    private var parent: [Int]

    init(count: Int) {
        parent = Array(0..<count)
    }

    mutating func find(_ index: Int) -> Int {
        var root = index
        while parent[root] != root {
            root = parent[root]
        }
        var current = index
        while parent[current] != root {
            let next = parent[current]
            parent[current] = root
            current = next
        }
        return root
    }

    mutating func union(_ lhs: Int, _ rhs: Int) {
        let lhsRoot = find(lhs)
        let rhsRoot = find(rhs)
        if lhsRoot != rhsRoot {
            parent[max(lhsRoot, rhsRoot)] = min(lhsRoot, rhsRoot)
        }
    }
}
