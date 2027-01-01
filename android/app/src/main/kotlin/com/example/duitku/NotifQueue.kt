package com.example.duitku

import android.content.Context
import org.json.JSONObject
import java.io.File

/**
 * Antrean notifikasi pembayaran yang disimpan di FILE (bukan di memori).
 *
 * Layanan pendengar menulis ke sini kapan pun notifikasi datang, walaupun
 * tampilan Flutter sedang mati. Saat app dibuka / kembali aktif, Dart
 * membaca antrean ini, memprosesnya, lalu "ack" supaya baris terhapus.
 * Jadi tidak ada notifikasi yang hilang hanya karena app ditutup.
 */
object NotifQueue {
    private const val FILE = "notif_queue.jsonl"
    private const val PREFS = "duitku_notif"
    private const val MAX_LINES = 300
    private val lock = Any()

    // Untuk aplikasi yang BELUM didaftarkan: hanya notifikasi bernominal
    // yang diteruskan (supaya nama paketnya bisa disarankan di Pengaturan).
    // Cocok dengan "Rp25.000", "Rp. 25.000", "Rp-25.000", "IDR 25,000",
    // "25.000 rupiah". Aplikasi yang sudah didaftarkan tidak disaring di sini.
    private val amountRe = Regex(
        "(?:Rp|IDR)\\s*[.:\\-]?\\s*[0-9]|[0-9]\\s*rupiah",
        RegexOption.IGNORE_CASE,
    )

    private fun file(ctx: Context) = File(ctx.filesDir, FILE)
    fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    // ── saklar & statistik ────────────────────────────────────
    fun isEnabled(ctx: Context) = prefs(ctx).getBoolean("enabled", false)
    fun setEnabled(ctx: Context, v: Boolean) = prefs(ctx).edit().putBoolean("enabled", v).apply()

    /** Paket aplikasi yang didaftarkan & aktif di Pengaturan (dikirim dari Dart). */
    fun sources(ctx: Context): Set<String> = prefs(ctx).getStringSet("sources", emptySet()) ?: emptySet()
    fun setSources(ctx: Context, v: Collection<String>) =
        prefs(ctx).edit().putStringSet("sources", HashSet(v)).apply()

    /**
     * Ganti spasi "aneh" dengan spasi biasa. Banyak aplikasi menulis
     * "Rp 25.000" dengan non-breaking space (U+00A0) atau narrow NBSP
     * (U+202F), yang TIDAK dianggap spasi oleh regex Java -> dulu terbuang.
     */
    fun normalize(s: String): String = s
        .replace(' ', ' ')
        .replace(' ', ' ')
        .replace(' ', ' ')
        .replace(' ', ' ')
        .replace("​", "")

    fun hasAmount(s: String) = amountRe.containsMatchIn(normalize(s))

    fun add(ctx: Context, pkg: String, title: String, text: String, postTime: Long) {
        synchronized(lock) {
            val line = JSONObject()
                .put("pkg", pkg)
                .put("title", title)
                .put("text", text)
                .put("time", postTime)
                .toString()
            val f = file(ctx)
            f.appendText(line + "\n")
            // jaga ukuran file
            val lines = f.readLines().filter { it.isNotBlank() }
            if (lines.size > MAX_LINES) {
                f.writeText(lines.takeLast(MAX_LINES).joinToString("\n") + "\n")
            }
        }
        prefs(ctx).edit()
            .putLong("lastTime", postTime)
            .putString("lastPkg", pkg)
            .putInt("total", prefs(ctx).getInt("total", 0) + 1)
            .apply()
    }

    fun readAll(ctx: Context): List<Map<String, Any?>> = synchronized(lock) {
        val f = file(ctx)
        if (!f.exists()) return emptyList()
        f.readLines().filter { it.isNotBlank() }.mapNotNull { l ->
            try {
                val o = JSONObject(l)
                mapOf(
                    "pkg" to o.optString("pkg"),
                    "title" to o.optString("title"),
                    "text" to o.optString("text"),
                    "time" to o.optLong("time"),
                )
            } catch (_: Exception) {
                null
            }
        }
    }

    /** Hapus [n] baris pertama (yang sudah diproses Dart). */
    fun ack(ctx: Context, n: Int) {
        synchronized(lock) {
            val f = file(ctx)
            if (!f.exists()) return
            val lines = f.readLines().filter { it.isNotBlank() }
            val rest = if (n >= lines.size) emptyList() else lines.drop(n)
            f.writeText(if (rest.isEmpty()) "" else rest.joinToString("\n") + "\n")
        }
    }

    fun size(ctx: Context): Int = synchronized(lock) {
        val f = file(ctx)
        if (!f.exists()) 0 else f.readLines().count { it.isNotBlank() }
    }
}
