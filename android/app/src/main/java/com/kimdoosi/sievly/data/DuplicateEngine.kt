package com.kimdoosi.sievly.data

import android.graphics.Bitmap
import com.kimdoosi.sievly.core.PureLogic
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import kotlin.coroutines.coroutineContext

/**
 * 유사·중복 탐지. 썸네일을 9×8 그레이스케일로 줄여 dHash를 만들고
 * 해밍거리 6 이하를 같은 묶음으로 본다(iOS와 동일 임계값).
 * 큰 파일은 5MB 이상을 크기순으로 따로 보여준다.
 */
class DuplicateEngine(private val media: MediaStoreRepository) {

    data class Result(
        val groups: List<SimilarGroup>,
        val largeFiles: List<PhotoItem>,
        val scannedCount: Int,
    )

    suspend fun scan(
        items: List<PhotoItem>,
        onProgress: (done: Int, total: Int) -> Unit,
    ): Result = withContext(Dispatchers.Default) {
        val hashes = ArrayList<ULong>(items.size)
        val hashedItems = ArrayList<PhotoItem>(items.size)
        items.forEachIndexed { index, item ->
            coroutineContext.ensureActive()
            val thumb = media.loadThumbnail(item.uri, 90, 80)
            if (thumb != null) {
                grayPixels(thumb)?.let { gray ->
                    PureLogic.dHash(gray)?.let { hash ->
                        hashes.add(hash)
                        hashedItems.add(item)
                    }
                }
            }
            if (index % 20 == 0 || index == items.lastIndex) onProgress(index + 1, items.size)
        }

        val groups = PureLogic.clusterIndices(hashes, MAX_DISTANCE).map { indices ->
            val groupItems = indices.map { hashedItems[it] }
            val keeper = PureLogic.pickKeeper(groupItems.map { it.keeperCandidate() })
            SimilarGroup(
                items = groupItems.sortedByDescending { it.sizeBytes },
                keeperId = keeper?.id ?: groupItems.first().id,
                reclaimableBytes = PureLogic.reclaimableBytes(
                    groupItems.map { it.keeperCandidate() },
                    keeper?.id ?: groupItems.first().id,
                ),
                exact = indices.map { hashes[it] }.distinct().size == 1 &&
                    groupItems.map { it.sizeBytes }.distinct().size == 1,
            )
        }.sortedByDescending { it.reclaimableBytes }

        val large = items
            .filter { it.sizeBytes >= LARGE_FILE_BYTES }
            .sortedByDescending { it.sizeBytes }
            .take(100)

        Result(groups = groups, largeFiles = large, scannedCount = items.size)
    }

    /** 비트맵을 9×8로 축소해 휘도(0~255) 배열로. */
    private fun grayPixels(bitmap: Bitmap): IntArray? {
        val scaled = Bitmap.createScaledBitmap(
            bitmap, PureLogic.DHASH_WIDTH, PureLogic.DHASH_HEIGHT, true,
        )
        val pixels = IntArray(PureLogic.DHASH_WIDTH * PureLogic.DHASH_HEIGHT)
        scaled.getPixels(pixels, 0, PureLogic.DHASH_WIDTH, 0, 0, PureLogic.DHASH_WIDTH, PureLogic.DHASH_HEIGHT)
        if (scaled !== bitmap) scaled.recycle()
        return IntArray(pixels.size) { i ->
            val p = pixels[i]
            val r = (p shr 16) and 0xFF
            val g = (p shr 8) and 0xFF
            val b = p and 0xFF
            (r * 299 + g * 587 + b * 114) / 1000
        }
    }

    companion object {
        const val MAX_DISTANCE = 6
        const val LARGE_FILE_BYTES = 5L * 1024 * 1024
    }
}
