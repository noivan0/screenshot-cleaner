package com.kimdoosi.sievly.data

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * MediaStore 조회. 스크린샷 판정은 버킷명/상대경로에 screenshot 계열 토큰이
 * 있는지로 한다(삼성·픽셀 모두 Pictures/Screenshots 또는 DCIM/Screenshots).
 */
class MediaStoreRepository(private val context: Context) {

    private val collection: Uri =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        }

    suspend fun loadScreenshots(): List<PhotoItem> = withContext(Dispatchers.IO) {
        query(selection = screenshotSelection(), args = screenshotArgs())
    }

    suspend fun loadAllImages(limit: Int = 5_000): List<PhotoItem> = withContext(Dispatchers.IO) {
        query(selection = null, args = null).take(limit)
    }

    private fun screenshotSelection(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            "(${MediaStore.Images.Media.RELATIVE_PATH} LIKE ? OR " +
                "${MediaStore.Images.Media.BUCKET_DISPLAY_NAME} LIKE ?)"
        } else {
            @Suppress("DEPRECATION")
            "(${MediaStore.Images.Media.DATA} LIKE ? OR ${MediaStore.Images.Media.BUCKET_DISPLAY_NAME} LIKE ?)"
        }

    private fun screenshotArgs(): Array<String> = arrayOf("%Screenshot%", "%Screenshot%")

    private fun query(selection: String?, args: Array<String>?): List<PhotoItem> {
        val projection = mutableListOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DISPLAY_NAME,
            MediaStore.Images.Media.DATE_TAKEN,
            MediaStore.Images.Media.DATE_MODIFIED,
            MediaStore.Images.Media.SIZE,
            MediaStore.Images.Media.WIDTH,
            MediaStore.Images.Media.HEIGHT,
            MediaStore.Images.Media.BUCKET_DISPLAY_NAME,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.Images.Media.RELATIVE_PATH)
        }
        val sort = "${MediaStore.Images.Media.DATE_TAKEN} DESC, ${MediaStore.Images.Media.DATE_MODIFIED} DESC"
        val items = mutableListOf<PhotoItem>()
        context.contentResolver.query(collection, projection.toTypedArray(), selection, args, sort)
            ?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
                val takenCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_TAKEN)
                val modifiedCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)
                val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.SIZE)
                val widthCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.WIDTH)
                val heightCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.HEIGHT)
                val bucketCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_DISPLAY_NAME)
                val pathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    cursor.getColumnIndex(MediaStore.Images.Media.RELATIVE_PATH)
                } else -1
                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idCol)
                    items.add(
                        PhotoItem(
                            id = id,
                            uri = ContentUris.withAppendedId(collection, id),
                            displayName = cursor.getString(nameCol) ?: "",
                            dateTakenMs = cursor.getLong(takenCol),
                            dateModifiedSec = cursor.getLong(modifiedCol),
                            sizeBytes = cursor.getLong(sizeCol),
                            width = cursor.getInt(widthCol),
                            height = cursor.getInt(heightCol),
                            bucketName = cursor.getString(bucketCol) ?: "",
                            relativePath = if (pathCol >= 0) cursor.getString(pathCol) ?: "" else "",
                        ),
                    )
                }
            }
        return items
    }

    /** 썸네일. API 29+는 loadThumbnail, 이하에서는 샘플 디코딩. */
    suspend fun loadThumbnail(uri: Uri, widthPx: Int = 360, heightPx: Int = 480): Bitmap? =
        withContext(Dispatchers.IO) {
            runCatching {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    context.contentResolver.loadThumbnail(uri, Size(widthPx, heightPx), null)
                } else {
                    decodeSampled(uri, widthPx, heightPx)
                }
            }.getOrNull()
        }

    suspend fun loadBitmap(uri: Uri, maxDimension: Int = 2048): Bitmap? =
        withContext(Dispatchers.IO) { runCatching { decodeSampled(uri, maxDimension, maxDimension) }.getOrNull() }

    private fun decodeSampled(uri: Uri, reqW: Int, reqH: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, bounds)
        }
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= reqW && bounds.outHeight / (sample * 2) >= reqH) {
            sample *= 2
        }
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        return context.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, opts)
        }
    }

    /**
     * 휴지통 이동 요청 인텐트(API 30+). 시스템 확인 화면을 거치므로
     * 사용자가 취소하면 아무것도 지워지지 않는다. 30일 보관 후 영구 삭제.
     */
    fun createTrashRequest(uris: List<Uri>): android.app.PendingIntent? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            MediaStore.createTrashRequest(context.contentResolver, uris, true)
        } else null

    /** API 26~29 폴백: 직접 삭제 시도. 소유하지 않은 파일은 실패할 수 있다. */
    suspend fun deleteDirectly(uris: List<Uri>): Int = withContext(Dispatchers.IO) {
        uris.count { uri ->
            runCatching { context.contentResolver.delete(uri, null, null) > 0 }.getOrDefault(false)
        }
    }
}
