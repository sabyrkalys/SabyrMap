package com.alpinequest.app

import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.DataFormatException
import java.util.zip.Inflater

/// A look into MapLibre's tile cache (files/mbgl-offline.db): how much each
/// tile set takes, the cached copy of a style or TileJSON, and clearing a
/// map's tiles. MapLibre keeps writing to the file, so every call opens it
/// for a moment and lets a busy database surface as SQLiteException.
class TileCacheDb(private val file: File) {
    /// Bytes per tile URL template, e.g.
    /// "https://host/tiles/satellite/{z}/{x}/{y}" -> 25376636.
    fun bytesByTemplate(): Map<String, Long> = query(emptyMap()) { db ->
        val out = HashMap<String, Long>()
        db.rawQuery("SELECT url_template, SUM(LENGTH(data)) FROM tiles GROUP BY url_template", null).use { c ->
            while (c.moveToNext()) out[c.getString(0)] = c.getLong(1)
        }
        out
    }

    /// The cached body of [url] (a style or TileJSON) as text; null when
    /// it isn't in the cache.
    fun resource(url: String): String? = query(null) { db ->
        db.rawQuery("SELECT data, compressed FROM resources WHERE url = ?", arrayOf(url)).use { c ->
            if (!c.moveToFirst() || c.isNull(0)) return@use null
            val data = c.getBlob(0)
            String(if (c.getInt(1) != 0) inflate(data) else data, Charsets.UTF_8)
        }
    }

    /** Reads cached XYZ vector tiles without changing MapLibre's database. */
    fun visitTiles(template: String, read: (Int, Int, Int, ByteArray, Boolean) -> Unit): Boolean = query(false) { db ->
        db.rawQuery(
            "SELECT z, x, y, data, compressed FROM tiles " +
                "WHERE url_template = ? AND length(data) BETWEEN 1 AND ?",
            arrayOf(template, VectorTileNames.maxTileBytes.toString()),
        ).use { cursor ->
            var found = false
            while (cursor.moveToNext()) {
                found = true
                read(cursor.getInt(0), cursor.getInt(1), cursor.getInt(2), cursor.getBlob(3), cursor.getInt(4) != 0)
            }
            found
        }
    }

    /// Deletes the cached tiles of [templates]; tiles of downloaded regions
    /// stay. Returns how many were deleted.
    fun deleteTemplates(templates: List<String>): Int = query(0, SQLiteDatabase.OPEN_READWRITE) { db ->
        templates.sumOf { template ->
            db.delete("tiles", "url_template = ? AND id NOT IN (SELECT tile_id FROM region_tiles)", arrayOf(template))
        }
    }

    private fun <T> query(missing: T, flags: Int = SQLiteDatabase.OPEN_READONLY, block: (SQLiteDatabase) -> T): T {
        if (!file.exists()) return missing
        val db = SQLiteDatabase.openDatabase(file.path, null, flags)
        try {
            return block(db)
        } finally {
            db.close()
        }
    }

    /// MapLibre compresses with zlib (deflate with the zlib header).
    private fun inflate(data: ByteArray): ByteArray {
        val inflater = Inflater()
        try {
            inflater.setInput(data)
            val out = ByteArrayOutputStream(data.size * 4)
            val buffer = ByteArray(8192)
            while (!inflater.finished()) {
                val n = inflater.inflate(buffer)
                if (n == 0 && (inflater.needsInput() || inflater.needsDictionary())) {
                    throw DataFormatException("truncated resource")
                }
                out.write(buffer, 0, n)
            }
            return out.toByteArray()
        } finally {
            inflater.end()
        }
    }

    companion object {
        fun isFailure(e: Exception) = e is SQLiteException || e is DataFormatException
    }
}
