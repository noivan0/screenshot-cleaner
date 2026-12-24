package com.kimdoosi.sievly

import com.kimdoosi.sievly.core.WarrantyItem
import com.kimdoosi.sievly.core.WarrantyLogic
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class WarrantyLogicTest {
    private val receipt = """
        Best Buy
        Samsung 55" Crystal UHD TV
        Date: 2025-01-15
        Subtotal $649.99
        Tax $52.00
        Total $701.99
        Includes 2 year warranty
    """.trimIndent()

    @Test
    fun parseReceipt_extractsStoreDateTotalWarranty() {
        val p = WarrantyLogic.parseReceipt(receipt)
        assertEquals("Best Buy", p.store)
        assertEquals(LocalDate.of(2025, 1, 15).toEpochDay(), p.purchaseDay)
        assertEquals(70199L, p.priceCents)
        assertEquals("USD", p.currency)
        assertEquals(24, p.warrantyMonths)
    }

    @Test
    fun parseReceipt_koreanWarrantyAndWon() {
        val p = WarrantyLogic.parseReceipt("삼성전자서비스\n구매일 2025.03.02\n합계 ₩1,290,000\n보증기간 2년")
        assertEquals(LocalDate.of(2025, 3, 2).toEpochDay(), p.purchaseDay)
        assertEquals(129000000L, p.priceCents)
        assertEquals(24, p.warrantyMonths)
    }

    @Test
    fun parseReceipt_defaultsTo12MonthsAndLargestAmount() {
        val p = WarrantyLogic.parseReceipt("Corner Shop\nCoffee $4.50\nMug $18.00")
        assertEquals(12, p.warrantyMonths)
        assertEquals(1800L, p.priceCents)
        assertEquals(null, p.purchaseDay)
    }

    @Test
    fun expiryAndStatus() {
        val item = WarrantyItem(
            "1", "TV", "Best Buy",
            LocalDate.of(2025, 1, 15).toEpochDay(), 24, 70199, "USD",
        )
        assertEquals(LocalDate.of(2027, 1, 15).toEpochDay(), item.expiryDay)
        val soon = LocalDate.of(2026, 12, 20).toEpochDay()
        assertEquals(WarrantyItem.Status.EXPIRING_SOON, item.status(soon))
        assertEquals(26L, item.daysLeft(soon))
        val after = LocalDate.of(2027, 2, 1).toEpochDay()
        assertEquals(WarrantyItem.Status.EXPIRED, item.status(after))
    }

    @Test
    fun csvExport_escapesAndSorts() {
        val a = WarrantyItem("1", "TV \"55\"", "Best Buy", LocalDate.of(2025, 1, 15).toEpochDay(), 24, 70199, "USD")
        val b = WarrantyItem("2", "Washer", "LG", LocalDate.of(2024, 6, 1).toEpochDay(), 12, 89900, "USD")
        val csv = WarrantyLogic.toCsv(listOf(a, b))
        val lines = csv.trim().lines()
        assertEquals(3, lines.size)
        assertTrue(lines[1].startsWith("\"Washer\"")) // 만료 빠른 순
        assertTrue(csv.contains("\"TV \"\"55\"\"\""))
        assertTrue(csv.contains("701.99"))
    }

    @Test
    fun protectedValue_excludesExpired() {
        val today = LocalDate.of(2026, 12, 24).toEpochDay()
        val alive = WarrantyItem("1", "TV", "S", LocalDate.of(2025, 1, 15).toEpochDay(), 24, 70199, "USD")
        val dead = WarrantyItem("2", "Old", "S", LocalDate.of(2020, 1, 1).toEpochDay(), 12, 10000, "USD")
        assertEquals(mapOf("USD" to 70199L), WarrantyLogic.protectedValueCents(listOf(alive, dead), today))
        assertEquals(1, WarrantyLogic.expiringSoonCount(listOf(alive, dead), today))
    }
}
