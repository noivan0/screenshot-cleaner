package com.kimdoosi.sievly.data

import android.content.Context
import com.kimdoosi.sievly.core.PureLogic

/**
 * 무료 범위 사용량. 서버 없이 SharedPreferences만 쓴다.
 * 찾기(OCR 색인·검색)는 무료 무제한 — 쿼터 없음.
 * 비우기(삭제)는 무료 월 50장. 카운터는 삭제가 실제로 성공한 뒤에만 소비한다.
 * 재설치하면 초기화된다(온디바이스 전용 설계의 수용 범위, iOS와 동일).
 */
class UsageLimits(context: Context) {
    private val prefs = context.getSharedPreferences("usage", Context.MODE_PRIVATE)

    private val deletionKey: String get() = "deletions_free_used_${PureLogic.monthKey()}"

    val deletionsUsedThisMonth: Int get() = prefs.getInt(deletionKey, 0)

    fun deletionsRemaining(isPro: Boolean): Int? =
        PureLogic.deleteRemaining(deletionsUsedThisMonth, isPro)

    fun canDelete(count: Int, isPro: Boolean): Boolean =
        PureLogic.canDelete(count, deletionsUsedThisMonth, isPro)

    fun consumeDeletions(count: Int, isPro: Boolean) {
        if (isPro || count <= 0) return
        prefs.edit().putInt(deletionKey, deletionsUsedThisMonth + count).apply()
    }
}
