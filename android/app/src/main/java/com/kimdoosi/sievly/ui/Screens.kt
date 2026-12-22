package com.kimdoosi.sievly.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.LockOpen
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.foundation.Image
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.kimdoosi.sievly.R
import com.kimdoosi.sievly.core.PureLogic
import com.kimdoosi.sievly.data.PhotoItem
import com.kimdoosi.sievly.data.VaultEntry
import kotlinx.coroutines.launch

@Composable
fun ScreenTitle(title: String, subtitle: String? = null) {
    Column(modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 8.dp)) {
        Text(title, style = MaterialTheme.typography.displaySmall)
        if (subtitle != null) {
            Spacer(Modifier.height(4.dp))
            Text(
                subtitle,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
fun LibraryScreen(
    vm: SievlyViewModel,
    hasPermission: Boolean,
    onRequestPermission: () -> Unit,
    onOpenDetail: (PhotoItem) -> Unit,
    onRequestDelete: (List<PhotoItem>) -> Unit,
    onMoveToVault: (List<PhotoItem>) -> Unit,
) {
    Column(Modifier.fillMaxSize()) {
        ScreenTitle(
            title = stringResource(R.string.library_title),
            subtitle = if (hasPermission) {
                stringResource(R.string.library_count, vm.screenshots.size)
            } else null,
        )
        if (!hasPermission) {
            EmptyState(
                icon = Icons.Filled.PhotoLibrary,
                title = stringResource(R.string.library_no_permission_title),
                body = stringResource(R.string.library_no_permission_body),
                actionLabel = stringResource(R.string.action_grant),
                onAction = onRequestPermission,
            )
            return@Column
        }
        // 분류 칩 (색인된 OCR 텍스트 기준)
        Row(
            modifier = Modifier
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            FilterChip(stringResource(R.string.filter_all), vm.categoryFilter == null) {
                vm.categoryFilter = null
            }
            val labels = mapOf(
                PureLogic.ContentCategory.RECEIPT to R.string.category_receipt,
                PureLogic.ContentCategory.TICKET to R.string.category_ticket,
                PureLogic.ContentCategory.CODE to R.string.category_code,
                PureLogic.ContentCategory.CHAT to R.string.category_chat,
                PureLogic.ContentCategory.OTHER to R.string.category_other,
            )
            labels.forEach { (category, labelRes) ->
                FilterChip(stringResource(labelRes), vm.categoryFilter == category) {
                    vm.categoryFilter = category
                }
            }
        }
        val items = vm.filteredScreenshots()
        if (items.isEmpty() && !vm.loadingLibrary) {
            EmptyState(
                icon = Icons.Filled.Image,
                title = stringResource(R.string.library_empty_title),
                body = stringResource(R.string.library_empty_body),
            )
        } else {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 104.dp),
                contentPadding = PaddingValues(16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
                modifier = Modifier.weight(1f),
            ) {
                items(items, key = { it.id }) { item ->
                    PhotoCell(
                        item = item,
                        media = vm.media,
                        selected = item.id in vm.selection,
                        selectionMode = vm.selection.isNotEmpty(),
                        caption = formatDate(item.dateTakenMs),
                        onClick = {
                            if (vm.selection.isNotEmpty()) vm.toggleSelection(item.id)
                            else onOpenDetail(item)
                        },
                        onLongClick = { vm.toggleSelection(item.id) },
                    )
                }
            }
        }
        if (vm.selection.isNotEmpty()) {
            SelectionBar(
                count = vm.selection.size,
                onClear = { vm.clearSelection() },
                onDelete = { onRequestDelete(vm.selectedItems(vm.screenshots)) },
                onMoveToVault = { onMoveToVault(vm.selectedItems(vm.screenshots)) },
            )
        }
    }
}

@Composable
fun SelectionBar(
    count: Int,
    onClear: () -> Unit,
    onDelete: () -> Unit,
    onMoveToVault: (() -> Unit)? = null,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(MaterialTheme.colorScheme.surface)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            stringResource(R.string.library_selected, count),
            style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.weight(1f),
        )
        TextButton(onClick = onClear) { Text(stringResource(R.string.action_clear_selection)) }
        if (onMoveToVault != null) {
            IconButton(onClick = onMoveToVault) {
                Icon(Icons.Filled.Lock, contentDescription = stringResource(R.string.library_move_to_vault))
            }
        }
        PrimaryButton(
            text = stringResource(R.string.library_delete_selected, count),
            onClick = onDelete,
        )
    }
}

@Composable
fun SearchScreen(
    vm: SievlyViewModel,
    hasPermission: Boolean,
    onRequestPermission: () -> Unit,
    onOpenDetail: (PhotoItem) -> Unit,
) {
    var query by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        ScreenTitle(title = stringResource(R.string.search_title))
        if (!hasPermission) {
            EmptyState(
                icon = Icons.Filled.PhotoLibrary,
                title = stringResource(R.string.library_no_permission_title),
                body = stringResource(R.string.library_no_permission_body),
                actionLabel = stringResource(R.string.action_grant),
                onAction = onRequestPermission,
            )
            return@Column
        }
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            placeholder = { Text(stringResource(R.string.search_placeholder)) },
            leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
            singleLine = true,
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp),
        )
        // 색인 상태 — 찾기(OCR)는 무료 무제한
        Row(
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val unindexed = vm.screenshots.size - vm.indexedCount
            Text(
                when {
                    vm.indexing -> stringResource(
                        R.string.search_indexing,
                        vm.indexProgress.first,
                        vm.indexProgress.second,
                    )
                    unindexed > 0 -> stringResource(R.string.search_unindexed, unindexed)
                    else -> stringResource(R.string.search_indexed_all)
                },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f),
            )
            if (!vm.indexing && unindexed > 0) {
                TextButton(onClick = { vm.startIndexing() }) {
                    Text(stringResource(R.string.search_index_now))
                }
            }
        }
        if (vm.indexing && vm.indexProgress.second > 0) {
            LinearProgressIndicator(
                progress = { vm.indexProgress.first.toFloat() / vm.indexProgress.second },
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp),
            )
        }

        if (query.isBlank()) {
            EmptyState(
                icon = Icons.Filled.Search,
                title = stringResource(R.string.search_hint_title),
                body = stringResource(R.string.search_hint_body),
            )
            Text(
                stringResource(R.string.search_try),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
            Row(
                modifier = Modifier.padding(16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                listOf(
                    R.string.search_example_receipt,
                    R.string.search_example_ticket,
                    R.string.search_example_code,
                ).forEach { labelRes ->
                    val label = stringResource(labelRes)
                    FilterChip(label, selected = false) { query = label }
                }
            }
            Text(
                stringResource(R.string.search_recent),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
            LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 104.dp),
                contentPadding = PaddingValues(16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
                modifier = Modifier.weight(1f),
            ) {
                items(vm.screenshots.take(24), key = { it.id }) { item ->
                    PhotoCell(
                        item = item,
                        media = vm.media,
                        selected = false,
                        selectionMode = false,
                        caption = formatDate(item.dateTakenMs),
                        onClick = { onOpenDetail(item) },
                        onLongClick = {},
                    )
                }
            }
        } else {
            val results = remember(query, vm.indexedCount, vm.screenshots) { vm.search(query) }
            Text(
                stringResource(R.string.search_results, results.size),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            if (results.isEmpty()) {
                EmptyState(
                    icon = Icons.Filled.Search,
                    title = stringResource(R.string.search_no_results),
                    body = stringResource(R.string.search_hint_body),
                )
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                    modifier = Modifier.weight(1f),
                ) {
                    items(results, key = { it.first.id }) { (item, snippet) ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(MaterialTheme.colorScheme.surface)
                                .clickable { onOpenDetail(item) }
                                .padding(12.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Box(
                                Modifier
                                    .size(width = 54.dp, height = 72.dp)
                                    .clip(RoundedCornerShape(10.dp)),
                            ) {
                                ThumbnailImage(item.uri, vm.media, Modifier.fillMaxSize())
                            }
                            Column(Modifier.weight(1f)) {
                                Text(
                                    formatDate(item.dateTakenMs),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    snippet,
                                    style = MaterialTheme.typography.bodyMedium,
                                    maxLines = 3,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun CleanScreen(
    vm: SievlyViewModel,
    hasPermission: Boolean,
    onRequestPermission: () -> Unit,
    onOpenDetail: (PhotoItem) -> Unit,
    onRequestDelete: (List<PhotoItem>) -> Unit,
) {
    Column(Modifier.fillMaxSize()) {
        ScreenTitle(
            title = stringResource(R.string.clean_title),
            subtitle = stringResource(R.string.clean_subtitle),
        )
        if (!hasPermission) {
            EmptyState(
                icon = Icons.Filled.PhotoLibrary,
                title = stringResource(R.string.library_no_permission_title),
                body = stringResource(R.string.library_no_permission_body),
                actionLabel = stringResource(R.string.action_grant),
                onAction = onRequestPermission,
            )
            return@Column
        }
        if (vm.scanning) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(32.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                CircularProgressIndicator(color = MaterialTheme.colorScheme.primary)
                Text(
                    stringResource(R.string.clean_scanning, vm.scanProgress.first, vm.scanProgress.second),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                if (vm.scanProgress.second > 0) {
                    LinearProgressIndicator(
                        progress = { vm.scanProgress.first.toFloat() / vm.scanProgress.second },
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
            return@Column
        }
        if (!vm.hasScanned) {
            EmptyState(
                icon = Icons.Filled.Shield,
                title = stringResource(R.string.clean_scan),
                body = stringResource(R.string.clean_subtitle),
                actionLabel = stringResource(R.string.clean_scan),
                onAction = { vm.scan() },
            )
            return@Column
        }

        val totalReclaimable = vm.similarGroups.sumOf { it.reclaimableBytes }
        LazyColumn(
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(24.dp),
            modifier = Modifier.weight(1f),
        ) {
            item {
                SievlyCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            stringResource(R.string.clean_free_up_to),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Text(
                            PureLogic.formatBytes(totalReclaimable),
                            style = MaterialTheme.typography.headlineMedium,
                        )
                        Text(
                            stringResource(R.string.clean_groups, vm.similarGroups.size) +
                                if (vm.deletionsRemaining != null) {
                                    " · " + stringResource(
                                        R.string.clean_quota_remaining,
                                        vm.deletionsRemaining ?: 0,
                                    )
                                } else "",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            PrimaryButton(
                                text = stringResource(R.string.action_select_suggested),
                                onClick = { vm.selectSuggested() },
                            )
                            SecondaryButton(
                                text = stringResource(R.string.clean_rescan),
                                onClick = { vm.scan() },
                            )
                        }
                    }
                }
            }
            if (vm.similarGroups.isEmpty() && vm.largeFiles.isEmpty()) {
                item {
                    EmptyState(
                        icon = Icons.Filled.CheckCircle,
                        title = stringResource(R.string.clean_empty_title),
                        body = stringResource(R.string.clean_empty_body),
                    )
                }
            }
            if (vm.similarGroups.isNotEmpty()) {
                item {
                    Text(
                        stringResource(R.string.clean_similar_section),
                        style = MaterialTheme.typography.titleLarge,
                    )
                }
                items(vm.similarGroups, key = { it.items.first().id }) { group ->
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Text(
                                stringResource(R.string.clean_group_count, group.items.size),
                                style = MaterialTheme.typography.titleMedium,
                            )
                            if (group.exact) KeeperBadge(stringResource(R.string.clean_exact))
                            Text(
                                stringResource(
                                    R.string.clean_reclaimable,
                                    PureLogic.formatBytes(group.reclaimableBytes),
                                ),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Row(
                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            group.items.forEach { item ->
                                Column(Modifier.size(width = 96.dp, height = 168.dp)) {
                                    PhotoCell(
                                        item = item,
                                        media = vm.media,
                                        selected = item.id in vm.selection,
                                        selectionMode = true,
                                        caption = PureLogic.formatBytes(item.sizeBytes),
                                        onClick = {
                                            if (item.id == group.keeperId) onOpenDetail(item)
                                            else vm.toggleSelection(item.id)
                                        },
                                        onLongClick = { onOpenDetail(item) },
                                    )
                                    if (item.id == group.keeperId) {
                                        Spacer(Modifier.height(4.dp))
                                        KeeperBadge(stringResource(R.string.clean_keeper))
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if (vm.largeFiles.isNotEmpty()) {
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            stringResource(R.string.clean_large_section),
                            style = MaterialTheme.typography.titleLarge,
                        )
                        Text(
                            stringResource(R.string.clean_large_hint),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                items(vm.largeFiles, key = { "large-${it.id}" }) { item ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(MaterialTheme.colorScheme.surface)
                            .clickable { vm.toggleSelection(item.id) }
                            .padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Box(
                            Modifier
                                .size(width = 48.dp, height = 64.dp)
                                .clip(RoundedCornerShape(10.dp)),
                        ) {
                            ThumbnailImage(item.uri, vm.media, Modifier.fillMaxSize())
                        }
                        Column(Modifier.weight(1f)) {
                            Text(
                                item.displayName,
                                style = MaterialTheme.typography.bodyMedium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                formatDate(item.dateTakenMs),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Text(
                            PureLogic.formatBytes(item.sizeBytes),
                            style = MaterialTheme.typography.titleMedium,
                        )
                        if (item.id in vm.selection) {
                            Icon(
                                Icons.Filled.CheckCircle,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        }
                    }
                }
            }
        }
        if (vm.selection.isNotEmpty()) {
            val pool = (vm.similarGroups.flatMap { it.items } + vm.largeFiles)
                .distinctBy { it.id }
            val selected = vm.selectedItems(pool)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(MaterialTheme.colorScheme.surface)
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    stringResource(
                        R.string.clean_selected,
                        selected.size,
                        PureLogic.formatBytes(selected.sumOf { it.sizeBytes }),
                    ),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f),
                )
                TextButton(onClick = { vm.clearSelection() }) {
                    Text(stringResource(R.string.action_clear_selection))
                }
                PrimaryButton(
                    text = stringResource(R.string.clean_review_delete),
                    onClick = { onRequestDelete(selected) },
                )
            }
        }
    }
}

@Composable
fun VaultScreen(
    vm: SievlyViewModel,
    onUnlock: () -> Unit,
    onShowPaywall: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var detailEntry by remember { mutableStateOf<VaultEntry?>(null) }
    var removeEntry by remember { mutableStateOf<VaultEntry?>(null) }

    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.PickMultipleVisualMedia(maxItems = 20),
    ) { uris ->
        if (uris.isNotEmpty()) {
            scope.launch {
                if (!vm.canAddToVault(1)) {
                    onShowPaywall()
                } else {
                    val added = vm.addToVault(uris)
                    if (added < uris.size) onShowPaywall()
                }
            }
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.weight(1f)) {
                ScreenTitle(title = stringResource(R.string.vault_title))
            }
            if (vm.vaultUnlocked) {
                IconButton(
                    onClick = { vm.vaultUnlocked = false },
                    modifier = Modifier.padding(end = 8.dp),
                ) {
                    Icon(Icons.Filled.LockOpen, contentDescription = stringResource(R.string.vault_lock_now))
                }
            }
        }
        if (!vm.vaultUnlocked) {
            EmptyState(
                icon = Icons.Filled.Lock,
                title = stringResource(R.string.vault_locked_title),
                body = stringResource(R.string.vault_locked_body),
                actionLabel = stringResource(R.string.vault_unlock),
                onAction = onUnlock,
            )
            return@Column
        }
        Row(
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                if (vm.isPro) {
                    stringResource(R.string.vault_count_pro, vm.vaultEntries.size)
                } else {
                    stringResource(
                        R.string.vault_count,
                        vm.vaultEntries.size,
                        PureLogic.FREE_VAULT_LIMIT,
                    )
                },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f),
            )
            TextButton(
                onClick = {
                    if (vm.canAddToVault(1)) {
                        picker.launch(
                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly),
                        )
                    } else onShowPaywall()
                },
            ) {
                Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                Text(stringResource(R.string.vault_add))
            }
        }
        if (vm.vaultEntries.isEmpty()) {
            EmptyState(
                icon = Icons.Filled.Shield,
                title = stringResource(R.string.vault_empty_title),
                body = stringResource(R.string.vault_empty_body),
                actionLabel = stringResource(R.string.vault_add),
                onAction = {
                    picker.launch(
                        PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly),
                    )
                },
            )
        } else {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 104.dp),
                contentPadding = PaddingValues(16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
                modifier = Modifier.weight(1f),
            ) {
                items(vm.vaultEntries, key = { it.id }) { entry ->
                    VaultCell(vm = vm, entry = entry) { detailEntry = entry }
                }
            }
        }
    }

    detailEntry?.let { entry ->
        VaultDetailDialog(
            vm = vm,
            entry = entry,
            onDismiss = { detailEntry = null },
            onRemove = {
                detailEntry = null
                removeEntry = entry
            },
        )
    }
    removeEntry?.let { entry ->
        AlertDialog(
            onDismissRequest = { removeEntry = null },
            title = { Text(stringResource(R.string.vault_remove)) },
            text = { Text(stringResource(R.string.vault_remove_body)) },
            confirmButton = {
                TextButton(onClick = {
                    scope.launch { vm.removeVault(entry) }
                    removeEntry = null
                }) {
                    Text(
                        stringResource(R.string.action_delete),
                        color = MaterialTheme.colorScheme.error,
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { removeEntry = null }) {
                    Text(stringResource(R.string.action_cancel))
                }
            },
        )
    }
}

@Composable
fun VaultCell(vm: SievlyViewModel, entry: VaultEntry, onClick: () -> Unit) {
    val bitmap by produceState<android.graphics.Bitmap?>(initialValue = null, entry.id) {
        value = vm.vaultBitmap(entry)
    }
    Column {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(0.72f)
                .clip(RoundedCornerShape(14.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant)
                .clickable(onClick = onClick),
        ) {
            bitmap?.let {
                Image(
                    bitmap = it.asImageBitmap(),
                    contentDescription = entry.displayName,
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                )
            }
            Icon(
                Icons.Filled.Lock,
                contentDescription = null,
                tint = androidx.compose.ui.graphics.Color.White,
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .padding(6.dp)
                    .size(16.dp),
            )
        }
        Spacer(Modifier.height(4.dp))
        Text(
            formatDate(entry.addedAtMs),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
fun VaultDetailDialog(
    vm: SievlyViewModel,
    entry: VaultEntry,
    onDismiss: () -> Unit,
    onRemove: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val bitmap by produceState<android.graphics.Bitmap?>(initialValue = null, entry.id) {
        value = vm.vaultBitmap(entry)
    }
    val exportedMsg = stringResource(R.string.vault_exported)
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(entry.displayName, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                bitmap?.let {
                    Image(
                        bitmap = it.asImageBitmap(),
                        contentDescription = entry.displayName,
                        modifier = Modifier
                            .fillMaxWidth()
                            .aspectRatio(0.75f)
                            .clip(RoundedCornerShape(14.dp)),
                        contentScale = ContentScale.Fit,
                    )
                }
                Text(
                    PureLogic.formatBytes(entry.sizeBytes),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        },
        confirmButton = {
            TextButton(onClick = {
                scope.launch {
                    if (vm.exportVault(entry)) vm.message = exportedMsg
                    onDismiss()
                }
            }) { Text(stringResource(R.string.vault_export)) }
        },
        dismissButton = {
            Row {
                TextButton(onClick = onRemove) {
                    Text(
                        stringResource(R.string.vault_remove),
                        color = MaterialTheme.colorScheme.error,
                    )
                }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_close)) }
            }
        },
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DetailScreen(
    vm: SievlyViewModel,
    item: PhotoItem,
    onBack: () -> Unit,
    onRequestDelete: (List<PhotoItem>) -> Unit,
    onMoveToVault: (List<PhotoItem>) -> Unit,
) {
    val scope = rememberCoroutineScope()
    var ocrText by remember(item.id) { mutableStateOf<String?>(null) }
    var recognizing by remember(item.id) { mutableStateOf(false) }
    val bitmap by produceState<android.graphics.Bitmap?>(initialValue = null, item.id) {
        value = vm.media.loadBitmap(item.uri, maxDimension = 1600)
    }
    LaunchedEffect(item.id) {
        recognizing = true
        ocrText = vm.recognizeOne(item)
        recognizing = false
    }
    Column(
        Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .statusBarsPadding(),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.action_close))
            }
            Text(
                stringResource(R.string.detail_title),
                style = MaterialTheme.typography.titleLarge,
                modifier = Modifier.weight(1f),
            )
            IconButton(onClick = { onMoveToVault(listOf(item)) }) {
                Icon(Icons.Filled.Lock, contentDescription = stringResource(R.string.library_move_to_vault))
            }
            IconButton(onClick = { onRequestDelete(listOf(item)) }) {
                Icon(
                    Icons.Filled.Delete,
                    contentDescription = stringResource(R.string.action_delete),
                    tint = MaterialTheme.colorScheme.error,
                )
            }
        }
        LazyColumn(
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier.weight(1f),
        ) {
            item {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant),
                    contentAlignment = Alignment.Center,
                ) {
                    bitmap?.let {
                        Image(
                            bitmap = it.asImageBitmap(),
                            contentDescription = item.displayName,
                            modifier = Modifier.fillMaxWidth(),
                            contentScale = ContentScale.FillWidth,
                        )
                    } ?: CircularProgressIndicator(
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.padding(48.dp),
                    )
                }
            }
            item {
                Text(
                    stringResource(
                        R.string.detail_size,
                        item.width,
                        item.height,
                        PureLogic.formatBytes(item.sizeBytes),
                    ) + " · " + formatDate(item.dateTakenMs),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            item {
                SievlyCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            stringResource(R.string.detail_ocr_title),
                            style = MaterialTheme.typography.titleMedium,
                        )
                        when {
                            recognizing -> Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                CircularProgressIndicator(
                                    color = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.size(20.dp),
                                )
                                Text(
                                    stringResource(R.string.detail_recognize),
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            ocrText.isNullOrBlank() -> Text(
                                stringResource(R.string.detail_ocr_empty),
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            else -> Text(
                                ocrText ?: "",
                                style = MaterialTheme.typography.bodyMedium,
                            )
                        }
                    }
                }
            }
        }
    }
}
