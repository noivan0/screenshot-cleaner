package com.kimdoosi.sievly.data

import android.content.Context
import android.graphics.Bitmap
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * ML Kit 온디바이스 OCR. 한국어 인식기가 라틴 문자도 읽으므로 1차로 쓰고,
 * 결과가 비면 라틴 인식기로 한 번 더 시도한다. 모델은 APK에 번들돼
 * 네트워크 없이 동작한다(앱에 INTERNET 권한 자체가 없음).
 */
class OcrService {
    private val koreanRecognizer =
        TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
    private val latinRecognizer =
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)

    suspend fun recognize(bitmap: Bitmap): String {
        val image = InputImage.fromBitmap(bitmap, 0)
        val korean = runCatching { process(koreanRecognizer, image) }.getOrDefault("")
        if (korean.isNotBlank()) return korean
        return runCatching { process(latinRecognizer, image) }.getOrDefault("")
    }

    private suspend fun process(
        recognizer: com.google.mlkit.vision.text.TextRecognizer,
        image: InputImage,
    ): String = suspendCancellableCoroutine { cont ->
        recognizer.process(image)
            .addOnSuccessListener { cont.resume(it.text) }
            .addOnFailureListener { cont.resumeWithException(it) }
    }
}

/**
 * OCR 텍스트 색인. 앱 전용 저장소 JSON 파일 하나.
 * 키 = MediaStore id, 값 = {m: dateModifiedSec, t: text}.
 * 사진이 바뀌면(dateModified 변경) 다시 읽는다. 백업 제외 대상.
 */
class OcrIndex(context: Context) {
    private val file = File(context.filesDir, "ocr_index.json")
    private var entries: MutableMap<Long, Entry> = load()

    data class Entry(val modifiedSec: Long, val text: String)

    fun textFor(item: PhotoItem): String? =
        entries[item.id]?.takeIf { it.modifiedSec == item.dateModifiedSec }?.text

    fun isIndexed(item: PhotoItem): Boolean = textFor(item) != null

    fun put(item: PhotoItem, text: String) {
        entries[item.id] = Entry(item.dateModifiedSec, text)
    }

    fun prune(validIds: Set<Long>) {
        entries.keys.retainAll(validIds)
    }

    fun clear() {
        entries.clear()
        file.delete()
    }

    suspend fun save() = withContext(Dispatchers.IO) {
        val root = JSONObject()
        for ((id, entry) in entries) {
            root.put(id.toString(), JSONObject().put("m", entry.modifiedSec).put("t", entry.text))
        }
        val tmp = File(file.parentFile, "ocr_index.json.tmp")
        tmp.writeText(root.toString())
        tmp.renameTo(file)
    }

    private fun load(): MutableMap<Long, Entry> {
        if (!file.exists()) return mutableMapOf()
        return runCatching {
            val root = JSONObject(file.readText())
            val map = mutableMapOf<Long, Entry>()
            root.keys().forEach { key ->
                val obj = root.getJSONObject(key)
                map[key.toLong()] = Entry(obj.optLong("m"), obj.optString("t"))
            }
            map
        }.getOrDefault(mutableMapOf())
    }
}
