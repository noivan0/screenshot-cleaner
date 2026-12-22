package com.kimdoosi.sievly.data

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * 보관함. AES-256-GCM, 키는 AndroidKeyStore(하드웨어 백업 가능 시 TEE)에 보관.
 * 파일 형식: [12바이트 IV][암호문+태그]. 메타데이터는 vault/index.json.
 * 열람 게이트는 UI의 BiometricPrompt(생체·기기 PIN)가 맡는다.
 * 백업·기기 이전에서 제외된다(AndroidManifest/추출 규칙).
 */
class VaultService(private val context: Context) {

    private val vaultDir = File(context.filesDir, "vault").apply { mkdirs() }
    private val indexFile = File(vaultDir, "index.json")

    fun entries(): List<VaultEntry> {
        if (!indexFile.exists()) return emptyList()
        return runCatching {
            val array = JSONArray(indexFile.readText())
            List(array.length()) { i ->
                val o = array.getJSONObject(i)
                VaultEntry(
                    id = o.getString("id"),
                    displayName = o.optString("name"),
                    mimeType = o.optString("mime", "image/jpeg"),
                    sizeBytes = o.optLong("size"),
                    addedAtMs = o.optLong("added"),
                )
            }.filter { File(vaultDir, "${it.id}.enc").exists() }
                .sortedByDescending { it.addedAtMs }
        }.getOrDefault(emptyList())
    }

    private fun saveEntries(entries: List<VaultEntry>) {
        val array = JSONArray()
        entries.forEach { e ->
            array.put(
                JSONObject()
                    .put("id", e.id).put("name", e.displayName)
                    .put("mime", e.mimeType).put("size", e.sizeBytes)
                    .put("added", e.addedAtMs),
            )
        }
        val tmp = File(vaultDir, "index.json.tmp")
        tmp.writeText(array.toString())
        tmp.renameTo(indexFile)
    }

    /** 원본 바이트를 읽어 암호화해 넣는다. 원본 삭제는 호출 측이 따로 확인받는다. */
    suspend fun add(uri: Uri): VaultEntry = withContext(Dispatchers.IO) {
        val resolver = context.contentResolver
        val bytes = resolver.openInputStream(uri)?.use { it.readBytes() }
            ?: error("cannot read $uri")
        val name = queryDisplayName(uri) ?: "photo_${System.currentTimeMillis()}.jpg"
        val mime = resolver.getType(uri) ?: "image/jpeg"
        val id = UUID.randomUUID().toString()
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(bytes)
        File(vaultDir, "$id.enc").outputStream().use { out ->
            out.write(cipher.iv)
            out.write(encrypted)
        }
        val entry = VaultEntry(id, name, mime, bytes.size.toLong(), System.currentTimeMillis())
        saveEntries(entries() + entry)
        entry
    }

    suspend fun decrypt(entry: VaultEntry): ByteArray = withContext(Dispatchers.IO) {
        val raw = File(vaultDir, "${entry.id}.enc").readBytes()
        val iv = raw.copyOfRange(0, IV_BYTES)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(TAG_BITS, iv))
        cipher.doFinal(raw.copyOfRange(IV_BYTES, raw.size))
    }

    /** 갤러리(Pictures/Sievly)로 다시 내보낸다. */
    suspend fun exportToGallery(entry: VaultEntry): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            val bytes = decrypt(entry)
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, entry.displayName)
                put(MediaStore.Images.Media.MIME_TYPE, entry.mimeType)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Sievly")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
            }
            val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            }
            val uri = context.contentResolver.insert(collection, values) ?: return@runCatching false
            context.contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                context.contentResolver.update(uri, values, null, null)
            }
            true
        }.getOrDefault(false)
    }

    suspend fun remove(entry: VaultEntry) = withContext(Dispatchers.IO) {
        File(vaultDir, "${entry.id}.enc").delete()
        saveEntries(entries().filter { it.id != entry.id })
    }

    private fun queryDisplayName(uri: Uri): String? =
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .build(),
        )
        return generator.generateKey()
    }

    companion object {
        private const val KEY_ALIAS = "sievly_vault_key"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val IV_BYTES = 12
        private const val TAG_BITS = 128
    }
}
