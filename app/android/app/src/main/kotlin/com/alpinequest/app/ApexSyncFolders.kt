package com.alpinequest.app

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.provider.DocumentsContract
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** Read-only access to the folder the user explicitly shares with Apex. */
class ApexSyncFolders(private val activity: Activity) {
    private val preferences by lazy { activity.getSharedPreferences("apex_sync_folders", Activity.MODE_PRIVATE) }
    private var pending: Pair<String, MethodChannel.Result>? = null

    fun bind(messenger: BinaryMessenger) {
        MethodChannel(messenger, "sabyrmap/apex_sync_folder").setMethodCallHandler { call, result ->
            val subject = call.argument<String>("subject")
            if (subject.isNullOrBlank() || subject.length > 512) {
                result.error("invalid_account", "Не удалось определить учётную запись Apex", null)
                return@setMethodCallHandler
            }
            val key = accountKey(subject)
            when (call.method) {
                "select" -> {
                    if (pending != null) {
                        result.error("busy", "Выбор папки уже открыт", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                            pending = key to result
                            activity.startActivityForResult(intent, REQUEST_FOLDER)
                        } catch (error: Exception) {
                            pending = null
                            result.error("folder_picker", "Не удалось открыть выбор папки", null)
                        }
                    }
                }
                "status" -> result.success(grantedUri(key) != null)
                "scan" -> {
                    val root = grantedUri(key)
                    if (root == null) {
                        result.error("folder_access", "Выберите общую папку Apex заново", null)
                    } else {
                        Thread {
                            try {
                                val counts = scan(root)
                                activity.runOnUiThread { result.success(counts) }
                            } catch (error: Exception) {
                                activity.runOnUiThread { result.error("folder_read", "Не удалось прочитать общую папку Apex", null) }
                            }
                        }.start()
                    }
                }
                "listAssets", "readAsset" -> {
                    val root = grantedUri(key)
                    val project = call.argument<String>("projectId")
                    val name = call.argument<String>("name")
                    if (root == null) {
                        result.error("folder_access", "Выберите общую папку Apex заново", null)
                    } else if (project == null || !PILOT_PROJECT.matches(project) ||
                        (call.method == "readAsset" && (name == null || !isAssetName(name)))) {
                        result.error("asset_scope", "Некорректный файл или проект Apex", null)
                    } else {
                        Thread {
                            try {
                                val value = if (call.method == "listAssets") listAssets(root, project)
                                    else readAsset(root, project, requireNotNull(name))
                                activity.runOnUiThread { result.success(value) }
                            } catch (_: Exception) {
                                activity.runOnUiThread {
                                    result.error("asset_read", "Не удалось прочитать полученные файлы Apex", null)
                                }
                            }
                        }.start()
                    }
                }
                "pilotEncrypt", "pilotDecrypt", "pilotRead", "pilotCertificate" -> {
                    val debug = activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
                    if (!debug) {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                    val project = call.argument<String>("projectId")
                    if (project == null || !PILOT_PROJECT.matches(project)) {
                        result.error("pilot_project", "Некорректный личный проект", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val value = when (call.method) {
                                "pilotEncrypt" -> encryptPilot(subject, project, requireNotNull(call.argument<ByteArray>("bytes")))
                                "pilotDecrypt" -> decryptPilot(subject, project, requireNotNull(call.argument<String>("envelope")))
                                "pilotRead" -> readPilot(grantedUri(key) ?: error("Folder access"), project,
                                    requireNotNull(call.argument<String>("messageId")))
                                else -> readPilotFile("apex_waypoint_pilot.crt", 1, 65536)
                            }
                            activity.runOnUiThread { result.success(value) }
                        } catch (_: Exception) {
                            val message = when (call.method) {
                                "pilotEncrypt" -> "Не удалось зашифровать тестовую метку"
                                "pilotDecrypt" -> "Не удалось проверить ключ, аккаунт или целостность сообщения"
                                "pilotRead" -> "Не удалось открыть тестовый файл Apex"
                                else -> "Требуется проверенный сертификат Apex"
                            }
                            activity.runOnUiThread { result.error("pilot_failed", message, null) }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_FOLDER) return false
        val current = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            current.second.success(false)
            return true
        }
        try {
            require(DocumentsContract.isTreeUri(uri))
            require((data?.flags ?: 0) and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
            activity.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (!preferences.edit().putString(current.first, uri.toString()).commit()) throw IllegalStateException()
            current.second.success(true)
        } catch (error: Exception) {
            current.second.error("folder_access", "Не удалось сохранить доступ к папке", null)
        }
        return true
    }

    private fun grantedUri(key: String): Uri? {
        val saved = preferences.getString(key, null) ?: return null
        val uri = Uri.parse(saved)
        return if (activity.contentResolver.persistedUriPermissions.any { it.uri == uri && it.isReadPermission }) uri else null
    }

    private fun accountKey(subject: String): String = MessageDigest.getInstance("SHA-256")
        .digest(subject.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it.toInt() and 0xff) }

    private data class Entry(val id: String, val name: String, val directory: Boolean, val size: Long?)

    private inner class TreeReader(val root: Uri) {
        private var inspected = 0
        var truncated = false
            private set

        fun children(id: String): List<Entry> {
            if (truncated) return emptyList()
            val uri = DocumentsContract.buildChildDocumentsUriUsingTree(root, id)
            val projection = arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
                DocumentsContract.Document.COLUMN_SIZE,
            )
            val entries = mutableListOf<Entry>()
            val cursor = activity.contentResolver.query(uri, projection, null, null, null)
                ?: throw IllegalStateException("Document provider unavailable")
            cursor.use {
                while (it.moveToNext()) {
                    if (++inspected > MAX_ENTRIES) {
                        truncated = true
                        break
                    }
                    val documentId = it.getString(0) ?: continue
                    val name = it.getString(1) ?: continue
                    val directory = it.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR
                    entries.add(Entry(documentId, name, directory, if (it.isNull(3)) null else it.getLong(3)))
                }
            }
            return entries
        }

        fun folder(vararg names: String): String? {
            var id = DocumentsContract.getTreeDocumentId(root)
            for (name in names) {
                id = children(id).singleOrNull { it.directory && it.name == name }?.id ?: return null
            }
            return id
        }
    }

    private fun scan(root: Uri): Map<String, Any> {
        val reader = TreeReader(root)
        val map = reader.folder("media", "map")
            ?: return mapOf("count" to 0, "truncated" to reader.truncated)
        var count = 0
        for (area in reader.children(map)) {
            if (!area.directory || !(area.name == "personal" || area.name.startsWith("department-"))) continue
            for (folder in reader.children(area.id)) {
                if (!folder.directory || !(folder.name == "root" || folder.name.startsWith("project-"))) continue
                count += reader.children(folder.id).count { !it.directory && it.name.endsWith(".enc", ignoreCase = true) }
            }
        }
        return mapOf("count" to count, "truncated" to reader.truncated)
    }

    private fun isAssetName(name: String): Boolean =
        name.length <= 255 && name.none { it == '/' || it == '\\' || it.isISOControl() } && ASSET_NAME.matches(name)

    private fun listAssets(root: Uri, project: String): Map<String, Any> {
        val reader = TreeReader(root)
        val folder = reader.folder("media", "map", "personal", "project-$project")
        val files = folder?.let(reader::children).orEmpty()
            .filter { !it.directory && isAssetName(it.name) }
            .sortedByDescending { it.name }
            .map { mapOf("name" to it.name, "size" to it.size) }
        return mapOf("files" to files, "truncated" to reader.truncated)
    }

    private fun readAsset(root: Uri, project: String, name: String): ByteArray {
        val reader = TreeReader(root)
        val folder = requireNotNull(reader.folder("media", "map", "personal", "project-$project"))
        val file = requireNotNull(reader.children(folder).singleOrNull { !it.directory && it.name == name })
        require(file.size == null || file.size in 1L..MAX_ASSET_BYTES.toLong())
        val uri = DocumentsContract.buildDocumentUriUsingTree(root, file.id)
        val input = requireNotNull(activity.contentResolver.openInputStream(uri))
        return readBounded(input, MAX_ASSET_BYTES).also { require(it.isNotEmpty()) }
    }

    private fun readBounded(input: java.io.InputStream, limit: Int): ByteArray {
        return input.use {
            val content = java.io.ByteArrayOutputStream()
            val chunk = ByteArray(4096)
            while (true) {
                val count = it.read(chunk)
                if (count < 0) break
                check(content.size() + count <= limit)
                content.write(chunk, 0, count)
            }
            content.toByteArray()
        }
    }

    private fun readPilotFile(name: String, minBytes: Int, maxBytes: Int): ByteArray {
        val file = File(activity.noBackupFilesDir, name)
        require(file.isFile && file.length() in minBytes.toLong()..maxBytes.toLong())
        return file.readBytes().also { require(it.size in minBytes..maxBytes) }
    }

    private fun pilotCipher(mode: Int, subject: String, project: String, nonce: ByteArray): Cipher {
        require(!subject.contains(0.toChar()))
        val key = readPilotFile("apex_waypoint_pilot.key", 32, 32)
        try {
            return Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(mode, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
                updateAAD(listOf(PILOT_PREFIX, subject, project).joinToString(0.toChar().toString()).toByteArray(Charsets.UTF_8))
            }
        } finally {
            key.fill(0)
        }
    }

    private fun encryptPilot(subject: String, project: String, bytes: ByteArray): String {
        require(bytes.size in 1..PILOT_PAYLOAD_BYTES)
        val nonce = ByteArray(PILOT_NONCE_BYTES).also { SecureRandom().nextBytes(it) }
        val encrypted = pilotCipher(Cipher.ENCRYPT_MODE, subject, project, nonce).doFinal(bytes)
        return PILOT_PREFIX + Base64.encodeToString(nonce + encrypted, Base64.NO_WRAP)
    }

    private fun decryptPilot(subject: String, project: String, envelope: String): ByteArray {
        require(envelope.startsWith(PILOT_PREFIX) && envelope.length <= PILOT_ENVELOPE_BYTES)
        val packed = Base64.decode(envelope.removePrefix(PILOT_PREFIX), Base64.NO_WRAP)
        require(packed.size in (PILOT_NONCE_BYTES + 17)..(PILOT_NONCE_BYTES + 16 + PILOT_PAYLOAD_BYTES))
        val nonce = packed.copyOfRange(0, PILOT_NONCE_BYTES)
        return pilotCipher(Cipher.DECRYPT_MODE, subject, project, nonce)
            .doFinal(packed, PILOT_NONCE_BYTES, packed.size - PILOT_NONCE_BYTES)
    }

    private fun readPilot(root: Uri, project: String, messageId: String): String? {
        require(PILOT_MESSAGE_ID.matches(messageId))
        val resolver = activity.contentResolver
        var inspected = 0
        fun child(parent: String, name: String, isDirectory: Boolean): String? {
            val uri = DocumentsContract.buildChildDocumentsUriUsingTree(root, parent)
            val projection = arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE)
            return resolver.query(uri, projection, null, null, null)?.use { cursor ->
                while (cursor.moveToNext()) {
                    check(++inspected <= MAX_ENTRIES)
                    if (cursor.getString(1) != name) continue
                    val directory = cursor.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR
                    if (directory == isDirectory) return@use cursor.getString(0)
                }
                null
            }
        }
        var parent = DocumentsContract.getTreeDocumentId(root)
        for (name in listOf("media", "map", "personal", "project-$project")) {
            parent = child(parent, name, true) ?: return null
        }
        val id = child(parent, "$messageId.enc", false) ?: return null
        val uri = DocumentsContract.buildDocumentUriUsingTree(root, id)
        val input = resolver.openInputStream(uri) ?: return null
        return readBounded(input, PILOT_ENVELOPE_BYTES).toString(Charsets.UTF_8)
            .also { require(it.startsWith(PILOT_PREFIX)) }
    }

    companion object {
        private val PILOT_PROJECT = Regex("[a-zA-Z0-9_-]{1,200}")
        private val PILOT_MESSAGE_ID = Regex("[a-zA-Z0-9_-]{1,128}")
        private const val PILOT_PREFIX = "sabyrmap-pilot-v1."
        private const val PILOT_NONCE_BYTES = 12
        private const val PILOT_PAYLOAD_BYTES = 128 * 1024
        private const val PILOT_ENVELOPE_BYTES = 180000
        private const val REQUEST_FOLDER = 8112
        private val ASSET_NAME = Regex("[a-f0-9]{24}-.+\\.(kml|kmz|gpx)", RegexOption.IGNORE_CASE)
        private const val MAX_ASSET_BYTES = 1024 * 1024
        private const val MAX_ENTRIES = 5000
    }
}
