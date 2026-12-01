package com.alpinequest.app

import android.graphics.PointF
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import java.lang.ref.WeakReference
import java.util.WeakHashMap
import kotlin.math.abs
import kotlin.math.log2
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/** Applies raw Flutter pointer transforms through MapLibre's Android projection. */
class MapGestureBridge {
    private class State {
        var map = WeakReference<MapLibreMap>(null)
        var lockedCenter: LatLng? = null
        var baseZoom = 0.0
        var baseBearing = 0.0
        var baseTilt = 0.0
    }
    private val states = WeakHashMap<MapView, State>()

    fun attach(view: MapView) {
        if (states.containsKey(view)) return
        val state = State()
        states[view] = state
        view.getMapAsync { map ->
            state.map = WeakReference(map)
            map.uiSettings.setAllVelocityAnimationsEnabled(false)
            map.uiSettings.focalPoint = null
        }
    }

    fun cancelAnimation() {
        for (state in states.values.toList()) state.map.get()?.cancelTransitions()
    }

    fun animateZoomIn() {
        settleZoom { it + 1 }
    }

    fun animateZoomOut() {
        settleZoom { it - 1 }
    }

    fun stepZoom(direction: Int): Boolean {
        return settleZoom { zoom -> if (direction > 0) floor(zoom) + 1 else ceil(zoom) - 1 }
    }

    fun snapZoom() {
        settleZoom { it.roundToInt().toDouble() }
    }

    private fun settleZoom(level: (Double) -> Double): Boolean {
        var found = false
        for (state in states.values.toList()) {
            val map = state.map.get() ?: continue
            found = true
            val current = map.cameraPosition
            val zoom = level(current.zoom).coerceIn(map.minZoomLevel, map.maxZoomLevel)
            if (abs(zoom - current.zoom) < 0.000001) continue
            map.cancelTransitions()
            map.animateCamera(
                CameraUpdateFactory.newCameraPosition(CameraPosition.Builder(current).zoom(zoom).build()),
                200,
            )
        }
        return found
    }

    fun beginCenterLockedGesture() {
        for (state in states.values.toList()) {
            val map = state.map.get() ?: continue
            map.cancelTransitions()
            val center = map.cameraPosition.target
            state.lockedCenter = center?.let { LatLng(it.latitude, it.longitude) }
            state.baseZoom = map.cameraPosition.zoom
            state.baseBearing = map.cameraPosition.bearing
            state.baseTilt = map.cameraPosition.tilt
        }
    }

    fun transform(
        fromX: Double,
        fromY: Double,
        toX: Double,
        toY: Double,
        scale: Double,
        rotation: Double,
        centerLocked: Boolean,
        tiltDelta: Double?,
    ) {
        if (!scale.isFinite() || scale <= 0 || !rotation.isFinite() || tiltDelta?.isFinite() == false) return
        for ((view, state) in states.entries.toList()) {
            val map = state.map.get() ?: continue
            val density = view.resources.displayMetrics.density
            val from = PointF((fromX * density).toFloat(), (fromY * density).toFloat())
            val target = PointF((toX * density).toFloat(), (toY * density).toFloat())
            if (!centerLocked && scale == 1.0 && rotation == 0.0) {
                val center = PointF(view.width / 2f + from.x - target.x, view.height / 2f + from.y - target.y)
                map.moveCamera(CameraUpdateFactory.newLatLng(map.projection.fromScreenLocation(center)))
                continue
            }
            val current = map.cameraPosition
            val zoomBase = if (centerLocked && state.lockedCenter != null) state.baseZoom else current.zoom
            val bearingBase = if (centerLocked && state.lockedCenter != null) state.baseBearing else current.bearing
            val zoom = (zoomBase + log2(scale)).coerceIn(map.minZoomLevel, map.maxZoomLevel)
            val bearing = ((bearingBase - Math.toDegrees(rotation)) % 360 + 360) % 360
            if (centerLocked) {
                val locked = state.lockedCenter ?: current.target
                val tiltBase = if (state.lockedCenter != null) state.baseTilt else current.tilt
                val tilt = tiltDelta?.let { (tiltBase + it).coerceIn(0.0, 60.0) } ?: current.tilt
                val camera = CameraPosition.Builder(current)
                    .target(locked).zoom(zoom).bearing(bearing).tilt(tilt).build()
                map.moveCamera(CameraUpdateFactory.newCameraPosition(camera))
                continue
            }
            val anchor = map.projection.fromScreenLocation(from)
            val camera = CameraPosition.Builder(current).zoom(zoom).bearing(bearing).build()
            map.moveCamera(CameraUpdateFactory.newCameraPosition(camera))
            if (abs(from.x - view.width / 2f) < 0.01f && abs(from.y - view.height / 2f) < 0.01f &&
                abs(target.x - from.x) < 0.01f && abs(target.y - from.y) < 0.01f) continue
            val movedAnchor = map.projection.toScreenLocation(anchor)
            val center = PointF(view.width / 2f + movedAnchor.x - target.x, view.height / 2f + movedAnchor.y - target.y)
            val newCenter = map.projection.fromScreenLocation(center)
            map.moveCamera(CameraUpdateFactory.newLatLng(newCenter))
        }
    }
}
