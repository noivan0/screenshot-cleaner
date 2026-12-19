import XCTest
@testable import ScreenshotCleaner

/// PureLogic 단위 테스트. 날짜·사용량은 주입하므로 실행 시점과 무관하다.
/// 테스트 타깃 등록은 코디네이터/CI 단계에서 한다.
final class PureLogicTests: XCTestCase {

    // MARK: - 삭제 쿼터

    func testMonthKeyUsesInjectedDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let date = calendar.date(
            from: DateComponents(year: 2026, month: 12, day: 19)
        ) ?? Date()
        XCTAssertEqual(PureLogic.monthKey(for: date, calendar: calendar), "2026-12")
    }

    func testDeleteRemainingFreeBoundary() {
        XCTAssertEqual(PureLogic.deleteRemaining(usedThisMonth: 0, isPro: false), 50)
        XCTAssertEqual(PureLogic.deleteRemaining(usedThisMonth: 49, isPro: false), 1)
        XCTAssertEqual(PureLogic.deleteRemaining(usedThisMonth: 50, isPro: false), 0)
        XCTAssertEqual(PureLogic.deleteRemaining(usedThisMonth: 80, isPro: false), 0)
    }

    func testDeleteRemainingProIsUnlimited() {
        XCTAssertNil(PureLogic.deleteRemaining(usedThisMonth: 10_000, isPro: true))
        XCTAssertTrue(PureLogic.canDelete(count: 10_000, usedThisMonth: 10_000, isPro: true))
    }

    func testCanDeleteBoundary() {
        XCTAssertTrue(PureLogic.canDelete(count: 50, usedThisMonth: 0, isPro: false))
        XCTAssertFalse(PureLogic.canDelete(count: 51, usedThisMonth: 0, isPro: false))
        XCTAssertTrue(PureLogic.canDelete(count: 0, usedThisMonth: 50, isPro: false))
    }

    func testAllowedDeleteCountPartial() {
        XCTAssertEqual(
            PureLogic.allowedDeleteCount(requested: 30, usedThisMonth: 40, isPro: false),
            10
        )
        XCTAssertEqual(
            PureLogic.allowedDeleteCount(requested: 30, usedThisMonth: 0, isPro: true),
            30
        )
    }

    func testVaultLimit() {
        XCTAssertTrue(PureLogic.canAddToVault(currentCount: 9, isPro: false))
        XCTAssertFalse(PureLogic.canAddToVault(currentCount: 10, isPro: false))
        XCTAssertFalse(PureLogic.canAddToVault(currentCount: 8, adding: 3, isPro: false))
        XCTAssertTrue(PureLogic.canAddToVault(currentCount: 10_000, isPro: true))
        XCTAssertEqual(PureLogic.vaultRemaining(currentCount: 3, isPro: false), 7)
        XCTAssertNil(PureLogic.vaultRemaining(currentCount: 3, isPro: true))
    }

    // MARK: - dHash·해밍거리

    func testDHashIncreasingGradientIsZero() {
        // 왼쪽에서 오른쪽으로 밝아지면 "왼쪽 > 오른쪽"이 항상 거짓이다.
        var pixels: [UInt8] = []
        for _ in 0..<8 {
            pixels.append(contentsOf: [0, 30, 60, 90, 120, 150, 180, 210, 240])
        }
        XCTAssertEqual(PureLogic.dHash(grayPixels: pixels), 0)
    }

    func testDHashDecreasingGradientIsAllOnes() {
        var pixels: [UInt8] = []
        for _ in 0..<8 {
            pixels.append(contentsOf: [240, 210, 180, 150, 120, 90, 60, 30, 0])
        }
        XCTAssertEqual(PureLogic.dHash(grayPixels: pixels), UInt64.max)
    }

    func testDHashRejectsWrongSize() {
        XCTAssertNil(PureLogic.dHash(grayPixels: [UInt8](repeating: 0, count: 64)))
        XCTAssertNil(PureLogic.dHash(grayPixels: []))
    }

    func testHammingDistance() {
        XCTAssertEqual(PureLogic.hammingDistance(0, 0), 0)
        XCTAssertEqual(PureLogic.hammingDistance(0, UInt64.max), 64)
        XCTAssertEqual(PureLogic.hammingDistance(0b1010, 0b1001), 2)
    }

    // MARK: - 클러스터링

    func testClusterGroupsSimilarHashes() {
        // 0과 1은 거리 1, 2는 둘 다와 거리가 멀다.
        let groups = PureLogic.clusterIndices(
            hashes: [0, 0b1, UInt64.max],
            maxDistance: 6
        )
        XCTAssertEqual(groups, [[0, 1]])
    }

    func testClusterIsTransitive() {
        // A-B 거리 4, B-C 거리 4, A-C 거리 8이어도 한 그룹으로 이어진다.
        let a: UInt64 = 0
        let b: UInt64 = 0b1111
        let c: UInt64 = 0b1111_1111
        let groups = PureLogic.clusterIndices(hashes: [a, b, c], maxDistance: 4)
        XCTAssertEqual(groups, [[0, 1, 2]])
    }

    func testClusterThresholdBoundary() {
        // 거리 정확히 6이면 묶이고, 5 상한이면 묶이지 않는다.
        let hashes: [UInt64] = [0, 0b11_1111]
        XCTAssertEqual(
            PureLogic.clusterIndices(hashes: hashes, maxDistance: 6),
            [[0, 1]]
        )
        XCTAssertEqual(
            PureLogic.clusterIndices(hashes: hashes, maxDistance: 5),
            []
        )
    }

    func testClusterEmptyAndSingle() {
        XCTAssertEqual(PureLogic.clusterIndices(hashes: [], maxDistance: 6), [])
        XCTAssertEqual(PureLogic.clusterIndices(hashes: [42], maxDistance: 6), [])
    }

    // MARK: - keeper 선정

    private func candidate(
        id: String,
        width: Int = 1000,
        height: Int = 1000,
        bytes: Int64 = 1_000_000,
        favorite: Bool = false,
        edited: Bool = false,
        date: Date? = nil
    ) -> PureLogic.KeeperCandidate {
        PureLogic.KeeperCandidate(
            id: id,
            pixelWidth: width,
            pixelHeight: height,
            byteSize: bytes,
            isFavorite: favorite,
            isEdited: edited,
            creationDate: date
        )
    }

    func testKeeperFavoriteWinsOverResolution() {
        let favorite = candidate(id: "fav", width: 100, height: 100, favorite: true)
        let huge = candidate(id: "huge", width: 8000, height: 8000, bytes: 50_000_000)
        XCTAssertEqual(
            PureLogic.pickKeeper(from: [huge, favorite])?.id,
            "fav"
        )
    }

    func testKeeperHigherResolutionWins() {
        let small = candidate(id: "small", width: 500, height: 500)
        let large = candidate(id: "large", width: 4000, height: 3000)
        XCTAssertEqual(PureLogic.pickKeeper(from: [small, large])?.id, "large")
    }

    func testKeeperEditedWinsAtSameResolution() {
        let plain = candidate(id: "plain")
        let edited = candidate(id: "edited", edited: true)
        XCTAssertEqual(PureLogic.pickKeeper(from: [plain, edited])?.id, "edited")
    }

    func testKeeperTieBreakIsDeterministic() {
        let later = candidate(
            id: "b",
            date: Date(timeIntervalSince1970: 2000)
        )
        let earlier = candidate(
            id: "a",
            date: Date(timeIntervalSince1970: 1000)
        )
        // 같은 점수·용량이면 먼저 찍은 쪽이 대표다. 순서가 바뀌어도 같다.
        XCTAssertEqual(PureLogic.pickKeeper(from: [later, earlier])?.id, "a")
        XCTAssertEqual(PureLogic.pickKeeper(from: [earlier, later])?.id, "a")
        XCTAssertNil(PureLogic.pickKeeper(from: []))
    }

    func testReclaimableBytesExcludesKeeper() {
        let items = [
            candidate(id: "keep", bytes: 3_000_000),
            candidate(id: "drop1", bytes: 2_000_000),
            candidate(id: "drop2", bytes: 1_500_000),
        ]
        XCTAssertEqual(
            PureLogic.reclaimableBytes(candidates: items, keeperID: "keep"),
            3_500_000
        )
    }

    // MARK: - 스니펫

    func testSnippetFindsCaseInsensitive() {
        let text = "Your Verification Code is 123456. Do not share it."
        let snippet = PureLogic.snippet(of: text, matching: "verification code")
        XCTAssertTrue(snippet.contains("Verification Code"))
    }

    func testSnippetIgnoresDiacritics() {
        let text = "Le café du matin est prêt depuis longtemps déjà"
        let snippet = PureLogic.snippet(of: text, matching: "cafe")
        XCTAssertTrue(snippet.contains("café"))
        XCTAssertTrue(PureLogic.matches(text: text, query: "CAFE"))
    }

    func testSnippetAddsEllipsisAndCollapsesWhitespace() {
        let longPrefix = String(repeating: "앞부분 ", count: 30)
        let text = longPrefix + "\n\n인증번호 987654\n" + String(repeating: "뒷부분 ", count: 30)
        let snippet = PureLogic.snippet(of: text, matching: "인증번호")
        XCTAssertTrue(snippet.hasPrefix("…"))
        XCTAssertTrue(snippet.hasSuffix("…"))
        XCTAssertFalse(snippet.contains("\n"))
        XCTAssertTrue(snippet.contains("인증번호 987654"))
    }

    func testSnippetFallbackWhenNoMatch() {
        let text = String(repeating: "가", count: 200)
        let snippet = PureLogic.snippet(of: text, matching: "없는말")
        XCTAssertEqual(snippet.count, 80)
        XCTAssertFalse(PureLogic.matches(text: text, query: "없는말"))
        XCTAssertFalse(PureLogic.matches(text: text, query: "  "))
    }

    // MARK: - 카테고리 분류

    func testClassifyEnglish() {
        XCTAssertEqual(
            PureLogic.classify(text: "Receipt\nSubtotal $10\nPayment done"),
            .receipt
        )
        XCTAssertEqual(
            PureLogic.classify(text: "Boarding pass, seat 14A, gate 7"),
            .ticket
        )
        XCTAssertEqual(
            PureLogic.classify(text: "Your verification code is 123456"),
            .code
        )
    }

    func testClassifyKorean() {
        XCTAssertEqual(
            PureLogic.classify(text: "영수증 합계 12,000원 카드승인"),
            .receipt
        )
        XCTAssertEqual(
            PureLogic.classify(text: "탑승권 좌석 14A 예약번호 ABC"),
            .ticket
        )
        XCTAssertEqual(
            PureLogic.classify(text: "인증번호는 987654입니다"),
            .code
        )
        XCTAssertEqual(
            PureLogic.classify(text: "채팅 메시지 3개"),
            .chat
        )
    }

    func testClassifyJapanese() {
        XCTAssertEqual(
            PureLogic.classify(text: "レシート 合計 1,200円 支払い済み"),
            .receipt
        )
        XCTAssertEqual(
            PureLogic.classify(text: "搭乗券 座席 14A 予約番号 XYZ"),
            .ticket
        )
        XCTAssertEqual(
            PureLogic.classify(text: "認証コードは 123456 です"),
            .code
        )
    }

    func testClassifyOtherAndScorePriority() {
        XCTAssertEqual(PureLogic.classify(text: "오늘 날씨 맑음"), .other)
        XCTAssertEqual(PureLogic.classify(text: ""), .other)
        // 적중 수가 많은 쪽이 이긴다: 영수증 키워드 2개 vs 채팅 1개.
        XCTAssertEqual(
            PureLogic.classify(text: "영수증 합계 채팅"),
            .receipt
        )
    }
}
