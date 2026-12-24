package com.kimdoosi.sievly.ui

import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.kimdoosi.sievly.BuildConfig
import com.kimdoosi.sievly.R
import com.kimdoosi.sievly.core.WarrantyItem
import com.kimdoosi.sievly.core.WarrantyLogic
import com.kimdoosi.sievly.data.WarrantyStore
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID

/**
 * 영수증·보증 금고: 구매한 물건의 보증 만료를 놓치지 않게 한다.
 * 영수증 텍스트를 붙여넣으면 구매일·금액·보증기간을 자동으로 읽는다.
 * 무료 10건, 이후 Pro. 내보내기(CSV)는 무료에서도 잠그지 않는다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WarrantyScreen(onShowPaywall: () -> Unit) {
    val context = LocalContext.current
    val store = remember { WarrantyStore(context) }
    var items by remember {
        mutableStateOf(
            store.load().ifEmpty {
                if (BuildConfig.DEBUG) demoItems().also { store.save(it) } else emptyList()
            },
        )
    }
    var showAdd by remember { mutableStateOf(false) }
    val today = LocalDate.now().toEpochDay()
    val sorted = WarrantyLogic.sortedByExpiry(items)
    val soon = WarrantyLogic.expiringSoonCount(items, today)
    val protected = WarrantyLogic.protectedValueCents(items, today)

    fun persist(next: List<WarrantyItem>) {
        items = next
        store.save(next)
    }

    Column(Modifier.fillMaxSize().padding(horizontal = 20.dp)) {
        Spacer(Modifier.height(8.dp))
        Text(
            stringResource(R.string.warranty_title),
            style = MaterialTheme.typography.headlineLarge,
            fontWeight = FontWeight.Bold,
        )
        Text(
            stringResource(R.string.warranty_subtitle),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Spacer(Modifier.height(16.dp))

        if (items.isNotEmpty()) {
            Card(
                shape = RoundedCornerShape(20.dp),
                colors = CardDefaults.cardColors(
                    containerColor = MaterialTheme.colorScheme.primaryContainer,
                ),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(Modifier.padding(20.dp)) {
                    Text(
                        protected.entries.joinToString(" · ") { (cur, cents) ->
                            formatMoney(cents, cur)
                        }.ifEmpty { formatMoney(0, "USD") },
                        style = MaterialTheme.typography.headlineMedium,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onPrimaryContainer,
                    )
                    Text(
                        if (soon > 0) {
                            stringResource(R.string.warranty_summary_soon, items.size, soon)
                        } else {
                            stringResource(R.string.warranty_summary, items.size)
                        },
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onPrimaryContainer,
                    )
                }
            }
            Spacer(Modifier.height(16.dp))
        }

        if (sorted.isEmpty()) {
            EmptyState(
                icon = Icons.Filled.VerifiedUser,
                title = stringResource(R.string.warranty_empty_title),
                body = stringResource(R.string.warranty_empty_body),
            )
        } else {
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.weight(1f),
            ) {
                items(sorted, key = { it.id }) { item ->
                    WarrantyCard(
                        item = item,
                        today = today,
                        onDelete = { persist(items.filterNot { it.id == item.id }) },
                    )
                }
            }
        }

        Spacer(Modifier.height(12.dp))
        Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PrimaryButton(
                text = stringResource(R.string.warranty_add),
                modifier = Modifier.weight(1f),
            ) {
                if (items.size >= WarrantyLogic.FREE_LIMIT) onShowPaywall() else showAdd = true
            }
            if (items.isNotEmpty()) {
                IconButton(onClick = {
                    val csv = WarrantyLogic.toCsv(items)
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/csv"
                        putExtra(Intent.EXTRA_SUBJECT, "Sievly warranties")
                        putExtra(Intent.EXTRA_TEXT, csv)
                    }
                    context.startActivity(Intent.createChooser(intent, null))
                }) {
                    Icon(Icons.Filled.Share, contentDescription = stringResource(R.string.warranty_export))
                }
            }
        }
        Spacer(Modifier.height(16.dp))
    }

    if (showAdd) {
        AddWarrantyDialog(
            onDismiss = { showAdd = false },
            onAdd = { item ->
                persist(items + item)
                showAdd = false
            },
        )
    }
}

@Composable
private fun WarrantyCard(item: WarrantyItem, today: Long, onDelete: () -> Unit) {
    val days = item.daysLeft(today)
    val status = item.status(today)
    val (chipText, chipColor) = when (status) {
        WarrantyItem.Status.EXPIRED ->
            stringResource(R.string.warranty_expired) to MaterialTheme.colorScheme.error
        WarrantyItem.Status.EXPIRING_SOON ->
            stringResource(R.string.warranty_days_left, days) to MaterialTheme.colorScheme.error
        WarrantyItem.Status.ACTIVE ->
            stringResource(R.string.warranty_days_left, days) to MaterialTheme.colorScheme.primary
    }
    val fmt = DateTimeFormatter.ofPattern("MMM d, yyyy", Locale.US)
    Card(
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            Modifier.padding(start = 20.dp, top = 16.dp, bottom = 16.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text(item.product, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                Text(
                    listOf(item.store, formatMoney(item.priceCents, item.currency))
                        .filter { it.isNotBlank() }.joinToString(" · "),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    stringResource(
                        R.string.warranty_until,
                        LocalDate.ofEpochDay(item.expiryDay).format(fmt),
                    ),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Text(chipText, color = chipColor, fontWeight = FontWeight.Bold)
            IconButton(onClick = onDelete) {
                Icon(
                    Icons.Filled.Delete,
                    contentDescription = stringResource(R.string.action_delete),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun AddWarrantyDialog(onDismiss: () -> Unit, onAdd: (WarrantyItem) -> Unit) {
    var receiptText by remember { mutableStateOf("") }
    var product by remember { mutableStateOf("") }
    val parsed = remember(receiptText) {
        if (receiptText.isBlank()) null else WarrantyLogic.parseReceipt(receiptText)
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.warranty_add_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    value = product,
                    onValueChange = { product = it },
                    label = { Text(stringResource(R.string.warranty_product)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = receiptText,
                    onValueChange = { receiptText = it },
                    label = { Text(stringResource(R.string.warranty_paste_receipt)) },
                    minLines = 4,
                    modifier = Modifier.fillMaxWidth(),
                )
                parsed?.let { p ->
                    Text(
                        stringResource(
                            R.string.warranty_parsed,
                            p.store.ifBlank { "—" },
                            formatMoney(p.priceCents, p.currency),
                            p.warrantyMonths,
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = product.isNotBlank(),
                onClick = {
                    val p = parsed
                    onAdd(
                        WarrantyItem(
                            id = UUID.randomUUID().toString(),
                            product = product.trim(),
                            store = p?.store ?: "",
                            purchaseDay = p?.purchaseDay ?: LocalDate.now().toEpochDay(),
                            warrantyMonths = p?.warrantyMonths ?: 12,
                            priceCents = p?.priceCents ?: 0,
                            currency = p?.currency ?: "USD",
                        ),
                    )
                },
            ) { Text(stringResource(R.string.warranty_save)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) }
        },
    )
}

private fun formatMoney(cents: Long, currency: String): String {
    val symbol = when (currency) {
        "USD" -> "$"; "EUR" -> "€"; "GBP" -> "£"; "JPY" -> "¥"; "KRW" -> "₩"
        else -> "$currency "
    }
    return if (currency == "KRW" || currency == "JPY") {
        symbol + String.format(Locale.US, "%,d", cents / 100)
    } else {
        symbol + String.format(Locale.US, "%,.2f", cents / 100.0)
    }
}

private fun demoItems(): List<WarrantyItem> {
    val today = LocalDate.now()
    return listOf(
        WarrantyItem("demo-1", "Samsung 55\" Crystal UHD TV", "Best Buy",
            today.minusMonths(23).toEpochDay(), 24, 70199, "USD"),
        WarrantyItem("demo-2", "LG WashTower", "LG.com",
            today.minusMonths(8).toEpochDay(), 24, 149900, "USD"),
        WarrantyItem("demo-3", "Dyson V15 Detect", "Dyson",
            today.minusMonths(5).toEpochDay(), 24, 74900, "USD"),
        WarrantyItem("demo-4", "MacBook Air M3", "Apple Store",
            today.minusMonths(2).toEpochDay(), 12, 109900, "USD"),
    )
}
