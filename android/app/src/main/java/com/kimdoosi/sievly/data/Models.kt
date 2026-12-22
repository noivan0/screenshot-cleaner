package com.kimdoosi.sievly.data

import android.net.Uri
import com.kimdoosi.sievly.core.PureLogic

data class PhotoItem(
    val id: Long,
    val uri: Uri,
    val displayName: String,
    val dateTakenMs: Long,
    val dateModifiedSec: Long,
    val sizeBytes: Long,
    val width: Int,
    val height: Int,
    val bucketName: String,
    val relativePath: String,
) {
    fun keeperCandidate() = PureLogic.KeeperCandidate(id, width, height, sizeBytes, dateTakenMs)
}

data class SimilarGroup(
    val items: List<PhotoItem>,
    val keeperId: Long,
    val reclaimableBytes: Long,
    val exact: Boolean,
)

data class VaultEntry(
    val id: String,
    val displayName: String,
    val mimeType: String,
    val sizeBytes: Long,
    val addedAtMs: Long,
)
