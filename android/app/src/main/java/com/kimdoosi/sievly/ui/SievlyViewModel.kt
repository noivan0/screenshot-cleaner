package com.kimdoosi.sievly.ui

import android.app.Application
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.kimdoosi.sievly.core.PureLogic
import com.kimdoosi.sievly.data.BillingRepository
import com.kimdoosi.sievly.data.DuplicateEngine
import com.kimdoosi.sievly.data.createBillingRepository
import com.kimdoosi.sievly.data.MediaStoreRepository
import com.kimdoosi.sievly.data.OcrIndex
import com.kimdoosi.sievly.data.OcrService
import com.kimdoosi.sievly.data.PhotoItem
import com.kimdoosi.sievly.data.PurchaseResult
import com.kimdoosi.sievly.data.SimilarGroup
import com.kimdoosi.sievly.data.UsageLimits
import com.kimdoosi.sievly.data.VaultEntry
import com.kimdoosi.sievly.data.VaultService
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

class SievlyViewModel(app: Application) : AndroidViewModel(app) {

    val media = MediaStoreRepository(app)
    private val ocr = OcrService()
    private val index = OcrIndex(app)
    private val duplicates = DuplicateEngine(media)
    private val usage = UsageLimits(app)
    val vault = VaultService(app)
    private val billing: BillingRepository = createBillingRepository(app)

    var isPro by mutableStateOf(billing.isPro); private set

    var screenshots by mutableStateOf<List<PhotoItem>>(emptyList()); private set
    var loadingLibrary by mutableStateOf(false); private set
    var categoryFilter by mutableStateOf<PureLogic.ContentCategory?>(null)
    var selection by mutableStateOf<Set<Long>>(emptySet()); private set

    var indexing by mutableStateOf(false); private set
    var indexProgress by mutableStateOf(0 to 0); private set
    var indexedCount by mutableStateOf(0); private set
    private var indexJob: Job? = null

    var scanning by mutableStateOf(false); private set
    var scanProgress by mutableStateOf(0 to 0); private set
    var similarGroups by mutableStateOf<List<SimilarGroup>>(emptyList()); private set
    var largeFiles by mutableStateOf<List<PhotoItem>>(emptyList()); private set
    var hasScanned by mutableStateOf(false); private set
    private var scanJob: Job? = null

    var vaultEntries by mutableStateOf<List<VaultEntry>>(emptyList()); private set
    var vaultUnlocked by mutableStateOf(false)
    var message by mutableStateOf<String?>(null)

    val deletionsRemaining: Int? get() = usage.deletionsRemaining(isPro)
    val vaultRemaining: Int? get() = PureLogic.vaultRemaining(vaultEntries.size, isPro)

    init {
        vaultEntries = vault.entries()
        viewModelScope.launch { isPro = billing.refreshEntitlement() }
    }

    fun refreshLibrary() {
        if (loadingLibrary) return
        loadingLibrary = true
        viewModelScope.launch {
            screenshots = media.loadScreenshots()
            index.prune(screenshots.map { it.id }.toSet())
            indexedCount = screenshots.count { index.isIndexed(it) }
            selection = selection.intersect(screenshots.map { it.id }.toSet())
            loadingLibrary = false
        }
    }

    fun categoryOf(item: PhotoItem): PureLogic.ContentCategory =
        index.textFor(item)?.let { PureLogic.classify(it) } ?: PureLogic.ContentCategory.OTHER

    fun filteredScreenshots(): List<PhotoItem> {
        val filter = categoryFilter ?: return screenshots
        return screenshots.filter { categoryOf(it) == filter }
    }

    fun toggleSelection(id: Long) {
        selection = if (id in selection) selection - id else selection + id
    }

    fun clearSelection() {
        selection = emptySet()
    }

    fun selectSuggested() {
        val suggested = similarGroups.flatMap { group ->
            group.items.filter { it.id != group.keeperId }.map { it.id }
        }
        selection = suggested.toSet()
    }

    fun selectedItems(pool: List<PhotoItem>): List<PhotoItem> =
        pool.filter { it.id in selection }

    fun canDelete(count: Int): Boolean = usage.canDelete(count, isPro)

    /** 삭제가 실제로 성공한 뒤에만 한도를 소비하고 목록을 갱신한다. */
    fun onDeleteSucceeded(count: Int) {
        usage.consumeDeletions(count, isPro)
        clearSelection()
        refreshLibrary()
        if (hasScanned) scan()
    }

    suspend fun deleteDirectly(items: List<PhotoItem>): Int =
        media.deleteDirectly(items.map { it.uri })

    // OCR 색인 — 무료 무제한. 백그라운드에서 한 장씩 읽는다.
    fun startIndexing() {
        if (indexing) return
        val pending = screenshots.filter { !index.isIndexed(it) }
        if (pending.isEmpty()) return
        indexing = true
        indexProgress = 0 to pending.size
        indexJob = viewModelScope.launch {
            pending.forEachIndexed { i, item ->
                val bitmap = media.loadBitmap(item.uri, maxDimension = 1600)
                val text = bitmap?.let { runCatching { ocr.recognize(it) }.getOrDefault("") } ?: ""
                index.put(item, text)
                indexProgress = (i + 1) to pending.size
                if (i % 10 == 9) index.save()
            }
            index.save()
            indexedCount = screenshots.count { index.isIndexed(it) }
            indexing = false
        }
    }

    fun reindexAll() {
        indexJob?.cancel()
        indexing = false
        index.clear()
        indexedCount = 0
        startIndexing()
    }

    fun search(query: String): List<Pair<PhotoItem, String>> {
        if (query.isBlank()) return emptyList()
        return screenshots.mapNotNull { item ->
            val text = index.textFor(item) ?: return@mapNotNull null
            if (PureLogic.matches(text, query)) item to PureLogic.snippet(text, query) else null
        }
    }

    suspend fun recognizeOne(item: PhotoItem): String {
        index.textFor(item)?.let { if (it.isNotBlank()) return it }
        val bitmap = media.loadBitmap(item.uri, maxDimension = 1600) ?: return ""
        val text = runCatching { ocr.recognize(bitmap) }.getOrDefault("")
        index.put(item, text)
        index.save()
        indexedCount = screenshots.count { index.isIndexed(it) }
        return text
    }

    fun scan() {
        if (scanning) return
        scanning = true
        scanJob = viewModelScope.launch {
            val all = media.loadAllImages()
            scanProgress = 0 to all.size
            val result = duplicates.scan(all) { done, total -> scanProgress = done to total }
            similarGroups = result.groups
            largeFiles = result.largeFiles
            hasScanned = true
            scanning = false
        }
    }

    // 보관함
    fun refreshVault() {
        vaultEntries = vault.entries()
    }

    fun canAddToVault(count: Int): Boolean =
        PureLogic.canAddToVault(vaultEntries.size, count, isPro)

    suspend fun addToVault(uris: List<Uri>): Int {
        var added = 0
        for (uri in uris) {
            if (!canAddToVault(1)) break
            runCatching { vault.add(uri) }.onSuccess { added++ }
        }
        refreshVault()
        return added
    }

    suspend fun vaultBitmap(entry: VaultEntry) =
        runCatching {
            val bytes = vault.decrypt(entry)
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        }.getOrNull()

    suspend fun exportVault(entry: VaultEntry): Boolean = vault.exportToGallery(entry)

    suspend fun removeVault(entry: VaultEntry) {
        vault.remove(entry)
        refreshVault()
    }

    suspend fun purchase(productId: String, activity: android.app.Activity?): PurchaseResult =
        billing.purchase(productId, activity).also { isPro = billing.isPro }
    suspend fun restore(activity: android.app.Activity?): PurchaseResult =
        billing.restore(activity).also { isPro = billing.isPro }
}
