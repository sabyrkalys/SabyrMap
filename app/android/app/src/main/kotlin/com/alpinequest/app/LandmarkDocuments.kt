package com.alpinequest.app

import android.app.Activity
import android.content.ClipData
import android.content.ComponentName
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

class LandmarkFileProvider : FileProvider()

class LandmarkDocuments(private val activity: Activity) {
    private data class PendingExport(val source: File, val name: String, val result: MethodChannel.Result, val discardOnFailure: Boolean = true)
    private data class PendingPick(val maps: Boolean, val result: MethodChannel.Result)

    private var pickResult: PendingPick? = null
    private var pendingExport: PendingExport? = null
    private var pickedMap: Uri? = null

    fun bind(messenger: BinaryMessenger) {
        MethodChannel(messenger, "sabyrmap/landmark_documents").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "readExport" -> {
                        val uri = Uri.parse(checkNotNull(call.argument<String>("uri")))
                        require(uri.scheme == "content")
                        val maxBytes = checkNotNull(call.argument<Number>("maxBytes")).toInt()
                        require(maxBytes in 1..(1024 * 1024))
                        Thread {
                            try {
                                val stream = activity.contentResolver.openInputStream(uri)
                                    ?: throw IOException("Export unavailable")
                                val bytes = stream.use { input ->
                                    val output = java.io.ByteArrayOutputStream()
                                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                                    while (true) {
                                        val count = input.read(buffer)
                                        if (count < 0) break
                                        if (output.size() + count > maxBytes) throw ExportTooLarge()
                                        output.write(buffer, 0, count)
                                    }
                                    output.toByteArray()
                                }
                                activity.runOnUiThread { result.success(bytes) }
                            } catch (_: ExportTooLarge) {
                                activity.runOnUiThread { result.error("export_too_large", null, null) }
                            } catch (_: Exception) {
                                activity.runOnUiThread { result.error("export_unavailable", null, null) }
                            }
                        }.start()
                    }
                    "pick" -> pick(call.argument("folder"), call.argument<Boolean>("maps") == true, result)
                    "copyPickedMap" -> {
                        val uri = checkNotNull(pickedMap)
                        require(uri.toString() == call.argument<String>("uri"))
                        pickedMap = null
                        val maxBytes = call.argument<Number>("maxBytes")?.toLong()
                        Thread {
                            try {
                                val path = copyToCache(uri, maps = true, maxBytes = maxBytes)
                                activity.runOnUiThread { result.success(path) }
                            } catch (e: Exception) {
                                activity.runOnUiThread { result.error("read_failed", e.message, null) }
                            }
                        }.start()
                    }
                    "downloadsDirectory" -> result.success(File(sharedStorage(), Environment.DIRECTORY_DOWNLOADS).absolutePath)
                    "openFolderInFiles" -> {
                        openFolderInFiles(checkNotNull(call.argument<String>("folder")))
                        result.success(null)
                    }
                    "sharedMediaDirectory" -> result.success(
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) File(sharedStorage(), MEDIA_DIRECTORY).absolutePath else null
                    )
                    "publishExport" -> publishExport(
                        File(checkNotNull(call.argument<String>("path"))),
                        call.argument<String>("filename"),
                        call.argument<String>("mimeType") ?: "application/octet-stream",
                        when {
                            call.argument<Boolean>("orthophotos") == true -> "maps/orthophoto"
                            call.argument<Boolean>("maps") == true -> "maps"
                            else -> "landmarks/exports"
                        },
                        result,
                    )
                    "exportLandmarks" -> exportLandmarks(
                        File(checkNotNull(call.argument<String>("path"))),
                        call.argument<String>("mimeType") ?: "application/octet-stream",
                        call.argument<Boolean>("chooseLocation") == true,
                        result,
                    )
                    "open", "share" -> {
                        launchFile(
                            checkNotNull(call.argument<String>("path")),
                            call.argument<String>("mimeType") ?: "application/octet-stream",
                            call.method == "share",
                            call.argument<String>("message"),
                            call.argument<String>("contentUri"),
                            call.argument<Boolean>("chooser") == true,
                        )
                        result.success(null)
                    }
                    "openWaypointPhoto" -> openWaypointPhoto(checkNotNull(call.argument<ByteArray>("bytes")), result)
                    "openMapLink" -> {
                        val uri = Uri.parse(checkNotNull(call.argument<String>("uri")))
                        require(uri.scheme == "geo" || uri.scheme == "https")
                        val intent = Intent(Intent.ACTION_VIEW, uri)
                        val launch = if (call.argument<Boolean>("chooser") == true) {
                            Intent.createChooser(intent, null).apply {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                                    putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(ComponentName(activity, activity.javaClass)))
                                }
                            }
                        } else intent
                        activity.startActivity(launch)
                        result.success(null)
                    }
                    "shareText" -> {
                        val intent = Intent(Intent.ACTION_SEND).setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                        activity.startActivity(Intent.createChooser(intent, null))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("documents", e.message, null)
            }
        }
    }

    private class ExportTooLarge : IOException()

    private fun documentUri(path: String): Uri? {
        val root = sharedStorage().absolutePath
        if (path != root && !path.startsWith("$root/")) return null
        val relative = path.removePrefix(root).trimStart('/')
        return DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", "primary:$relative")
    }

    private fun openFolderInFiles(path: String) {
        val uri = requireNotNull(documentUri(path))
        val intent = Intent(Intent.ACTION_VIEW).setDataAndType(uri, DocumentsContract.Document.MIME_TYPE_DIR)
        val flags = PackageManager.MATCH_SYSTEM_ONLY or PackageManager.MATCH_DEFAULT_ONLY
        activity.packageManager.resolveActivity(intent, flags)?.activityInfo?.packageName?.let(intent::setPackage)
        activity.startActivity(intent)
    }

    private fun pick(folder: String?, maps: Boolean, result: MethodChannel.Result) {
        if (pickResult != null) {
            result.error("busy", "A document picker is already open", null)
            return
        }
        if (maps) pickedMap = null
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .setType("*/*")
            .addCategory(Intent.CATEGORY_OPENABLE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val initial = folder ?: if (maps) File(sharedStorage(), Environment.DIRECTORY_DOWNLOADS).absolutePath else null
            initial?.let(::documentUri)?.let { intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, it) }
        }
        activity.startActivityForResult(intent, PICK_DOCUMENT)
        pickResult = PendingPick(maps, result)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == CREATE_EXPORT) {
            val pending = pendingExport ?: return true
            pendingExport = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                pending.result.success(null)
            } else {
                runExport(pending.result) {
                    try {
                        copyExport(pending.source, uri)
                        val label = displayName(uri) ?: pending.name
                        val path = if (uri.authority == "com.android.externalstorage.documents") {
                            val id = DocumentsContract.getDocumentId(uri)
                            if (id.startsWith("primary:")) File(sharedStorage(), id.substringAfter(':')).absolutePath else label
                        } else {
                            label
                        }
                        mapOf("path" to path, "uri" to uri.toString())
                    } catch (e: Exception) {
                        if (pending.discardOnFailure) discardExport(uri)
                        throw e
                    }
                }
            }
            return true
        }
        if (requestCode != PICK_DOCUMENT) return false
        val pending = pickResult ?: return true
        val result = pending.result
        pickResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        Thread {
            try {
                val name = displayName(uri)
                    ?: uri.lastPathSegment?.substringAfterLast('/') ?: "document"
                if (pending.maps) {
                    val response = mutableMapOf("name" to name, "uri" to uri.toString())
                    readableDocumentPath(uri)?.let { response["originalPath"] = it }
                    activity.runOnUiThread {
                        pickedMap = uri
                        result.success(response)
                    }
                } else {
                    val path = copyToCache(uri, maps = false)
                    activity.runOnUiThread { result.success(mapOf("path" to path, "name" to name)) }
                }
            } catch (e: Exception) {
                activity.runOnUiThread { result.error("read_failed", e.message, null) }
            }
        }.start()
        return true
    }

    private fun copyToCache(uri: Uri, maps: Boolean, maxBytes: Long? = if (maps) null else MAX_IMPORT_BYTES): String {
        // Use the same volume as the installed maps so multi-GB maps can be moved.
        val cache = if (maps) activity.externalCacheDir ?: activity.cacheDir else activity.cacheDir
        val directory = File(cache, if (maps) "map_import" else "landmark_import").apply { mkdirs() }
        val destination = File.createTempFile("document-", ".tmp", directory)
        try {
            val stream = activity.contentResolver.openInputStream(uri)
                ?: throw IOException("Не удалось открыть выбранный файл")
            stream.use { input ->
                destination.outputStream().use { output ->
                    // Reject disguised non-SQLite files before copying a potentially large document.
                    val name = if (maps) displayName(uri) ?: uri.lastPathSegment?.substringAfterLast('/') else null
                    if (name != null && MBTILES_NAME.matches(name)) {
                        val header = ByteArray(SQLITE_HEADER.size)
                        var offset = 0
                        while (offset < header.size) {
                            val count = input.read(header, offset, header.size - offset)
                            if (count <= 0) throw IOException("Выбранный файл не является картой формата MBTiles")
                            offset += count
                        }
                        if (!header.contentEquals(SQLITE_HEADER)) {
                            throw IOException("Выбранный файл не является картой формата MBTiles")
                        }
                        output.write(header)
                    }
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    var total = 0L
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        if (maxBytes != null && total > maxBytes) {
                            throw IOException("Файл превышает ${maxBytes / (1024 * 1024)} МБ")
                        }
                        output.write(buffer, 0, count)
                    }
                }
            }
            return destination.path
        } catch (e: Exception) {
            destination.delete()
            throw e
        }
    }

    @Suppress("DEPRECATION")
    private fun sharedStorage(): File = Environment.getExternalStorageDirectory()

    private fun readableDocumentPath(uri: Uri): String? {
        if (uri.authority != "com.android.externalstorage.documents" || !DocumentsContract.isDocumentUri(activity, uri)) {
            return null
        }
        val id = DocumentsContract.getDocumentId(uri)
        if (!id.startsWith("primary:")) return null
        val root = sharedStorage().canonicalFile
        val file = File(root, id.substringAfter(':')).canonicalFile
        return file.takeIf { it.path.startsWith(root.path + File.separator) && it.canRead() }?.path
    }

    private fun exportLandmarks(source: File, mimeType: String, chooseLocation: Boolean, result: MethodChannel.Result) {
        if (!source.isFile) throw IOException("Файл для экспорта не найден")
        if (chooseLocation) {
            check(pendingExport == null) { "Уже открыто окно сохранения" }
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                .setType(mimeType)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .putExtra(Intent.EXTRA_TITLE, source.name)
            activity.startActivityForResult(intent, CREATE_EXPORT)
            pendingExport = PendingExport(source, source.name, result, false)
        } else {
            runExport(result) { writeWorkspaceExport(source) }
        }
    }

    private fun writeWorkspaceExport(source: File): Map<String, String> {
        val root = activity.externalMediaDirs.firstOrNull()
            ?: throw IOException("Рабочая папка недоступна")
        val directory = File(root, "landmarks/exports")
        if (!directory.mkdirs() && !directory.isDirectory) throw IOException("Не удалось создать папку экспорта")
        val stem = source.nameWithoutExtension
        val extension = source.extension.let { if (it.isEmpty()) "" else ".$it" }
        var index = 0
        var destination: File
        do {
            val suffix = if (index == 0) "" else "_$index"
            destination = File(directory, "$stem$suffix$extension")
            index++
        } while (!destination.createNewFile())
        try {
            source.inputStream().use { input ->
                destination.outputStream().use { output ->
                    input.copyTo(output)
                    output.flush()
                    output.fd.sync()
                }
            }
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.landmark_files", destination)
            return mapOf("path" to destination.absolutePath, "uri" to uri.toString())
        } catch (e: Exception) {
            destination.delete()
            throw e
        }
    }

    private fun publishExport(source: File, filename: String?, mimeType: String, folder: String, result: MethodChannel.Result) {
        if (!source.isFile) throw IOException("Файл для экспорта не найден")
        val name = filename ?: source.name
        require(name.isNotBlank() && name.matches(Regex("[A-Za-z0-9 ._()-]+")) && !name.startsWith("."))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && folder != "maps") {
            runExport(result) { writeDownload(source, name, mimeType, folder) }
        } else {
            check(pendingExport == null)
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                .setType(mimeType)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .putExtra(Intent.EXTRA_TITLE, name)
            activity.startActivityForResult(intent, CREATE_EXPORT)
            pendingExport = PendingExport(source, name, result)
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    @Synchronized
    private fun writeDownload(source: File, filename: String, mimeType: String, folder: String): Map<String, String> {
        val resolver = activity.contentResolver
        val relative = "$MEDIA_DIRECTORY/$folder/"
        val name = uniqueDownloadName(filename, relative)
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relative)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Android не создал файл в папке загрузок")
        try {
            copyExport(source, uri)
            val ready = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            if (resolver.update(uri, ready, null, null) != 1) throw IOException("Android не опубликовал файл")
            val columns = arrayOf(MediaStore.MediaColumns.RELATIVE_PATH, OpenableColumns.DISPLAY_NAME)
            val path = resolver.query(uri, columns, null, null, null)?.use {
                if (!it.moveToFirst()) null else File(File(sharedStorage(), it.getString(0)), it.getString(1)).absolutePath
            } ?: throw IOException("Android не вернул путь сохранённого файла")
            return mapOf("path" to path, "uri" to uri.toString())
        } catch (e: Exception) {
            discardExport(uri)
            throw e
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun uniqueDownloadName(filename: String, relative: String): String {
        val names = mutableSetOf<String>()
        activity.contentResolver.query(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            "${MediaStore.MediaColumns.RELATIVE_PATH} = ?",
            arrayOf(relative),
            null,
        )?.use { cursor ->
            while (cursor.moveToNext()) cursor.getString(0)?.lowercase()?.let { names.add(it) }
        }
        val folder = File(sharedStorage(), relative)
        val source = File(filename)
        var name = filename
        var index = 1
        while (name.lowercase() in names || File(folder, name).exists()) {
            name = "${source.nameWithoutExtension}_${index++}.${source.extension}"
        }
        return name
    }

    private fun copyExport(source: File, uri: Uri) {
        val output = activity.contentResolver.openOutputStream(uri, "w")
            ?: throw IOException("Не удалось записать файл")
        output.use { destination ->
            source.inputStream().use { it.copyTo(destination) }
            destination.flush()
        }
    }

    private fun discardExport(uri: Uri) {
        runCatching { activity.contentResolver.delete(uri, null, null) }
    }

    private fun displayName(uri: Uri): String? =
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }

    private fun runExport(result: MethodChannel.Result, write: () -> Map<String, String>) {
        Thread {
            try {
                val saved = write()
                activity.runOnUiThread { result.success(saved) }
            } catch (e: Exception) {
                activity.runOnUiThread { result.error("write_failed", e.message, null) }
            }
        }.start()
    }

    private fun openWaypointPhoto(bytes: ByteArray, result: MethodChannel.Result) {
        Thread {
            try {
                val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
                val mimeType = options.outMimeType ?: throw IOException("Не удалось открыть изображение")
                val extension = when (mimeType) {
                    "image/jpeg" -> ".jpg"
                    "image/png" -> ".png"
                    "image/webp" -> ".webp"
                    "image/gif" -> ".gif"
                    "image/bmp", "image/x-ms-bmp" -> ".bmp"
                    "image/heif", "image/heic" -> ".heic"
                    "image/avif" -> ".avif"
                    else -> throw IOException("Не удалось открыть изображение")
                }
                val directory = File(activity.cacheDir, "waypoint_view").apply { mkdirs() }
                val expiresBefore = System.currentTimeMillis() - 24L * 60 * 60 * 1000
                directory.listFiles()?.filter { it.lastModified() < expiresBefore }?.forEach { it.delete() }
                val photo = File.createTempFile("photo_", extension, directory)
                try {
                    photo.writeBytes(bytes)
                } catch (e: IOException) {
                    photo.delete()
                    throw e
                }
                activity.runOnUiThread {
                    try {
                        launchFile(photo.absolutePath, mimeType, false, null, null, true)
                        result.success(null)
                    } catch (e: Exception) {
                        photo.delete()
                        result.error("open_photo", e.message, null)
                    }
                }
            } catch (e: Exception) {
                activity.runOnUiThread { result.error("open_photo", e.message, null) }
            }
        }.start()
    }

    private fun launchFile(path: String, mimeType: String, share: Boolean, message: String?, contentUri: String?, chooser: Boolean) {
        val file = File(path)
        val uri = if (contentUri != null) {
            Uri.parse(contentUri).also { require(it.scheme == "content") }
        } else {
            if (!file.isFile) throw IOException("Файл не найден")
            FileProvider.getUriForFile(activity, "${activity.packageName}.landmark_files", file)
        }
        val intent = if (share) {
            Intent(Intent.ACTION_SEND).setType(mimeType).putExtra(Intent.EXTRA_STREAM, uri).apply {
                if (message != null) putExtra(Intent.EXTRA_TEXT, message)
            }
        } else {
            Intent(Intent.ACTION_VIEW).setDataAndType(uri, mimeType)
        }
        intent.clipData = ClipData.newRawUri(file.name, uri)
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivity(if (share || chooser) Intent.createChooser(intent, null) else intent)
    }

    companion object {
        private val MBTILES_NAME = Regex("^.+\\.mbtiles(?:\\.[^/\\\\]+)?$", RegexOption.IGNORE_CASE)
        private val SQLITE_HEADER = byteArrayOf(0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66, 0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0)
        private const val PICK_DOCUMENT = 8109
        private const val CREATE_EXPORT = 8110
        private const val MAX_IMPORT_BYTES = 64L * 1024 * 1024
        private val MEDIA_DIRECTORY = "${Environment.DIRECTORY_DOWNLOADS}/SabyrMap/mediafile"
    }
}
