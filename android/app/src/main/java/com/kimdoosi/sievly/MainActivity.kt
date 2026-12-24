package com.kimdoosi.sievly

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CleaningServices
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.viewmodel.compose.viewModel
import com.kimdoosi.sievly.core.PureLogic
import com.kimdoosi.sievly.data.PhotoItem
import com.kimdoosi.sievly.ui.CleanScreen
import com.kimdoosi.sievly.ui.DetailScreen
import com.kimdoosi.sievly.ui.LibraryScreen
import com.kimdoosi.sievly.ui.PaywallScreen
import com.kimdoosi.sievly.ui.SearchScreen
import com.kimdoosi.sievly.ui.SettingsScreen
import com.kimdoosi.sievly.ui.SievlyTheme
import com.kimdoosi.sievly.ui.SievlyViewModel
import com.kimdoosi.sievly.ui.VaultScreen
import com.kimdoosi.sievly.ui.WarrantyScreen
import kotlinx.coroutines.launch

class MainActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            SievlyTheme {
                SievlyApp()
            }
        }
    }

    override fun onStop() {
        super.onStop()
        // 앱이 백그라운드로 가면 보관함을 다시 잠근다.
        VaultLockState.lock()
    }
}

/** 보관함 잠금 상태 공유 (백그라운드 전환 시 재잠금). */
object VaultLockState {
    var unlocked: Boolean = false
    fun lock() {
        unlocked = false
    }
}

private enum class Tab(val labelRes: Int, val icon: ImageVector) {
    LIBRARY(R.string.tab_library, Icons.Filled.PhotoLibrary),
    SEARCH(R.string.tab_search, Icons.Filled.Search),
    CLEAN(R.string.tab_clean, Icons.Filled.CleaningServices),
    VAULT(R.string.tab_vault, Icons.Filled.Lock),
    WARRANTY(R.string.tab_warranty, Icons.Filled.VerifiedUser),
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SievlyApp(vm: SievlyViewModel = viewModel()) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }

    var tab by remember { mutableStateOf(Tab.LIBRARY) }
    var detailItem by remember { mutableStateOf<PhotoItem?>(null) }
    var showPaywall by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var pendingDelete by remember { mutableStateOf<List<PhotoItem>?>(null) }
    var quotaBlocked by remember { mutableStateOf<Int?>(null) }
    var vaultFullBlocked by remember { mutableStateOf(false) }
    var noScreenLock by remember { mutableStateOf(false) }

    val photoPermission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        Manifest.permission.READ_MEDIA_IMAGES
    } else {
        Manifest.permission.READ_EXTERNAL_STORAGE
    }
    var hasPermission by remember {
        mutableStateOf(
            ContextCompat.checkSelfPermission(context, photoPermission) ==
                PackageManager.PERMISSION_GRANTED,
        )
    }
    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        hasPermission = granted
        if (granted) {
            vm.refreshLibrary()
            vm.startIndexing()
        }
    }

    LaunchedEffect(hasPermission) {
        if (hasPermission) {
            vm.refreshLibrary()
        }
    }
    // 색인은 라이브러리가 로드된 뒤 자동 시작(찾기 무료 무제한).
    LaunchedEffect(vm.screenshots.size, hasPermission) {
        if (hasPermission && vm.screenshots.isNotEmpty()) vm.startIndexing()
    }
    LaunchedEffect(vm.message) {
        vm.message?.let {
            snackbar.showSnackbar(it)
            vm.message = null
        }
    }
    // 백그라운드 재잠금 반영
    LaunchedEffect(tab) {
        if (!VaultLockState.unlocked) vm.vaultUnlocked = false
    }

    val deleteDoneMsg = stringResource(R.string.delete_done)
    val deleteFailedMsg = stringResource(R.string.delete_failed)
    val vaultAddedMsg = stringResource(R.string.vault_added)

    // 시스템 휴지통 확인 화면(API 30+). 취소하면 아무것도 지워지지 않는다.
    var trashPendingCount by remember { mutableStateOf(0) }
    val trashLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartIntentSenderForResult(),
    ) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            vm.onDeleteSucceeded(trashPendingCount)
            detailItem = null
            vm.message = deleteDoneMsg
        }
        trashPendingCount = 0
    }

    fun requestDelete(items: List<PhotoItem>) {
        if (items.isEmpty()) return
        if (!vm.canDelete(items.size)) {
            quotaBlocked = vm.deletionsRemaining ?: 0
            return
        }
        pendingDelete = items
    }

    fun confirmDelete(items: List<PhotoItem>) {
        pendingDelete = null
        val pendingIntent = vm.media.createTrashRequest(items.map { it.uri })
        if (pendingIntent != null) {
            trashPendingCount = items.size
            trashLauncher.launch(
                IntentSenderRequest.Builder(pendingIntent.intentSender).build(),
            )
        } else {
            scope.launch {
                val deleted = vm.deleteDirectly(items)
                if (deleted > 0) {
                    vm.onDeleteSucceeded(deleted)
                    detailItem = null
                    vm.message = deleteDoneMsg
                } else {
                    vm.message = deleteFailedMsg
                }
            }
        }
    }

    fun moveToVault(items: List<PhotoItem>) {
        if (items.isEmpty()) return
        if (!vm.canAddToVault(1)) {
            vaultFullBlocked = true
            return
        }
        scope.launch {
            val added = vm.addToVault(items.map { it.uri })
            if (added > 0) {
                vm.message = vaultAddedMsg
                vm.clearSelection()
            }
            if (added < items.size) vaultFullBlocked = true
        }
    }

    fun unlockVault() {
        val activity = context as? FragmentActivity ?: return
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_WEAK or
            BiometricManager.Authenticators.DEVICE_CREDENTIAL
        val canAuth = BiometricManager.from(context).canAuthenticate(authenticators)
        if (canAuth != BiometricManager.BIOMETRIC_SUCCESS) {
            noScreenLock = true
            return
        }
        val prompt = BiometricPrompt(
            activity,
            ContextCompat.getMainExecutor(context),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    VaultLockState.unlocked = true
                    vm.vaultUnlocked = true
                    vm.refreshVault()
                }
            },
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(context.getString(R.string.vault_auth_title))
            .setSubtitle(context.getString(R.string.vault_auth_subtitle))
            .setAllowedAuthenticators(authenticators)
            .build()
        prompt.authenticate(info)
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = {
                        Text(
                            stringResource(R.string.app_name),
                            style = MaterialTheme.typography.titleLarge,
                        )
                    },
                    actions = {
                        IconButton(onClick = { showSettings = true }) {
                            Icon(
                                Icons.Filled.Settings,
                                contentDescription = stringResource(R.string.action_settings),
                            )
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = MaterialTheme.colorScheme.background,
                    ),
                )
            },
            bottomBar = {
                NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
                    Tab.entries.forEach { entry ->
                        NavigationBarItem(
                            selected = tab == entry,
                            onClick = {
                                tab = entry
                                vm.clearSelection()
                            },
                            icon = {
                                Icon(entry.icon, contentDescription = stringResource(entry.labelRes))
                            },
                            label = { Text(stringResource(entry.labelRes)) },
                            colors = NavigationBarItemDefaults.colors(
                                selectedIconColor = MaterialTheme.colorScheme.primary,
                                selectedTextColor = MaterialTheme.colorScheme.primary,
                                indicatorColor = MaterialTheme.colorScheme.primaryContainer,
                            ),
                        )
                    }
                }
            },
            snackbarHost = { SnackbarHost(snackbar) },
            containerColor = MaterialTheme.colorScheme.background,
        ) { padding ->
            Box(Modifier.padding(padding)) {
                when (tab) {
                    Tab.LIBRARY -> LibraryScreen(
                        vm = vm,
                        hasPermission = hasPermission,
                        onRequestPermission = { permissionLauncher.launch(photoPermission) },
                        onOpenDetail = { detailItem = it },
                        onRequestDelete = ::requestDelete,
                        onMoveToVault = ::moveToVault,
                    )
                    Tab.SEARCH -> SearchScreen(
                        vm = vm,
                        hasPermission = hasPermission,
                        onRequestPermission = { permissionLauncher.launch(photoPermission) },
                        onOpenDetail = { detailItem = it },
                    )
                    Tab.CLEAN -> CleanScreen(
                        vm = vm,
                        hasPermission = hasPermission,
                        onRequestPermission = { permissionLauncher.launch(photoPermission) },
                        onOpenDetail = { detailItem = it },
                        onRequestDelete = ::requestDelete,
                    )
                    Tab.VAULT -> VaultScreen(
                        vm = vm,
                        onUnlock = ::unlockVault,
                        onShowPaywall = { showPaywall = true },
                    )
                    Tab.WARRANTY -> WarrantyScreen(
                        onShowPaywall = { showPaywall = true },
                    )
                }
            }
        }

        // 오버레이 화면들
        detailItem?.let { item ->
            BackHandler { detailItem = null }
            DetailScreen(
                vm = vm,
                item = item,
                onBack = { detailItem = null },
                onRequestDelete = ::requestDelete,
                onMoveToVault = ::moveToVault,
            )
        }
        if (showSettings) {
            BackHandler { showSettings = false }
            SettingsScreen(
                vm = vm,
                onBack = { showSettings = false },
                onShowPaywall = { showPaywall = true },
            )
        }
        if (showPaywall) {
            BackHandler { showPaywall = false }
            PaywallScreen(vm = vm, onClose = { showPaywall = false })
        }
    }

    pendingDelete?.let { items ->
        AlertDialog(
            onDismissRequest = { pendingDelete = null },
            title = { Text(stringResource(R.string.delete_confirm_title)) },
            text = {
                Text(
                    if (items.size == 1) {
                        stringResource(R.string.delete_confirm_single)
                    } else {
                        stringResource(
                            R.string.delete_confirm_body,
                            items.size,
                            PureLogic.formatBytes(items.sumOf { it.sizeBytes }),
                        )
                    },
                )
            },
            confirmButton = {
                TextButton(onClick = { confirmDelete(items) }) {
                    Text(
                        stringResource(R.string.action_delete),
                        color = MaterialTheme.colorScheme.error,
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingDelete = null }) {
                    Text(stringResource(R.string.action_cancel))
                }
            },
        )
    }

    quotaBlocked?.let { remaining ->
        AlertDialog(
            onDismissRequest = { quotaBlocked = null },
            title = { Text(stringResource(R.string.quota_title)) },
            text = { Text(stringResource(R.string.quota_body, remaining)) },
            confirmButton = {
                TextButton(onClick = {
                    quotaBlocked = null
                    showPaywall = true
                }) { Text(stringResource(R.string.action_upgrade)) }
            },
            dismissButton = {
                TextButton(onClick = { quotaBlocked = null }) {
                    Text(stringResource(R.string.action_cancel))
                }
            },
        )
    }

    if (vaultFullBlocked) {
        AlertDialog(
            onDismissRequest = { vaultFullBlocked = false },
            title = { Text(stringResource(R.string.vault_full_title)) },
            text = { Text(stringResource(R.string.vault_full_body)) },
            confirmButton = {
                TextButton(onClick = {
                    vaultFullBlocked = false
                    showPaywall = true
                }) { Text(stringResource(R.string.action_upgrade)) }
            },
            dismissButton = {
                TextButton(onClick = { vaultFullBlocked = false }) {
                    Text(stringResource(R.string.action_cancel))
                }
            },
        )
    }

    if (noScreenLock) {
        AlertDialog(
            onDismissRequest = { noScreenLock = false },
            title = { Text(stringResource(R.string.vault_locked_title)) },
            text = { Text(stringResource(R.string.vault_no_biometric)) },
            confirmButton = {
                TextButton(onClick = {
                    noScreenLock = false
                    context.startActivity(Intent(android.provider.Settings.ACTION_SECURITY_SETTINGS))
                }) { Text(stringResource(R.string.action_open_settings)) }
            },
            dismissButton = {
                TextButton(onClick = { noScreenLock = false }) {
                    Text(stringResource(R.string.action_cancel))
                }
            },
        )
    }
}
