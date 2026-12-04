package com.alpinequest.app

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.GZIPInputStream
import java.util.zip.InflaterInputStream
import kotlin.math.atan
import kotlin.math.sinh

internal data class MapName(
    val label: String,
    val names: List<String>,
    val street: Boolean,
    val settlement: Boolean,
    val lat: Double,
    val lon: Double,
)

/** Reads the OpenMapTiles name layers as defined by the Mapbox Vector Tile schema. */
internal object VectorTileNames {
    const val maxTileBytes = 1_500_000
    private const val maxDecodedBytes = 8_000_000

    fun read(bytes: ByteArray, z: Int, x: Int, y: Int, compressed: Boolean): List<MapName> {
        if (bytes.size > maxTileBytes || z !in 0..24 || x !in 0 until (1 shl z) || y !in 0 until (1 shl z)) return emptyList()
        val data = try {
            decode(bytes, compressed)
        } catch (_: java.io.IOException) {
            return emptyList()
        }
        return try {
            buildList {
                Proto(data).fields { tag, reader ->
                    if (tag == 26) addAll(layer(reader.message(), z, x, y)) else reader.skip(tag)
                }
            }
        } catch (_: IllegalArgumentException) {
            emptyList()
        }
    }

    private fun decode(bytes: ByteArray, compressed: Boolean): ByteArray {
        require(bytes.size <= maxTileBytes)
        val gzipped = bytes.size > 2 && bytes[0] == 31.toByte() && bytes[1] == 139.toByte()
        if (!gzipped && !compressed) return bytes
        val input = ByteArrayInputStream(bytes)
        val stream = if (gzipped) GZIPInputStream(input) else InflaterInputStream(input)
        return stream.use {
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val n = it.read(buffer)
                if (n < 0) break
                if (out.size() + n > maxDecodedBytes) throw java.io.IOException("Vector tile too large")
                out.write(buffer, 0, n)
            }
            out.toByteArray()
        }
    }

    private fun layer(reader: Proto, z: Int, x: Int, y: Int): List<MapName> {
        var name = ""
        var extent = 4096
        val features = mutableListOf<Proto>()
        val keys = mutableListOf<String>()
        val values = mutableListOf<String?>()
        reader.fields { tag, field ->
            when (tag) {
                10 -> {
                    name = field.string()
                }
                18 -> features += field.message()
                26 -> keys += field.string()
                34 -> {
                    var text: String? = null
                    field.message().fields { valueTag, value ->
                        if (valueTag == 10) text = value.string() else value.skip(valueTag)
                    }
                    values += text
                }
                40 -> extent = field.uint()
                else -> field.skip(tag)
            }
        }
        if (extent <= 0 || keys.none(::nameKey)) return emptyList()
        return features.mapNotNull { feature(it, name, keys, values, extent, z, x, y) }
    }

    private fun feature(
        reader: Proto, layer: String, keys: List<String>, values: List<String?>, extent: Int,
        z: Int, x: Int, y: Int,
    ): MapName? {
        val tags = mutableListOf<Int>()
        var geometry: Proto? = null
        reader.fields { tag, field ->
            when (tag) {
                18 -> field.message().ints(tags)
                16 -> tags += field.uint()
                34 -> geometry = field.message()
                else -> field.skip(tag)
            }
        }
        var label: String? = null
        var russian: String? = null
        val names = linkedSetOf<String>()
        for (i in 0 until tags.size - 1 step 2) {
            val key = keys.getOrNull(tags[i]) ?: continue
            if (!nameKey(key)) continue
            val value = values.getOrNull(tags[i + 1])?.trim()?.takeIf { it.isNotEmpty() } ?: continue
            names += value
            if (key == "name") label = value
            if (key == "name:ru" || key == "name_ru") russian = value
        }
        val display = russian ?: label ?: names.firstOrNull() ?: return null
        val position = geometry?.position() ?: return null
        // Ignore the padded duplicate in an adjacent tile.
        if (position.first !in 0.0..extent.toDouble() || position.second !in 0.0..extent.toDouble()) return null
        val tiles = (1 shl z).toDouble()
        val lon = 360 * (x + position.first / extent) / tiles - 180
        val lat = Math.toDegrees(atan(sinh(Math.PI * (1 - 2 * (y + position.second / extent) / tiles))))
        return MapName(display, names.toList(), layer == "transportation_name", layer == "place", lat, lon)
    }

    private fun nameKey(key: String) = key == "name" || key.startsWith("name:") || key.startsWith("name_")

    private class Proto(private val data: ByteArray, private var at: Int = 0, private val end: Int = data.size) {
        inline fun fields(read: (Int, Proto) -> Unit) {
            while (at < end) read(uint(), this)
        }

        fun uint(): Int = varint().toInt()

        private fun varint(): Long {
            var value = 0L
            for (shift in 0..63 step 7) {
                require(at < end)
                val byte = data[at++].toInt() and 255
                value = value or ((byte and 127).toLong() shl shift)
                if (byte < 128) return value
            }
            throw IllegalArgumentException("Invalid varint")
        }

        fun message(): Proto {
            val size = uint()
            require(size >= 0 && size <= end - at)
            val sub = Proto(data, at, at + size)
            at += size
            return sub
        }

        fun string(): String {
            val message = message()
            return String(data, message.at, message.end - message.at, Charsets.UTF_8)
        }

        fun ints(out: MutableList<Int>) {
            while (at < end) out += uint()
        }

        fun skip(tag: Int) {
            when (tag and 7) {
                0 -> varint()
                1 -> at += 8
                2 -> message()
                5 -> at += 4
                else -> throw IllegalArgumentException("Unsupported wire type")
            }
            require(at <= end)
        }

        fun position(): Pair<Double, Double>? {
            var x = 0L
            var y = 0L
            var best = -1.0
            var point: Pair<Double, Double>? = null
            while (at < end) {
                val command = uint()
                val count = command ushr 3
                val id = command and 7
                if (id == 7) continue
                require(id == 1 || id == 2)
                require(count in 1..(end - at) / 2)
                repeat(count) {
                    val dx = uint().let { (it ushr 1) xor -(it and 1) }
                    val dy = uint().let { (it ushr 1) xor -(it and 1) }
                    x += dx
                    y += dy
                    if (point == null) point = x.toDouble() to y.toDouble()
                    if (id == 2) {
                        val length = dx.toDouble() * dx + dy.toDouble() * dy
                        if (length > best) {
                            best = length
                            point = (x - dx / 2.0) to (y - dy / 2.0)
                        }
                    }
                }
            }
            return point
        }
    }
}
