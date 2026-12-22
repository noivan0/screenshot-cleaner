package com.kimdoosi.sievly

import com.kimdoosi.sievly.core.PureLogic
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class PureLogicTest {

    @Test fun freeDeleteLimit() {
        assertEquals(50, PureLogic.deleteRemaining(0, isPro = false))
        assertEquals(0, PureLogic.deleteRemaining(50, isPro = false))
        assertEquals(0, PureLogic.deleteRemaining(80, isPro = false))
        assertNull(PureLogic.deleteRemaining(80, isPro = true))
        assertTrue(PureLogic.canDelete(50, 0, isPro = false))
        assertFalse(PureLogic.canDelete(51, 0, isPro = false))
        assertTrue(PureLogic.canDelete(10_000, 0, isPro = true))
    }

    @Test fun freeVaultLimit() {
        assertTrue(PureLogic.canAddToVault(9, 1, isPro = false))
        assertFalse(PureLogic.canAddToVault(10, 1, isPro = false))
        assertFalse(PureLogic.canAddToVault(9, 2, isPro = false))
        assertTrue(PureLogic.canAddToVault(10, 5, isPro = true))
        assertEquals(0, PureLogic.vaultRemaining(10, isPro = false))
        assertNull(PureLogic.vaultRemaining(10, isPro = true))
    }

    @Test fun monthKeyFormat() {
        val cal = Calendar.getInstance().apply {
            set(Calendar.YEAR, 2026); set(Calendar.MONTH, Calendar.DECEMBER)
        }
        assertEquals("2026-12", PureLogic.monthKey(cal))
    }

    @Test fun dHashBasics() {
        val descending = IntArray(72) { 255 - (it % 9) * 20 }
        val ascending = IntArray(72) { (it % 9) * 20 }
        val flat = IntArray(72) { 128 }
        assertEquals(ULong.MAX_VALUE, PureLogic.dHash(descending))
        assertEquals(0uL, PureLogic.dHash(ascending))
        assertEquals(0uL, PureLogic.dHash(flat))
        assertNull(PureLogic.dHash(IntArray(10)))
        assertEquals(64, PureLogic.hammingDistance(0uL, ULong.MAX_VALUE))
    }

    @Test fun clusteringGroupsNearHashes() {
        val hashes = listOf(0uL, 0b1uL, 0b11uL, ULong.MAX_VALUE, ULong.MAX_VALUE, 0x5555_5555_5555_5555uL)
        val groups = PureLogic.clusterIndices(hashes, maxDistance = 2)
        assertEquals(listOf(listOf(0, 1, 2), listOf(3, 4)), groups)
    }

    @Test fun clusteringTransitiveAndDeterministic() {
        // 0-1 거리 2, 1-2 거리 2, 0-2 거리 4 → 전이적으로 한 그룹
        val hashes = listOf(0uL, 0b11uL, 0b1111uL)
        assertEquals(listOf(listOf(0, 1, 2)), PureLogic.clusterIndices(hashes, 2))
        assertEquals(emptyList<List<Int>>(), PureLogic.clusterIndices(listOf(1uL), 5))
        assertEquals(emptyList<List<Int>>(), PureLogic.clusterIndices(listOf(0uL, ULong.MAX_VALUE), 5))
    }

    @Test fun keeperPicksHigherResolution() {
        val small = PureLogic.KeeperCandidate(1, 1080, 2400, 500_000, 100)
        val big = PureLogic.KeeperCandidate(2, 1440, 3200, 900_000, 200)
        assertEquals(2L, PureLogic.pickKeeper(listOf(small, big))?.id)
        assertEquals(500_000L, PureLogic.reclaimableBytes(listOf(small, big), keeperId = 2))
    }

    @Test fun searchMatchingKoreanAndCase() {
        assertTrue(PureLogic.matches("스타벅스 영수증 합계 6,100원", "영수증"))
        assertTrue(PureLogic.matches("Boarding Pass KE123", "boarding"))
        assertTrue(PureLogic.matches("인증번호는 123456 입니다", "인증번호 123456"))
        assertFalse(PureLogic.matches("영수증", "티켓"))
        assertFalse(PureLogic.matches("anything", "  "))
    }

    @Test fun snippetCentersOnMatch() {
        val text = "앞부분 ".repeat(10) + "영수증 합계" + " 뒷부분".repeat(10)
        val s = PureLogic.snippet(text, "영수증")
        assertTrue(s.contains("영수증"))
        assertTrue(s.startsWith("…"))
    }

    @Test fun classifyCategories() {
        assertEquals(PureLogic.ContentCategory.RECEIPT, PureLogic.classify("영수증 합계 금액"))
        assertEquals(PureLogic.ContentCategory.TICKET, PureLogic.classify("Boarding pass seat 12A gate 5"))
        assertEquals(PureLogic.ContentCategory.CODE, PureLogic.classify("인증번호 123456"))
        assertEquals(PureLogic.ContentCategory.CHAT, PureLogic.classify("카톡 대화 메시지"))
        assertEquals(PureLogic.ContentCategory.OTHER, PureLogic.classify("풍경 사진"))
        assertEquals(PureLogic.ContentCategory.OTHER, PureLogic.classify(""))
    }

    @Test fun formatBytes() {
        assertEquals("512 B", PureLogic.formatBytes(512))
        assertEquals("1.0 KB", PureLogic.formatBytes(1024))
        assertEquals("1.5 MB", PureLogic.formatBytes(1_572_864))
        assertEquals("2.0 GB", PureLogic.formatBytes(2_147_483_648))
    }
}
