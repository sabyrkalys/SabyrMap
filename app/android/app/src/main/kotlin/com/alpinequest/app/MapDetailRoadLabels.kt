package com.alpinequest.app

import android.graphics.PointF
import android.graphics.RectF
import java.util.WeakHashMap
import kotlin.math.hypot
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.Property
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.layers.SymbolLayer
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.android.style.sources.VectorSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.FeatureCollection
import org.maplibre.geojson.LineString
import org.maplibre.geojson.MultiLineString
import org.maplibre.geojson.Point

/** Supplies a label on the visible part of a road when its enlarged line label cannot be placed. */
internal class MapDetailRoadLabels {
    private data class State(var scale: Double = 1.0, var style: Style? = null, var data: String? = null)
    private data class Anchor(val point: PointF, val length: Double)

    private val views = WeakHashMap<MapView, State>()

    fun apply(view: MapView, map: MapLibreMap, scale: Double) {
        val state = views.getOrPut(view) {
            State().also { saved ->
                view.addOnDidBecomeIdleListener { update(view, map, saved) }
            }
        }
        state.scale = scale
        update(view, map, state, refreshStyle = true)
    }

    private fun update(view: MapView, map: MapLibreMap, state: State, refreshStyle: Boolean = false) {
        val style = map.style ?: return
        if (!style.isFullyLoaded) return
        if (state.style !== style) {
            state.style = style
            state.data = null
        }
        val cameraZoom = map.cameraPosition.zoom
        val labels = style.layers.filterIsInstance<SymbolLayer>().filter {
            it.sourceLayer == ROAD_NAMES && it.visibility.value != Property.NONE &&
                cameraZoom >= it.minZoom && cameraZoom < it.maxZoom
        }
        val first = labels.firstOrNull()
        if (state.scale <= 1.0 || first == null || view.width == 0 || view.height == 0) {
            if (style.getLayer(LAYER) != null) style.removeLayer(LAYER)
            if (style.getSource(SOURCE) != null) style.removeSource(SOURCE)
            state.data = null
            return
        }
        val screen = RectF(0f, 0f, view.width.toFloat(), view.height.toFloat())
        val rendered = map.queryRenderedFeatures(screen, *labels.map { it.id }.toTypedArray())
            .mapNotNull(::name).toSet()
        val visible = RectF(screen).apply { inset(view.width * 0.14f, view.height * 0.12f) }
        val anchors = sortedMapOf<String, Anchor>()
        for (sourceId in labels.map { it.sourceId }.distinct()) {
            val source = style.getSource(sourceId) as? VectorSource ?: continue
            for (feature in source.querySourceFeatures(arrayOf(ROAD_NAMES), null)) {
                val name = name(feature) ?: continue
                if (name in rendered) continue
                val lines = when (val geometry = feature.geometry()) {
                    is LineString -> listOf(geometry.coordinates())
                    is MultiLineString -> geometry.coordinates()
                    else -> continue
                }
                for (line in lines) {
                    val projected = line.map { map.projection.toScreenLocation(LatLng(it.latitude(), it.longitude())) }
                    for ((a, b) in projected.zipWithNext()) {
                        val anchor = visibleAnchor(a, b, visible) ?: continue
                        if (anchor.length > (anchors[name]?.length ?: 0.0)) anchors[name] = anchor
                    }
                }
            }
        }

        val points = anchors.map { (name, anchor) ->
            val coordinate = map.projection.fromScreenLocation(anchor.point)
            Feature.fromGeometry(Point.fromLngLat(coordinate.longitude, coordinate.latitude)).apply {
                addStringProperty("name", name)
                addNumberProperty("priority", -anchor.length)
            }
        }
        val data = FeatureCollection.fromFeatures(points).toJson()
        val source = style.getSource(SOURCE) as? GeoJsonSource ?: GeoJsonSource(SOURCE).also(style::addSource)
        if (data != state.data) {
            state.data = data
            source.setGeoJson(data)
        }
        val existing = style.getLayer(LAYER) as? SymbolLayer
        if (existing == null || refreshStyle) {
            val layer = existing ?: SymbolLayer(LAYER, SOURCE)
            val font = first.textFont
            layer.setProperties(
                PropertyFactory.textField(Expression.get("name")),
                MapDetailLabels.textSize(first.textSize),
                if (font.isExpression) PropertyFactory.textFont(requireNotNull(font.expression)) else font,
                PropertyFactory.textColor(first.textColor.value ?: "#ffffff"),
                PropertyFactory.textHaloColor(first.textHaloColor.value ?: "rgba(0,0,0,0.75)"),
                PropertyFactory.textHaloWidth(first.textHaloWidth.value ?: 1.4f),
                PropertyFactory.textOpacity(if (first.textOpacity.isValue) first.textOpacity.value ?: 1f else 1f),
                PropertyFactory.symbolSortKey(Expression.get("priority")),
            )
            if (existing == null) style.addLayerAbove(layer, first.id)
        }
    }

    private fun name(feature: Feature): String? =
        sequenceOf("name:ru", "name").mapNotNull { key ->
            feature.getProperty(key)?.takeIf { it.isJsonPrimitive }?.asString?.takeIf { it.isNotBlank() }
        }.firstOrNull()

    private fun visibleAnchor(a: PointF, b: PointF, bounds: RectF): Anchor? {
        val dx = (b.x - a.x).toDouble()
        val dy = (b.y - a.y).toDouble()
        var start = 0.0
        var end = 1.0
        fun clip(origin: Float, direction: Double, lower: Float, upper: Float): Boolean {
            if (direction == 0.0) return origin in lower..upper
            val first = (lower - origin) / direction
            val last = (upper - origin) / direction
            start = maxOf(start, minOf(first, last))
            end = minOf(end, maxOf(first, last))
            return start < end
        }
        if (!clip(a.x, dx, bounds.left, bounds.right) || !clip(a.y, dy, bounds.top, bounds.bottom)) return null
        val middle = (start + end) / 2
        val length = hypot(dx, dy) * (end - start)
        return Anchor(PointF((a.x + middle * dx).toFloat(), (a.y + middle * dy).toFloat()), length)
    }

    private companion object {
        const val ROAD_NAMES = "transportation_name"
        const val SOURCE = "sabyr-detail-road-names"
        const val LAYER = "sabyr-detail-road-names-labels"
    }
}
