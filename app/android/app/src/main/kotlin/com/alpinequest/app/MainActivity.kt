package com.alpinequest.app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.graphics.Bitmap
import android.media.AudioManager
import android.os.Build
import android.view.WindowManager
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.view.View
import android.view.KeyEvent
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.round
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapView
import org.maplibre.android.snapshotter.MapSnapshotter

class MainActivity : FlutterActivity() {
    private val copyFeedback = CopyFeedback(this)
    private val mapDetailLabels = MapDetailLabels()
    private val mapDetailRoadLabels = MapDetailRoadLabels()
    private val tileCacheThread = Executors.newSingleThreadExecutor()
    private val mapNameSearchThread = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var screenLockChannel: MethodChannel? = null
    private var volumeKeyHeld = false
    private var volumeLongPressHandled = false
    private val toggleScreenLock = Runnable {
        if (volumeKeyHeld) {
            volumeLongPressHandled = true
            screenLockChannel?.invokeMethod("toggle", null)
        }
    }

    private fun zoomOrAdjustVolume(direction: Int) {
        fun adjustVolume() {
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            audio.adjustSuggestedStreamVolume(
                if (direction > 0) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER,
                AudioManager.USE_DEFAULT_STREAM_TYPE,
                AudioManager.FLAG_SHOW_UI,
            )
        }
        val channel = screenLockChannel
        if (channel == null) {
            adjustVolume()
            return
        }
        channel.invokeMethod("zoom", direction, object : MethodChannel.Result {
            override fun success(result: Any?) { if (result != true) adjustVolume() }
            override fun error(code: String, message: String?, details: Any?) { adjustVolume() }
            override fun notImplemented() { adjustVolume() }
        })
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP) {
            if (event.action == KeyEvent.ACTION_DOWN) zoomOrAdjustVolume(1)
            return true
        }
        if (event.keyCode != KeyEvent.KEYCODE_VOLUME_DOWN) return super.dispatchKeyEvent(event)
        when (event.action) {
            KeyEvent.ACTION_DOWN -> if (event.repeatCount == 0 && !volumeKeyHeld) {
                volumeKeyHeld = true
                volumeLongPressHandled = false
                mainHandler.postDelayed(toggleScreenLock, 700)
            }
            KeyEvent.ACTION_UP -> {
                mainHandler.removeCallbacks(toggleScreenLock)
                if (volumeKeyHeld && !volumeLongPressHandled && !event.isCanceled) {
                    zoomOrAdjustVolume(-1)
                }
                volumeKeyHeld = false
                volumeLongPressHandled = false
            }
        }
        return true
    }

    override fun onPause() {
        mainHandler.removeCallbacks(toggleScreenLock)
        volumeKeyHeld = false
        volumeLongPressHandled = false
        super.onPause()
    }

    private val waypointMedia = WaypointMedia(this)
    private val landmarkDocuments = LandmarkDocuments(this)
    private val apexSyncFolders = ApexSyncFolders(this)
    private val apexWorkspaceService = ApexWorkspaceService(this)

    override fun onStop() {
        waypointMedia.stopInAppMedia()
        super.onStop()
    }

    override fun onDestroy() {
        copyFeedback.dispose()
        apexWorkspaceService.dispose()
        waypointMedia.dispose()
        mapNameSearchThread.shutdown()
        super.onDestroy()
    }

    @Deprecated("Used by the system camera intent")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        // Apex approval is verified via SSO exchange, not via an Android result.
        if (requestCode == APEX_APPROVAL_REQUEST) return
        if (!waypointMedia.onActivityResult(requestCode, resultCode) &&
            !landmarkDocuments.onActivityResult(requestCode, resultCode, data) &&
            !apexSyncFolders.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (!waypointMedia.onPermissionsResult(requestCode, grantResults)) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    private val targetLine = TargetLine()
    private val mapGestureBridge = MapGestureBridge()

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
        copyFeedback.register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/external_links").setMethodCallHandler { call, result ->
            val uri = (call.arguments as? String)?.let { Uri.parse(it) }
            if (call.method != "open") {
                result.notImplemented()
            } else if (uri?.scheme != "https" || uri.host.isNullOrEmpty()) {
                result.error("invalid_uri", "Expected an HTTPS link", null)
            } else {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(null)
                } catch (_: android.content.ActivityNotFoundException) {
                    result.error("browser_unavailable", "No browser available", null)
                }
            }
        }
        apexSyncFolders.bind(flutterEngine.dartExecutor.binaryMessenger)
        apexWorkspaceService.bind(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/apex_sso").setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    val uri = (call.arguments as? String)?.let { Uri.parse(it) }
                    if (uri?.scheme != "apex-auth") {
                        result.error("invalid_uri", "Неверная ссылка Apex", null)
                    } else {
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(
                                Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE),
                                APEX_APPROVAL_REQUEST,
                            )
                            result.success(null)
                        } catch (e: android.content.ActivityNotFoundException) {
                            result.error("apex_unavailable", "Приложение Apex не найдено", null)
                        }
                    }
                }
                "finishApproval" -> {
                    finishActivity(APEX_APPROVAL_REQUEST)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        waypointMedia.bind(flutterEngine.dartExecutor.binaryMessenger)
        landmarkDocuments.bind(flutterEngine.dartExecutor.binaryMessenger)
        screenLockChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/screen_lock")
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/lock_screen").setMethodCallHandler { call, result ->
            if (call.method != "setShowWhenLocked") {
                result.notImplemented()
            } else {
                val enabled = call.arguments as? Boolean
                if (enabled == null) {
                    result.error("bad_args", "Expected a boolean", null)
                } else {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                        setShowWhenLocked(enabled)
                    } else {
                        @Suppress("DEPRECATION")
                        if (enabled) window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED)
                    }
                    result.success(null)
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/screen_awake").setMethodCallHandler { call, result ->
            if (call.method != "setKeepScreenOn") {
                result.notImplemented()
            } else {
                val enabled = call.arguments as? Boolean
                if (enabled == null) {
                    result.error("bad_args", "Expected a boolean", null)
                } else {
                    if (enabled) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
            }
        }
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
        val mapNames = MapNameSearch(File(cacheDir, "map-name-search"), tileCache)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/map_name_search")
            .setMethodCallHandler { call, result ->
                if (call.method != "find") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val sources = call.argument<List<Map<*, *>>>("sources")
                val query = call.argument<String>("query")
                val lat = call.argument<Double>("lat")
                val lon = call.argument<Double>("lon")
                if (sources == null || query == null || query.length > 200 ||
                    lat == null || lat !in -90.0..90.0 || lon == null || lon !in -180.0..180.0
                ) {
                    result.error("bad_args", "Invalid map name search", null)
                    return@setMethodCallHandler
                }
                mapNameSearchThread.execute {
                    val outcome = runCatching { mapNames.find(sources, query, lat, lon) }
                    runOnUiThread {
                        outcome.fold({ result.success(it) }, { result.error("map_name_search_failed", null, null) })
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
                    Result.success(SeedFiles.install(applicationContext, call.argument<Boolean>("workspace") == true))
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
            if (call.method != "info" && call.method != "inspectRaster" && call.method != "validateIntegrity") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (path == null) {
                result.error("bad_args", "path is required", null)
                return@setMethodCallHandler
            }
            tileCacheThread.execute {
                val outcome = try {
                    if (call.method == "validateIntegrity") {
                        Result.success(MbtilesInfo.isDatabaseConsistent(path))
                    } else {
                        Result.success(MbtilesInfo.read(path, rasterOnly = call.method == "inspectRaster"))
                    }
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/target_line").setMethodCallHandler { call, result ->
            when (call.method) {
                "updateStyle" -> {
                    val style = call.arguments as? Map<*, *>
                    if (style == null) result.error("invalid_style", "Expected a style map", null)
                    else { targetLine.updateStyle(style); result.success(null) }
                }
                "setVisible" -> {
                    val visible = call.arguments as? Boolean
                    if (visible == null) result.error("invalid_visibility", "Expected a boolean", null)
                    else { targetLine.setVisible(visible); result.success(null) }
                }
                "reset" -> { targetLine.reset(); result.success(null) }
                else -> result.notImplemented()
            }
        }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "app/target_line/geometry").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    targetLine.setGeometrySink { events.success(it) }
                }
                override fun onCancel(arguments: Any?) { targetLine.setGeometrySink(null) }
            },
        )

        // maplibre_gl has no Dart API for the prefetch zoom delta: find the
        // MapViews it created and set it on each map.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabyrmap/map").setMethodCallHandler { call, result ->
            when (call.method) {
                "getMagneticField" -> {
                    val lat = call.argument<Number>("latitude")?.toDouble()
                    val lon = call.argument<Number>("longitude")?.toDouble()
                    val altitude = call.argument<Number>("altitude")?.toFloat() ?: 0f
                    val time = call.argument<Number>("time")?.toLong() ?: System.currentTimeMillis()
                    if (lat == null || lon == null || !lat.isFinite() || !lon.isFinite() ||
                        lat !in -90.0..90.0 || lon !in -180.0..180.0 || !altitude.isFinite()) {
                        result.error("invalid_location", "Expected a valid geographic point", null)
                    } else {
                        val field = android.hardware.GeomagneticField(lat.toFloat(), lon.toFloat(), altitude, time)
                        result.success(mapOf("declination" to field.declination.toDouble(),
                            "strength" to field.fieldStrength.toDouble()))
                    }
                }
                "setPrefetchZoomDelta" -> {
                    val delta = call.argument<Int>("delta") ?: 4
                    val maps = mapViews(flutterEngine)
                    maps.forEach { view -> view.getMapAsync { map -> map.prefetchZoomDelta = delta } }
                    result.success(maps.size)
                }
                "setMapDetailLevel" -> {
                    val shift = call.argument<Double>("shift")
                    if (shift == null || !shift.isFinite()) {
                        result.error("invalid_detail_level", "Expected a finite LOD shift", null)
                        return@setMethodCallHandler
                    }
                    val resize = call.argument<Boolean>("resize") ?: false
                    val maps = mapViews(flutterEngine)
                    maps.forEach { view ->
                        view.getMapAsync { map ->
                            val previousShift = map.tileLodZoomShift
                            if (previousShift != shift) {
                                map.setTileLodZoomShift(shift)
                                if (resize) {
                                    map.cancelTransitions()
                                    val current = map.cameraPosition
                                    val tileZoom = current.zoom + previousShift
                                    val rounded = round(tileZoom)
                                    // Vector tiles use floor(), so rounding just below a boundary
                                    // can remove names from an otherwise identical map view.
                                    val stableTileZoom = if (abs(tileZoom - rounded) < 1e-7) rounded + 1e-7 else tileZoom
                                    val zoom = (stableTileZoom - shift).coerceIn(map.minZoomLevel, map.maxZoomLevel)
                                    val camera = CameraPosition.Builder(current).zoom(zoom).build()
                                    map.moveCamera(CameraUpdateFactory.newCameraPosition(camera))
                                }
                            }
                            val scale = 2.0.pow(-shift)
                            mapDetailLabels.apply(map, scale)
                            mapDetailRoadLabels.apply(view, map, scale)
                        }
                    }
                    result.success(maps.size)
                }
                "configureMapGestures" -> {
                    val maps = mapViews(flutterEngine)
                    maps.forEach { view -> mapGestureBridge.attach(view) }
                    result.success(maps.size)
                }
                "cancelMapGestureAnimation" -> {
                    mapGestureBridge.cancelAnimation()
                    result.success(null)
                }
                "animateMapZoomIn" -> {
                    mapGestureBridge.animateZoomIn()
                    result.success(null)
                }
                "animateMapZoomOut" -> {
                    mapGestureBridge.animateZoomOut()
                    result.success(null)
                }
                "stepMapZoom" -> {
                    val direction = call.arguments as? Int
                    result.success(direction != null && direction != 0 && mapGestureBridge.stepZoom(direction))
                }
                "snapMapZoom" -> {
                    mapGestureBridge.snapZoom()
                    result.success(null)
                }
                "beginCenterLockedGesture" -> {
                    mapGestureBridge.beginCenterLockedGesture()
                    result.success(null)
                }
                "transformMapGesture" -> {
                    val fromX = call.argument<Double>("fromX")
                    val fromY = call.argument<Double>("fromY")
                    val toX = call.argument<Double>("toX")
                    val toY = call.argument<Double>("toY")
                    val scale = call.argument<Double>("scale")
                    val rotation = call.argument<Double>("rotation")
                    if (fromX != null && fromY != null && toX != null && toY != null && scale != null && rotation != null) {
                        val centerLocked = call.argument<Boolean>("centerLocked") ?: false
                        val tiltDelta = call.argument<Double>("tiltDelta")
                        mapGestureBridge.transform(fromX, fromY, toX, toY, scale, rotation, centerLocked, tiltDelta)
                    }
                    result.success(null)
                }
                // «Задать цель»: lat/lng of the target, or none to remove it.
                "setTarget" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    val target = if (lat != null && lng != null) LatLng(lat, lng) else null
                    val maps = mapViews(flutterEngine)
                    val showLine = call.argument<Boolean>("showLine") ?: true
                    val showLabel = call.argument<Boolean>("showLabel") ?: false
                    maps.forEach { view -> targetLine.set(view, target, showLine, showLabel) }
                    result.success(maps.size)
                }
                "setMeasurement" -> {
                    val x = call.argument<Double>("x")
                    val y = call.argument<Double>("y")
                    targetLine.setMeasurement(x, y)
                    result.success(null)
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
        private const val APEX_APPROVAL_REQUEST = 8113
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
