package com.kimdoosi.sievly.core

import java.text.Normalizer
import java.util.Calendar
import java.util.Locale
import kotlin.math.max
import kotlin.math.min

/**
 * 순수 로직 모음. Android 프레임워크 타입을 들이지 않는다 — 단위 테스트 대상.
 * iOS판 PureLogic.swift와 판정이 1:1로 같아야 한다(플랫폼 간 한도·분류 불일치 방지).
 */
object PureLogic {

    // 무료 한도 (SPEC: 삭제 월 50장, 금고 10장, Pro 무제한, 찾기 무제한)
    const val FREE_MONTHLY_DELETE_LIMIT = 50
    const val FREE_VAULT_LIMIT = 10

    /** "2026-12" 형태의 월 키. 로케일 영향을 받지 않게 고정한다. */
    fun monthKey(calendar: Calendar = Calendar.getInstance()): String =
        String.format(Locale.US, "%04d-%02d", calendar.get(Calendar.YEAR), calendar.get(Calendar.MONTH) + 1)

    /** 이번 달 남은 무료 삭제 장수. Pro는 null(무제한). */
    fun deleteRemaining(usedThisMonth: Int, isPro: Boolean): Int? =
        if (isPro) null else max(0, FREE_MONTHLY_DELETE_LIMIT - max(0, usedThisMonth))

    fun canDelete(count: Int, usedThisMonth: Int, isPro: Boolean): Boolean {
        if (count <= 0) return true
        val remaining = deleteRemaining(usedThisMonth, isPro) ?: return true
        return count <= remaining
    }

    fun canAddToVault(currentCount: Int, adding: Int = 1, isPro: Boolean): Boolean =
        isPro || max(0, currentCount) + max(0, adding) <= FREE_VAULT_LIMIT

    fun vaultRemaining(currentCount: Int, isPro: Boolean): Int? =
        if (isPro) null else max(0, FREE_VAULT_LIMIT - max(0, currentCount))

    // dHash (차이 해시) — 입력 규격: 가로 9 × 세로 8 그레이스케일
    const val DHASH_WIDTH = 9
    const val DHASH_HEIGHT = 8

    fun dHash(grayPixels: IntArray): ULong? {
        if (grayPixels.size != DHASH_WIDTH * DHASH_HEIGHT) return null
        var hash = 0uL
        var bitIndex = 0
        for (row in 0 until DHASH_HEIGHT) {
            val base = row * DHASH_WIDTH
            for (col in 0 until DHASH_WIDTH - 1) {
                if (grayPixels[base + col] > grayPixels[base + col + 1]) {
                    hash = hash or (1uL shl bitIndex)
                }
                bitIndex++
            }
        }
        return hash
    }

    fun hammingDistance(a: ULong, b: ULong): Int = (a xor b).countOneBits()

    /**
     * 해밍거리 maxDistance 이하인 쌍을 같은 그룹으로 묶는다(전이적 연결 포함).
     * 전쌍 O(n²) 비교를 피한다: 동일 해시는 대표 1개로 합치고, 64비트를
     * (maxDistance+1)개 구간으로 나눠 구간 값이 같은 후보 쌍만 비교한다
     * (비둘기집 원리 — 거리 d 이하인 두 해시는 최소 한 구간이 완전히 같다).
     * 반환: 크기 2 이상 그룹만, 인덱스 오름차순, 그룹 순서는 첫 인덱스 오름차순.
     */
    fun clusterIndices(hashes: List<ULong>, maxDistance: Int): List<List<Int>> {
        if (hashes.size <= 1 || maxDistance < 0) return emptyList()
        val uf = UnionFind(hashes.size)

        val representativeByHash = HashMap<ULong, Int>()
        val representatives = mutableListOf<Int>()
        hashes.forEachIndexed { index, hash ->
            val rep = representativeByHash[hash]
            if (rep != null) uf.union(rep, index)
            else {
                representativeByHash[hash] = index
                representatives.add(index)
            }
        }
        if (representatives.size <= 1) return finishClusters(uf, hashes.size)
        if (maxDistance >= 64) {
            representatives.drop(1).forEach { uf.union(representatives[0], it) }
            return finishClusters(uf, hashes.size)
        }

        val bandCount = maxDistance + 1
        val compared = HashSet<Long>()
        for (band in 0 until bandCount) {
            val startBit = band * 64 / bandCount
            val endBit = (band + 1) * 64 / bandCount
            val width = endBit - startBit
            val mask = if (width >= 64) ULong.MAX_VALUE else ((1uL shl width) - 1uL)
            val buckets = HashMap<ULong, MutableList<Int>>()
            for (index in representatives) {
                val key = (hashes[index] shr startBit) and mask
                buckets.getOrPut(key) { mutableListOf() }.add(index)
            }
            for (bucket in buckets.values) {
                if (bucket.size <= 1) continue
                for (i in bucket.indices) for (j in i + 1 until bucket.size) {
                    val a = min(bucket[i], bucket[j])
                    val b = max(bucket[i], bucket[j])
                    val pairKey = (a.toLong() shl 32) or b.toLong()
                    if (!compared.add(pairKey)) continue
                    if (hammingDistance(hashes[a], hashes[b]) <= maxDistance) uf.union(a, b)
                }
            }
        }
        return finishClusters(uf, hashes.size)
    }

    private fun finishClusters(uf: UnionFind, count: Int): List<List<Int>> {
        val byRoot = HashMap<Int, MutableList<Int>>()
        for (i in 0 until count) byRoot.getOrPut(uf.find(i)) { mutableListOf() }.add(i)
        return byRoot.values
            .filter { it.size > 1 }
            .map { it.sorted() }
            .sortedBy { it.first() }
    }

    // 대표(keeper) 선정
    data class KeeperCandidate(
        val id: Long,
        val pixelWidth: Int,
        val pixelHeight: Int,
        val byteSize: Long,
        val dateTakenMs: Long,
    )

    /** 해상도·용량 기여에 상한을 둬 한 요소가 판정을 지배하지 않게 한다. */
    fun keeperScore(c: KeeperCandidate): Long {
        var score = 0L
        val pixels = max(0, c.pixelWidth).toLong() * max(0, c.pixelHeight)
        score += min(pixels / 10_000, 30_000)
        score += min(max(0L, c.byteSize) / 100_000, 5_000)
        return score
    }

    /** 동점이면 용량 큰 쪽, 그다음 먼저 찍은 쪽, 마지막으로 id 순으로 결정적으로 가른다. */
    fun pickKeeper(candidates: List<KeeperCandidate>): KeeperCandidate? =
        candidates.maxWithOrNull(
            compareBy<KeeperCandidate> { keeperScore(it) }
                .thenBy { it.byteSize }
                .thenByDescending { if (it.dateTakenMs > 0) it.dateTakenMs else Long.MAX_VALUE }
                .thenByDescending { it.id },
        )

    fun reclaimableBytes(candidates: List<KeeperCandidate>, keeperId: Long): Long =
        candidates.filter { it.id != keeperId }.sumOf { max(0L, it.byteSize) }

    // 검색 매칭·스니펫 (대소문자·다이어크리틱 무시, 공백 토큰 AND)
    // NFD는 한글 음절도 자모로 분해하므로, 결합 문자 제거 후 NFC로 재조합해야
    // 원본과 인덱스가 어긋나지 않는다(스니펫 위치 계산 전제).
    private fun fold(s: String): String =
        Normalizer.normalize(
            Normalizer.normalize(s, Normalizer.Form.NFD)
                .replace(Regex("\\p{Mn}+"), ""),
            Normalizer.Form.NFC,
        ).lowercase(Locale.ROOT)

    fun matches(text: String, query: String): Boolean {
        val tokens = query.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (tokens.isEmpty()) return false
        val folded = fold(text)
        return tokens.all { folded.contains(fold(it)) }
    }

    fun snippet(text: String, query: String, contextBefore: Int = 20, contextAfter: Int = 40): String {
        val collapsed = text.split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
        val firstToken = query.trim().split(Regex("\\s+")).firstOrNull { it.isNotEmpty() }
            ?: return collapsed.take(80)
        val idx = fold(collapsed).indexOf(fold(firstToken))
        if (idx < 0) return collapsed.take(80)
        val start = max(0, idx - contextBefore)
        val end = min(collapsed.length, idx + firstToken.length + contextAfter)
        val prefix = if (start > 0) "…" else ""
        val suffix = if (end < collapsed.length) "…" else ""
        return prefix + collapsed.substring(start, end) + suffix
    }

    // 카테고리 분류 (en/ko/ja 키워드 — iOS와 동일 표)
    enum class ContentCategory { RECEIPT, TICKET, CODE, CHAT, OTHER }

    private val categoryKeywords: List<Pair<ContentCategory, List<String>>> = listOf(
        ContentCategory.RECEIPT to listOf(
            "receipt", "payment", "invoice", "order total", "amount due", "subtotal",
            "영수증", "결제", "주문번호", "합계", "금액", "송금", "입금", "카드승인",
            "レシート", "合計", "支払い", "注文番号", "金額", "領収書",
        ),
        ContentCategory.TICKET to listOf(
            "ticket", "boarding", "reservation", "seat ", "gate ", "flight",
            "티켓", "예매", "탑승", "예약번호", "좌석", "입장권", "항공편",
            "チケット", "予約番号", "搭乗", "座席", "入場券", "フライト",
        ),
        ContentCategory.CODE to listOf(
            "verification code", "one-time", "passcode", "otp", "security code",
            "인증번호", "인증코드", "비밀번호", "보안코드",
            "認証コード", "確認コード", "パスワード", "ワンタイム",
        ),
        ContentCategory.CHAT to listOf(
            "chat", "message", "conversation",
            "채팅", "대화", "카톡", "메시지",
            "チャット", "メッセージ", "トーク履歴",
        ),
    )

    /** 키워드 적중 수(중복 1회)로 점수를 매기고, 동점이면 표 순서 우선. */
    fun classify(text: String): ContentCategory {
        val lower = text.lowercase(Locale.ROOT)
        if (lower.isBlank()) return ContentCategory.OTHER
        var best = ContentCategory.OTHER
        var bestScore = 0
        for ((category, keywords) in categoryKeywords) {
            val score = keywords.count { lower.contains(it) }
            if (score > bestScore) {
                bestScore = score
                best = category
            }
        }
        return best
    }

    /** 사람이 읽는 용량. 숫자 표기는 로케일 고정(US)으로 결정적으로. */
    fun formatBytes(bytes: Long): String {
        if (bytes < 1024) return "$bytes B"
        val units = arrayOf("KB", "MB", "GB", "TB")
        var value = bytes.toDouble()
        var unit = -1
        while (value >= 1024 && unit < units.lastIndex) {
            value /= 1024
            unit++
        }
        return if (value >= 100) String.format(Locale.US, "%.0f %s", value, units[unit])
        else String.format(Locale.US, "%.1f %s", value, units[unit])
    }
}

private class UnionFind(count: Int) {
    private val parent = IntArray(count) { it }
    fun find(x: Int): Int {
        var root = x
        while (parent[root] != root) root = parent[root]
        var cur = x
        while (parent[cur] != root) {
            val next = parent[cur]
            parent[cur] = root
            cur = next
        }
        return root
    }

    fun union(a: Int, b: Int) {
        val ra = find(a)
        val rb = find(b)
        if (ra != rb) parent[maxOf(ra, rb)] = minOf(ra, rb)
    }
}
