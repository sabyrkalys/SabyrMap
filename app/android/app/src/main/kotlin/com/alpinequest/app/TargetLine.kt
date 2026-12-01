package com.alpinequest.app

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.PointF
import android.os.Looper
import android.view.View
import android.widget.FrameLayout
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import java.lang.ref.WeakReference

/** A screen-space target line; the crosshair endpoint remains at the view center. */
class TargetLine(
    color: String = "#C82995",
    private val showDot: Boolean = true,
    prefix: String = "sabyrmap-target",
) {
    private data class Style(
        val color: Int,
        val width: Float = 2.5f,
        val pattern: String = "solid",
        val dash: Float = 8f,
        val gap: Float = 4f,
        val dotRadius: Float = 7f,
    )
    private val defaultStyle = Style(Color.parseColor(color))
    private var style = defaultStyle
    private val overlayTag = "$prefix-screen-overlay"
    private val overlays = mutableListOf<WeakReference<TargetOverlay>>()
    private var geometrySink: ((Map<String, Any?>) -> Unit)? = null

    fun setGeometrySink(sink: ((Map<String, Any?>) -> Unit)?) {
        geometrySink = sink
        forEachOverlay { it.resetGeometry(); it.requestRefresh() }
    }

    fun updateStyle(values: Map<*, *>) {
        fun number(key: String, fallback: Float, low: Float, high: Float): Float {
            val value = (values[key] as? Number)?.toFloat() ?: return fallback
            return if (value.isFinite() && value in low..high) value else fallback
        }
        val parsedColor = try { Color.parseColor(values["color"] as? String ?: "") } catch (_: Exception) { style.color }
        val pattern = (values["pattern"] as? String)?.takeIf { it in setOf("solid", "dashed", "dotted") } ?: style.pattern
        style = Style(parsedColor, number("width_dp", style.width, .5f, 12f), pattern,
            number("dash_dp", style.dash, 1f, 40f), number("gap_dp", style.gap, 1f, 40f),
            number("dot_radius_dp", style.dotRadius, 1f, 24f))
        forEachOverlay { it.applyStyle(style) }
    }

    fun setVisible(visible: Boolean) = forEachOverlay {
        it.showLine = visible
        it.requestRefresh()
    }

    fun setMeasurement(x: Double?, y: Double?) = forEachOverlay {
        it.measurement = if (x != null && y != null) PointF(x.toFloat(), y.toFloat()) else null
        it.requestRefresh()
    }

    fun reset() {
        style = defaultStyle
        forEachOverlay { it.applyStyle(style) }
    }

    private fun forEachOverlay(action: (TargetOverlay) -> Unit) {
        val iterator = overlays.iterator()
        while (iterator.hasNext()) {
            val overlay = iterator.next().get()
            if (overlay == null) iterator.remove() else action(overlay)
        }
    }

    fun set(view: MapView, target: LatLng?, showLine: Boolean = true, showLabel: Boolean = false) {
        view.getMapAsync { map ->
            val existing = view.findViewWithTag<TargetOverlay>(overlayTag)
            val overlay = existing ?: TargetOverlay(view, map, style, showDot) { geometrySink?.invoke(it) }.also {
                it.tag = overlayTag
                overlays.add(WeakReference(it))
                view.addView(it, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
                map.addOnCameraMoveListener { it.requestRefresh() }
                map.addOnCameraIdleListener { it.requestRefresh() }
                view.addOnDidFinishRenderingFrameListener(MapView.OnDidFinishRenderingFrameListener { _, _, _ ->
                    if (it.target != null) it.requestRefresh()
                })
            }
            overlay.target = target
            overlay.showLine = showLine
            overlay.emitGeometry = showDot
            overlay.requestRefresh()
        }
    }

    private class TargetOverlay(
        view: MapView,
        map: MapLibreMap,
        initial: Style,
        private val showDot: Boolean,
        private val onGeometry: (Map<String, Any?>) -> Unit,
    ) : View(view.context) {
        private val mapRef = WeakReference(map)
        private val density = resources.displayMetrics.density
        private var refreshPending = false
        private var style = initial
        private var lastGeometry: Map<String, Any?>? = null
        var measurement: PointF? = null
        var target: LatLng? = null
        var showLine = true
        var emitGeometry = false
        private val casing = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(153, 255, 255, 255)
            this.style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        private val measurePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(0, 137, 123)
            style = Paint.Style.STROKE
            strokeWidth = 2.5f * density
            pathEffect = DashPathEffect(floatArrayOf(8f * density, 5f * density), 0f)
        }
        private val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.FILL }
        private val dotOutline = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(35, 37, 38)
            this.style = Paint.Style.STROKE
            strokeWidth = density
        }

        init {
            isClickable = false
            isFocusable = false
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
            setWillNotDraw(false)
            applyStyle(initial)
        }

        fun resetGeometry() { lastGeometry = null }

        fun applyStyle(next: Style) {
            val patternChanged = next.pattern != style.pattern || next.dash != style.dash ||
                next.gap != style.gap || next.width != style.width
            style = next
            casing.strokeWidth = (next.width + 2) * density
            casing.alpha = 153 * Color.alpha(next.color) / 255
            line.strokeWidth = next.width * density
            line.color = next.color
            dot.color = next.color
            if (patternChanged || line.pathEffect == null) {
                val intervals = when (next.pattern) {
                    "dashed" -> floatArrayOf(next.dash * density, next.gap * density)
                    "dotted" -> floatArrayOf(.01f * density, next.gap * density)
                    else -> null
                }
                val effect = intervals?.let { DashPathEffect(it, 0f) }
                line.pathEffect = effect
                casing.pathEffect = effect
            }
            requestRefresh()
        }

        fun requestRefresh() {
            if (Looper.myLooper() != Looper.getMainLooper()) { post { requestRefresh() }; return }
            if (refreshPending) return
            refreshPending = true
            postOnAnimation {
                refreshPending = false
                emitTargetGeometry()
                invalidate()
            }
        }

        private fun emitTargetGeometry() {
            if (!showDot) return
            val position = target
            val map = mapRef.get()
            val geometry: Map<String, Any?> = if (!emitGeometry || position == null || map == null || width <= 0 || height <= 0) {
                mapOf("visible" to false)
            } else {
                val point = map.projection.toScreenLocation(position)
                val visible = point.x.isFinite() && point.y.isFinite() && point.x >= 0 && point.x < width && point.y >= 0 && point.y < height
                mapOf("visible" to visible, "x" to point.x / density, "y" to point.y / density,
                    "latitude" to position.latitude, "longitude" to position.longitude)
            }
            if (geometry != lastGeometry) {
                lastGeometry = geometry
                onGeometry(geometry)
            }
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            measurement?.let { point ->
                canvas.drawLine(width / 2f, height / 2f, point.x * density, point.y * density, measurePaint)
                canvas.drawCircle(point.x * density, point.y * density, 5f * density, measurePaint)
            }
            val position = target ?: return
            if (!showLine) return
            val map = mapRef.get() ?: return
            val point = map.projection.toScreenLocation(position)
            if (!point.x.isFinite() || !point.y.isFinite()) return
            canvas.drawLine(width / 2f, height / 2f, point.x, point.y, casing)
            canvas.drawLine(width / 2f, height / 2f, point.x, point.y, line)
            if (showDot) {
                val radius = style.dotRadius * density
                canvas.drawCircle(point.x, point.y, radius, dot)
                canvas.drawCircle(point.x, point.y, radius, dotOutline)
            }
        }
    }
}
