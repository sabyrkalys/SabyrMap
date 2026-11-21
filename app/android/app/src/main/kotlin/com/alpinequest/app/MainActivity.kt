package com.alpinequest.app

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.view.View
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapView
import org.maplibre.android.snapshotter.MapSnapshotter

class MainActivity : FlutterActivity() {
    private val tileCacheThread = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val targetLine = TargetLine()

    // Рисуемый маршрут, путь, область: отрезок от последней точки до прицела.
    private val drawingLeg = TargetLine(color = "#212121", showDot = false, prefix = "sabyrmap-drawing-leg")

    // Snapshots in flight: held so they aren't collected before they answer,
    // and so a timeout and a late result don't both reply.
    private val snapshotters = mutableSetOf<MapSnapshotter>()

    // The new workspace is not active while an exclusive copy is in progress.
    // Never delete a partial file here: another process may have replaced it.
    private fun copyWorkspaceFileExclusive(sourcePath: String, destinationPath: String) {
        val root = externalMediaDirs.firstOrNull()?.canonicalFile
            ?: throw java.io.IOException("Application media directory is unavailable")
        val destination = java.io.File(destinationPath)
        val parent = destination.parentFile?.canonicalFile
            ?: throw java.io.IOException("Invalid destination")
        if (parent != root && !parent.path.startsWith(root.path + java.io.File.separator)) {
            throw java.io.IOException("Destination is outside the workspace")
        }
        if (!parent.isDirectory || destination.name == "." || destination.name == "..") {
            throw java.io.IOException("Invalid destination directory")
        }
        val input = java.io.FileInputStream(sourcePath)
        input.use {
            val fd = android.system.Os.open(
                java.io.File(parent, destination.name).path,
                android.system.OsConstants.O_WRONLY or android.system.OsConstants.O_CREAT or
                    android.system.OsConstants.O_EXCL or android.system.OsConstants.O_NOFOLLOW,
                384,
            )
            java.io.FileOutputStream(fd).use { output ->
                input.copyTo(output)
                output.flush()
                output.fd.sync()
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Free and total space of a volume (ServerRegionService, «Онлайн-карты»; PlatformStorageInfo).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/storage").setMethodCallHandler { call, result ->
            when (call.method) {
                "externalMediaRoot" -> {
                    val root = externalMediaDirs.firstOrNull()
                    if (root == null || (!root.isDirectory && !root.mkdirs())) {
                        result.error("media_unavailable", "Application media directory is unavailable", null)
                    } else {
                        result.success(root.absolutePath)
                    }
                }
                "copyExclusive" -> {
                    val source = call.argument<String>("source")
                    val destination = call.argument<String>("destination")
                    if (source == null || destination == null) {
                        result.error("bad_args", "source and destination are required", null)
                    } else {
                        Thread {
                            try {
                                copyWorkspaceFileExclusive(source, destination)
                                runOnUiThread { result.success(null) }
                            } catch (e: android.system.ErrnoException) {
                                val code = if (e.errno == android.system.OsConstants.EEXIST) "file_exists" else "copy_failed"
                                runOnUiThread { result.error(code, e.message, null) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("copy_failed", e.message, null) }
                            }
                        }.start()
                    }
                }
                "freeBytes", "totalBytes" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("bad_args", "path is required", null)
                    } else {
                        try {
                            val stat = StatFs(path)
                            result.success(if (call.method == "freeBytes") stat.availableBytes else stat.totalBytes)
                        } catch (e: IllegalArgumentException) {
                            result.error("stat_failed", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Per-map size of MapLibre's tile cache (TileCacheStats in Dart) and
        // clearing a map's tiles, off the main thread.
        val tileCache = TileCacheDb(File(filesDir, "mbgl-offline.db"))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/tile_cache").setMethodCallHandler { call, result ->
            val work: (() -> Any?)? = when (call.method) {
                "bytesByTemplate" -> { { tileCache.bytesByTemplate() } }
                "resource" -> call.argument<String>("url")?.let { url -> { tileCache.resource(url) } }
                "deleteTemplates" -> call.argument<List<String>>("templates")?.let { t -> { tileCache.deleteTemplates(t) } }
                else -> null
            }
            if (work == null) {
                when (call.method) {
                    "resource" -> result.error("bad_args", "url is required", null)
                    "deleteTemplates" -> result.error("bad_args", "templates are required", null)
                    else -> result.notImplemented()
                }
                return@setMethodCallHandler
            }
            tileCacheThread.execute {
                val outcome = try {
                    Result.success(work())
                } catch (e: Exception) {
                    if (TileCacheDb.isFailure(e)) Result.failure(e) else throw e
                }
                runOnUiThread {
                    outcome.fold({ result.success(it) }, { result.error("tile_cache_failed", it.message, null) })
                }
            }
        }
        // Map symbols and orthophotos shipped in the APK, put into mediafile
        // before the app first reads it (installSeedFiles in Dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/seed").setMethodCallHandler { call, result ->
            if (call.method != "install") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            tileCacheThread.execute {
                val outcome = try {
                    Result.success(SeedFiles.install(applicationContext))
                } catch (e: Exception) {
                    Result.failure(e)
                }
                runOnUiThread {
                    outcome.fold({ result.success(it) }, { result.error("seed_failed", it.message, null) })
                }
            }
        }
        // Tile range and zooms of a local .mbtiles (orthophotos in Dart:
        // only the files around the screen are put on the map).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/mbtiles").setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            if (call.method != "info" || path == null) {
                if (call.method == "info") result.error("bad_args", "path is required", null) else result.notImplemented()
                return@setMethodCallHandler
            }
            tileCacheThread.execute {
                val outcome = try {
                    Result.success(MbtilesInfo.read(path))
                } catch (e: Exception) {
                    Result.failure(e)
                }
                runOnUiThread {
                    outcome.fold({ result.success(it) }, { result.error("mbtiles_failed", it.message, null) })
                }
            }
        }
        // A map's style drawn off screen into a JPEG (map previews in
        // «Доступные карты», MapPreviews in Dart). Tiles come through
        // MapLibre's own cache, so a cached area renders offline too.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/map_preview").setMethodCallHandler { call, result ->
            if (call.method != "snapshot") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val style = call.argument<String>("style")
            val lat = call.argument<Double>("lat")
            val lng = call.argument<Double>("lng")
            val zoom = call.argument<Double>("zoom")
            val width = call.argument<Int>("width")
            val height = call.argument<Int>("height")
            if (style == null || lat == null || lng == null || zoom == null || width == null || height == null) {
                result.error("bad_args", "style, lat, lng, zoom, width and height are required", null)
                return@setMethodCallHandler
            }
            MapLibre.getInstance(applicationContext)
            val options = MapSnapshotter.Options(width, height)
                .withPixelRatio(minOf(resources.displayMetrics.density, 2f))
                .withCameraPosition(CameraPosition.Builder().target(LatLng(lat, lng)).zoom(zoom).build())
                .withLogo(false)
                .withAttribution(false)
            if (style.trimStart().startsWith("{")) options.withStyleJson(style) else options.withStyle(style)
            val snapshotter = MapSnapshotter(applicationContext, options)
            snapshotters.add(snapshotter)
            mainHandler.postDelayed({
                if (snapshotters.remove(snapshotter)) {
                    snapshotter.cancel()
                    result.error("timeout", "the map did not load in time", null)
                }
            }, SNAPSHOT_TIMEOUT_MS)
            snapshotter.start({ snapshot ->
                if (!snapshotters.remove(snapshotter)) return@start
                val bitmap = snapshot.bitmap
                tileCacheThread.execute {
                    val out = ByteArrayOutputStream()
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
                    runOnUiThread { result.success(out.toByteArray()) }
                }
            }, { error ->
                if (snapshotters.remove(snapshotter)) result.error("snapshot_failed", error, null)
            })
        }
        // maplibre_gl has no Dart API for the prefetch zoom delta: find the
        // MapViews it created and set it on each map.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/map").setMethodCallHandler { call, result ->
            when (call.method) {
                "setPrefetchZoomDelta" -> {
                    val delta = call.argument<Int>("delta") ?: 4
                    val maps = mapViews(flutterEngine)
                    maps.forEach { view -> view.getMapAsync { map -> map.prefetchZoomDelta = delta } }
                    result.success(maps.size)
                }
                // «Задать цель»: lat/lng of the target, or none to remove it.
                "setTarget" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    val target = if (lat != null && lng != null) LatLng(lat, lng) else null
                    val maps = mapViews(flutterEngine)
                    maps.forEach { view -> targetLine.set(view, target) }
                    result.success(maps.size)
                }
                "setDrawingLeg" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    val from = if (lat != null && lng != null) LatLng(lat, lng) else null
                    val maps = mapViews(flutterEngine)
                    maps.forEach { view -> drawingLeg.set(view, from) }
                    result.success(maps.size)
                }
                else -> result.notImplemented()
            }
        }
    }

    companion object {
        private const val SNAPSHOT_TIMEOUT_MS = 30_000L
        private const val MAX_PLATFORM_VIEW_ID = 1024
    }

    /**
     * The MapViews maplibre_gl created. They are Flutter platform views and
     * usually sit in a virtual display rather than in this window, so they
     * are looked up through the engine (view ids are small and increasing).
     */
    private fun mapViews(engine: FlutterEngine): List<MapView> {
        val maps = mutableListOf<MapView>()
        collectMapViews(window.decorView, maps)
        val platformViews = engine.platformViewsControllerDelegator
        for (id in 0 until MAX_PLATFORM_VIEW_ID) {
            platformViews.getPlatformViewById(id)?.let { collectMapViews(it, maps) }
        }
        return maps.distinct()
    }

    private fun collectMapViews(view: View, into: MutableList<MapView>) {
        if (view is MapView) into.add(view)
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) collectMapViews(view.getChildAt(i), into)
        }
    }
}
