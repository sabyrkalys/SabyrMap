package com.alpinequest.app

import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import android.util.Log
import java.io.File
import java.security.MessageDigest
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt

internal class MapNameSearch(private val indexDir: File, private val tileCache: TileCacheDb) {
    private data class Item(
        val label: String, val kind: Int, val lat: Double, val lon: Double, val place: String?,
    )

    private data class Hit(val item: Item, val source: String, val exact: Boolean, val distance: Double)

    private data class HitCell(val name: String, val kind: Int, val x: Int, val y: Int)

    private val ranking = compareByDescending<Hit> { it.exact }.thenBy { it.distance }.thenBy { it.item.label }

    fun find(sources: List<Map<*, *>>, query: String, lat: Double, lon: Double): Map<String, Any> {
        val text = normalize(query)
        val words = text.split(' ').filter(String::isNotEmpty)
        val best = mutableMapOf<HitCell, Hit>()
        var searched = false
        if (text.isEmpty()) return mapOf("searched" to false, "items" to emptyList<Any>())
        fun add(item: Item, source: String, exact: Boolean) {
            val hit = Hit(item, source, exact, distance(item.lat, item.lon, lat, lon))
            // A feature may repeat on adjacent tiles and several zoom levels.
            val precision = if (item.kind == 1) 175 else 350
            val key = HitCell(
                normalize(item.label), item.kind, (item.lon * precision).roundToInt(), (item.lat * precision).roundToInt(),
            )
            val previous = best[key]
            if (previous == null || ranking.compare(hit, previous) < 0 ||
                ranking.compare(hit, previous) == 0 && hit.item.place != null && previous.item.place == null
            ) best[key] = hit
        }
        val visited = hashSetOf<String>()
        for (source in sources) {
            val title = source["label"] as? String ?: continue
            val files = (source["files"] as? List<*>).orEmpty().filterIsInstance<String>()
            for (path in files) {
                try {
                    val file = File(path).canonicalFile
                    if (!visited.add(file.path) || !file.isFile || !file.name.endsWith(".mbtiles", true)) continue
                    val index = indexFor(file) ?: continue
                    SQLiteDatabase.openDatabase(index.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                        val predicate = words.joinToString(" AND ") { "instr(aliases, ?) > 0" }
                        db.rawQuery(
                            "SELECT label, kind, lat, lon, place, instr(aliases, ?) > 0 AS exact " +
                                "FROM names WHERE $predicate",
                            (listOf("\u0001$text\u0001") + words).toTypedArray(),
                        ).use { cursor ->
                            while (cursor.moveToNext()) {
                                add(
                                    Item(cursor.getString(0), cursor.getInt(1), cursor.getDouble(2),
                                        cursor.getDouble(3), cursor.getString(4)), title, cursor.getInt(5) != 0,
                                )
                            }
                        }
                    }
                    searched = true
                } catch (_: SQLiteException) {
                    Log.w("MapNameSearch", "Vector region index unavailable")
                } catch (_: java.io.IOException) {
                    Log.w("MapNameSearch", "Vector region index could not be saved")
                }
            }
            for (template in (source["templates"] as? List<*>).orEmpty().filterIsInstance<String>()) {
                if (!visited.add(template)) continue
                try {
                    val read = tileCache.visitTiles(template) { z, x, y, data, compressed ->
                        val names = VectorTileNames.read(data, z, x, y, compressed)
                        for (name in names) {
                            val aliases = name.names.map(::normalize)
                            if (words.all { word -> aliases.any { word in it } }) {
                                add(name.item(names), title, text in aliases)
                            }
                        }
                    }
                    searched = searched || read
                } catch (_: SQLiteException) {
                    Log.w("MapNameSearch", "MapLibre tile cache unavailable")
                }
            }
        }
        return mapOf("searched" to searched, "items" to best.values.sortedWith(ranking).map { hit ->
            val item = hit.item
            mapOf(
                "label" to item.label, "street" to (item.kind == 1), "settlement" to (item.kind == 2),
                "lat" to item.lat, "lon" to item.lon, "exact" to hit.exact,
                "place" to item.place, "source" to hit.source,
            )
        })
    }

    private fun indexFor(file: File): File? {
        check(indexDir.isDirectory || indexDir.mkdirs())
        val initialSize = file.length()
        val initialMtime = file.lastModified()
        val key = sha(file.path)
        val index = File(indexDir, "$key-$initialSize-$initialMtime-v2.db")
        if (index.isFile) return index
        SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { tiles ->
            val vector = tiles.rawQuery("SELECT value FROM metadata WHERE name = 'format'", null).use {
                it.moveToFirst() && it.getString(0).equals("pbf", true)
            }
            if (!vector) return null
            val temporary = File.createTempFile("names-", ".tmp", indexDir)
            try {
                SQLiteDatabase.openOrCreateDatabase(temporary, null).use { db ->
                    db.execSQL(
                        "CREATE TABLE names(label TEXT, aliases TEXT, kind INTEGER, lat REAL, lon REAL, place TEXT, " +
                            "lat_cell INTEGER, lon_cell INTEGER, UNIQUE(label, kind, lat_cell, lon_cell))",
                    )
                    db.beginTransaction()
                    try {
                        db.compileStatement("INSERT OR IGNORE INTO names VALUES (?, ?, ?, ?, ?, ?, ?, ?)").use { insert ->
                            tiles.rawQuery(
                                "SELECT zoom_level, tile_column, tile_row, tile_data FROM tiles " +
                                    "WHERE zoom_level BETWEEN 0 AND 24 AND length(tile_data) <= ?",
                                arrayOf(VectorTileNames.maxTileBytes.toString()),
                            ).use { cursor ->
                                while (cursor.moveToNext()) {
                                    val z = cursor.getInt(0)
                                    val y = (1 shl z) - 1 - cursor.getInt(2)
                                    val names = VectorTileNames.read(cursor.getBlob(3), z, cursor.getInt(1), y, false)
                                    for (name in names) {
                                        val item = name.item(names)
                                        insert.bindString(1, item.label)
                                        insert.bindString(2, name.names.map(::normalize).joinToString("\u0001", "\u0001", "\u0001"))
                                        insert.bindLong(3, item.kind.toLong())
                                        insert.bindDouble(4, item.lat)
                                        insert.bindDouble(5, item.lon)
                                        if (item.place == null) insert.bindNull(6) else insert.bindString(6, item.place)
                                        insert.bindLong(7, (item.lat * 1000).roundToInt().toLong())
                                        insert.bindLong(8, (item.lon * 1000).roundToInt().toLong())
                                        insert.executeInsert()
                                    }
                                }
                            }
                        }
                        db.setTransactionSuccessful()
                    } finally {
                        db.endTransaction()
                    }
                }
                if (file.length() != initialSize || file.lastModified() != initialMtime) return null
                if (!temporary.renameTo(index)) throw java.io.IOException("Could not save search index")
                indexDir.listFiles()?.filter { it != index && it.name.startsWith("$key-") }?.forEach { it.delete() }
            } finally {
                temporary.delete()
            }
        }
        return index
    }

    private fun MapName.item(names: List<MapName>): Item {
        val nearby = if (street) names.asSequence()
            .filter { it.settlement }
            .map { it to distance(it.lat, it.lon, lat, lon) }
            .filter { it.second < .015 }
            .minByOrNull { it.second }?.first?.label else null
        return Item(label, if (street) 1 else if (settlement) 2 else 0, lat, lon, nearby)
    }

    private fun distance(lat: Double, lon: Double, originLat: Double, originLon: Double): Double {
        val dy = lat - originLat
        val delta = abs(lon - originLon)
        val dx = minOf(delta, 360 - delta) * cos(Math.toRadians(originLat))
        return dx * dx + dy * dy
    }

    private fun normalize(text: String) = text.lowercase().replace('ё', 'е').trim().replace(whitespace, " ")

    private fun sha(path: String) = MessageDigest.getInstance("SHA-256").digest(path.toByteArray())
        .joinToString("") { "%02x".format(it) }

    companion object {
        private val whitespace = Regex("\\s+")
    }
}
