package com.kimdoosi.sievly.data

import android.content.Context
import com.kimdoosi.sievly.core.WarrantyItem
import org.json.JSONArray
import org.json.JSONObject

/** 보증 항목 로컬 저장 (SharedPreferences + JSON). 서버 없음. */
class WarrantyStore(context: Context) {
    private val prefs = context.getSharedPreferences("warranty", Context.MODE_PRIVATE)

    fun load(): List<WarrantyItem> {
        val raw = prefs.getString(KEY, null) ?: return emptyList()
        return runCatching {
            val arr = JSONArray(raw)
            List(arr.length()) { i ->
                val o = arr.getJSONObject(i)
                WarrantyItem(
                    id = o.getString("id"),
                    product = o.getString("product"),
                    store = o.optString("store"),
                    purchaseDay = o.getLong("purchaseDay"),
                    warrantyMonths = o.getInt("warrantyMonths"),
                    priceCents = o.optLong("priceCents"),
                    currency = o.optString("currency", "USD"),
                )
            }
        }.getOrDefault(emptyList())
    }

    fun save(items: List<WarrantyItem>) {
        val arr = JSONArray()
        items.forEach { item ->
            arr.put(
                JSONObject()
                    .put("id", item.id)
                    .put("product", item.product)
                    .put("store", item.store)
                    .put("purchaseDay", item.purchaseDay)
                    .put("warrantyMonths", item.warrantyMonths)
                    .put("priceCents", item.priceCents)
                    .put("currency", item.currency),
            )
        }
        prefs.edit().putString(KEY, arr.toString()).apply()
    }

    private companion object {
        const val KEY = "items_json"
    }
}
