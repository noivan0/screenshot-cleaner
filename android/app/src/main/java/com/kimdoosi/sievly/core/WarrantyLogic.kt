package com.kimdoosi.sievly.core

import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

/**
 * 영수증·보증 금고 순수 로직.
 * OCR로 읽은 영수증 텍스트에서 구매일·금액·보증기간을 뽑아
 * 만료 카운트다운과 CSV 내보내기를 만든다. 전부 온디바이스, 서버 없음.
 */
data class WarrantyItem(
    val id: String,
    val product: String,
    val store: String,
    val purchaseDay: Long, // epoch day
    val warrantyMonths: Int,
    val priceCents: Long,
    val currency: String,
) {
    val expiryDay: Long
        get() = LocalDate.ofEpochDay(purchaseDay).plusMonths(warrantyMonths.toLong()).toEpochDay()

    fun daysLeft(todayDay: Long): Long = expiryDay - todayDay

    fun status(todayDay: Long): Status = when {
        daysLeft(todayDay) < 0 -> Status.EXPIRED
        daysLeft(todayDay) <= 30 -> Status.EXPIRING_SOON
        else -> Status.ACTIVE
    }

    enum class Status { ACTIVE, EXPIRING_SOON, EXPIRED }
}

object WarrantyLogic {
    const val FREE_LIMIT = 10

    private val isoDate = Regex("""(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})""")
    private val usDate = Regex("""(\d{1,2})/(\d{1,2})/(\d{4})""")
    private val money = Regex("""([$€£¥₩])\s?([\d,]+\.\d{2}|[\d,]+)""")
    private val totalLine = Regex(
        """(?i)(?<![A-Za-z])(total|amount|합계|총액)[^\d$€£¥₩]*([$€£¥₩])?\s?([\d,]+\.\d{2}|[\d,]+)""",
    )
    private val warrantyYears = Regex("""(?i)(\d+)\s*(?:-\s*)?year[s]?\s+(?:limited\s+)?warranty""")
    private val warrantyMonths = Regex("""(?i)(\d+)\s*month[s]?\s+(?:limited\s+)?warranty""")
    private val warrantyKo = Regex("""(?:보증|무상\s?수리)\s*(?:기간)?\s*[:：]?\s*(\d+)\s*(년|개월)""")

    private val symbolToCode = mapOf(
        "$" to "USD", "€" to "EUR", "£" to "GBP", "¥" to "JPY", "₩" to "KRW",
    )

    data class Parsed(
        val store: String,
        val purchaseDay: Long?,
        val priceCents: Long,
        val currency: String,
        val warrantyMonths: Int,
    )

    /** 영수증 OCR 텍스트 파싱. 못 찾은 값은 null/0/기본 12개월로 둔다. */
    fun parseReceipt(text: String): Parsed {
        val lines = text.lines().map { it.trim() }.filter { it.isNotEmpty() }
        val store = lines.firstOrNull { it.any(Char::isLetter) }?.take(40) ?: ""

        val day = isoDate.find(text)?.let { m ->
            runCatching {
                LocalDate.of(
                    m.groupValues[1].toInt(),
                    m.groupValues[2].toInt(),
                    m.groupValues[3].toInt(),
                ).toEpochDay()
            }.getOrNull()
        } ?: usDate.find(text)?.let { m ->
            runCatching {
                LocalDate.of(
                    m.groupValues[3].toInt(),
                    m.groupValues[1].toInt(),
                    m.groupValues[2].toInt(),
                ).toEpochDay()
            }.getOrNull()
        }

        var cents = 0L
        var currency = "USD"
        val total = totalLine.find(text)
        if (total != null) {
            cents = toCents(total.groupValues[3])
            symbolToCode[total.groupValues[2]]?.let { currency = it }
        } else {
            // 합계 줄이 없으면 가장 큰 금액을 총액으로 본다.
            money.findAll(text).forEach { m ->
                val c = toCents(m.groupValues[2])
                if (c > cents) {
                    cents = c
                    symbolToCode[m.groupValues[1]]?.let { currency = it }
                }
            }
        }

        val months = warrantyYears.find(text)?.groupValues?.get(1)?.toIntOrNull()?.times(12)
            ?: warrantyMonths.find(text)?.groupValues?.get(1)?.toIntOrNull()
            ?: warrantyKo.find(text)?.let { m ->
                val n = m.groupValues[1].toIntOrNull() ?: 0
                if (m.groupValues[2] == "년") n * 12 else n
            }
            ?: 12

        return Parsed(store, day, cents, currency, months.coerceIn(1, 240))
    }

    private fun toCents(raw: String): Long {
        val clean = raw.replace(",", "")
        val value = clean.toDoubleOrNull() ?: return 0L
        return Math.round(value * 100)
    }

    fun sortedByExpiry(items: List<WarrantyItem>): List<WarrantyItem> =
        items.sortedBy { it.expiryDay }

    fun expiringSoonCount(items: List<WarrantyItem>, todayDay: Long): Int =
        items.count { it.status(todayDay) == WarrantyItem.Status.EXPIRING_SOON }

    /** 보호 대상 총액(만료 전 항목만, 통화별 합산). */
    fun protectedValueCents(items: List<WarrantyItem>, todayDay: Long): Map<String, Long> =
        items.filter { it.daysLeft(todayDay) >= 0 }
            .groupBy { it.currency }
            .mapValues { (_, v) -> v.sumOf { it.priceCents } }

    fun toCsv(items: List<WarrantyItem>): String {
        val fmt = DateTimeFormatter.ISO_LOCAL_DATE
        val sb = StringBuilder("product,store,purchase_date,warranty_months,expiry_date,price,currency\n")
        sortedByExpiry(items).forEach { item ->
            fun esc(s: String) = "\"" + s.replace("\"", "\"\"") + "\""
            sb.append(esc(item.product)).append(',')
                .append(esc(item.store)).append(',')
                .append(LocalDate.ofEpochDay(item.purchaseDay).format(fmt)).append(',')
                .append(item.warrantyMonths).append(',')
                .append(LocalDate.ofEpochDay(item.expiryDay).format(fmt)).append(',')
                .append(String.format("%.2f", item.priceCents / 100.0)).append(',')
                .append(item.currency).append('\n')
        }
        return sb.toString()
    }

    fun daysBetween(fromDay: Long, toDay: Long): Long =
        ChronoUnit.DAYS.between(LocalDate.ofEpochDay(fromDay), LocalDate.ofEpochDay(toDay))
}
