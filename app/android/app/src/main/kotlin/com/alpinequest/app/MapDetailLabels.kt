package com.alpinequest.app

import java.util.WeakHashMap
import org.json.JSONArray
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.Property
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.layers.PropertyValue
import org.maplibre.android.style.layers.SymbolLayer
import org.maplibre.android.style.sources.VectorSource

/** Resizes the names in vector maps by the same display ratio as raster tiles. */
internal class MapDetailLabels {
    private data class LabelLayout(
        val size: PropertyValue<Float>,
        val placement: PropertyValue<String>,
        val minZoom: Float,
        val maxZoom: Float,
    ) {
        constructor(layer: SymbolLayer) : this(layer.textSize, layer.symbolPlacement, layer.minZoom, layer.maxZoom)
    }

    private data class LabelState(val original: LabelLayout, val applied: LabelLayout, val scale: Double)

    private data class StyleSizes(val style: Style, val sizes: MutableMap<String, LabelState> = mutableMapOf())

    private val maps = WeakHashMap<MapLibreMap, StyleSizes>()

    fun apply(map: MapLibreMap, scale: Double) {
        val style = map.style ?: return
        if (!style.isFullyLoaded) return
        val shift = map.tileLodZoomShift.toFloat()
        val sizes = (maps[map]?.takeIf { it.style === style } ?: StyleSizes(style).also { maps[map] = it }).sizes
        val labels = style.layers.filterIsInstance<SymbolLayer>().filter { layer ->
            !layer.textField.isNull && style.getSource(layer.sourceId) is VectorSource
        }
        sizes.keys.retainAll(labels.map { it.id }.toSet())
        for (layer in labels) {
            val current = LabelLayout(layer)
            val previous = sizes[layer.id]?.takeIf { it.applied == current }
            if (previous?.scale == scale || (previous == null && scale == 1.0)) continue
            val original = previous?.original ?: current
            val placement = original.placement
            // Center enlarged names on their lines. The repeated line anchors
            // can skip a short street when the font grows within the same tile.
            val centerOnLine = scale > 1.0 && placement.isValue &&
                placement.value == Property.SYMBOL_PLACEMENT_LINE
            layer.setProperties(
                textSize(original.size, scale),
                if (centerOnLine) PropertyFactory.symbolPlacement(Property.SYMBOL_PLACEMENT_LINE_CENTER) else placement,
            )
            // The renderer checks these bounds at camera zoom. Translate them
            // so labels start and stop at the same effective tile zoom.
            layer.minZoom = original.minZoom - shift
            layer.maxZoom = original.maxZoom - shift
            sizes[layer.id] = LabelState(original, LabelLayout(layer), scale)
        }
    }

    companion object {
        fun textSize(original: PropertyValue<Float>, scale: Double = 1.0): PropertyValue<*> {
            // A getter returns style expressions as Gson arrays. Rebuild the
            // property through the factory so setProperties can pass it to JNI.
            if (original.isExpression) {
                val expression = requireNotNull(original.expression)
                if (scale == 1.0) return PropertyFactory.textSize(expression)
                val json = JSONArray(expression.toString())
                return PropertyFactory.textSize(Expression.raw(scaleExpression(json, scale).toString()))
            }
            if (scale == 1.0) return original
            val size = original.value ?: 16f // MapLibre's default text-size.
            return PropertyFactory.textSize((size * scale).toFloat())
        }

        private fun scaleExpression(expression: JSONArray, scale: Double): JSONArray {
            fun scales(value: Any): Any = if (value is Number) value.toDouble() * scale
                else JSONArray().put("*").put(value).put(scale)

            // MapLibre requires a camera zoom expression to stay at the root of an
            // interpolate/step. Scale the outputs, keeping the original zoom stops.
            val firstOutput = when (expression.optString(0)) {
                "interpolate" -> 4
                "step" -> 2
                "let" -> {
                    val index = expression.length() - 1
                    val result = expression.optJSONArray(index)
                    expression.put(index, if (result == null) scales(expression.get(index)) else scaleExpression(result, scale))
                    return expression
                }
                else -> return scales(expression) as JSONArray
            }
            for (index in firstOutput until expression.length() step 2) {
                expression.put(index, scales(expression.get(index)))
            }
            return expression
        }
    }
}
