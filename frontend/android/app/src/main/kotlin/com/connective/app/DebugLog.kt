package com.connective.app

import android.content.Context
import android.util.Log
import java.io.BufferedWriter
import java.io.File
import java.io.FileWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Debug-prototype diagnostics sink. Every important runtime event from
 * the Kotlin layer is recorded here with timestamp, severity and
 * component; Go engine lines are appended via [logGo]; Flutter lines
 * arrive as event frames and are appended by the poll loop through
 * the same entry point.
 *
 * Two files per session, under <filesDir>/debug/:
 * - connective-session-<yyyyMMdd-HHmmss>.log : complete session history
 * - connective-session.log                   : predictable rolling copy
 *   (same lines, capped at ~5 MiB by rotation)
 *
 * Flushing: every line is written through a BufferedWriter; flush
 * happens on every ERROR, every 2s via [flushIfDue], on demand via
 * [flush], and on [close]. A crash loses at most ~2s of non-error
 * lines — never everything.
 *
 * Privacy: [redact] mirrors the Go logging.Redact markers plus URL
 * credential stripping. Callers must still prefer never emitting
 * secrets; this is the safety net, not the plan.
 */
object DebugLog {
    const val DEBUG = 0
    const val INFO = 1
    const val WARN = 2
    const val ERROR = 3

    private const val TAG = "ConnectiveDebug"
    private const val RING_CAP = 5000
    private const val MAX_ROLLING_BYTES = 5L * 1024 * 1024

    private val lock = Any()
    private val ring = ArrayDeque<Entry>()
    private var sessionFile: File? = null
    private var rollingFile: File? = null
    private var writer: BufferedWriter? = null
    private var rollingWriter: BufferedWriter? = null
    private var lastFlushMs = 0L
    private var rollingBytes = 0L
    private val closed = AtomicBoolean(false)

    data class Entry(
        val ts: Long,
        val level: Int,
        val comp: String,
        val msg: String,
    )

    private val tsFmt = SimpleDateFormat("HH:mm:ss.SSS", Locale.US).apply {
        timeZone = TimeZone.getDefault()
    }
    private val fileTsFmt = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).apply {
        timeZone = TimeZone.getDefault()
    }

    /** Must be called once from process start (Application or first
     * Activity/Service creation) before any logging. Idempotent. */
    fun init(context: Context) {
        synchronized(lock) {
            if (sessionFile != null) return
            val dir = File(context.filesDir, "debug")
            if (!dir.exists()) dir.mkdirs()
            val stamp = fileTsFmt.format(Date())
            sessionFile = File(dir, "connective-session-$stamp.log")
            rollingFile = File(dir, "connective-session.log")
            try {
                if (rollingFile!!.exists() && rollingFile!!.length() > MAX_ROLLING_BYTES) {
                    rollingFile!!.delete()
                }
                rollingBytes = if (rollingFile!!.exists()) rollingFile!!.length() else 0L
                writer = BufferedWriter(FileWriter(sessionFile!!, true), 8192)
                rollingWriter = BufferedWriter(FileWriter(rollingFile!!, true), 8192)
                pruneSessionFiles(dir, keep = 5)
            } catch (e: Exception) {
                Log.e(TAG, "debug file open failed: ${e.message}")
            }
            closed.set(false)
        }
        i("Debug", "debug log session started file=${sessionFile?.name}")
    }

    fun sessionPath(): String? = synchronized(lock) { sessionFile?.absolutePath }
    fun rollingPath(): String? = synchronized(lock) { rollingFile?.absolutePath }

    fun d(comp: String, msg: String) = log(DEBUG, comp, msg)
    fun i(comp: String, msg: String) = log(INFO, comp, msg)
    fun w(comp: String, msg: String) = log(WARN, comp, msg)
    fun e(comp: String, msg: String, t: Throwable? = null) {
        val full = if (t != null) {
            "$msg\n${Log.getStackTraceString(t)}"
        } else msg
        log(ERROR, comp, full)
    }

    /** Go engine drain lines. Level follows Go numbering 0..3. */
    fun logGo(ts: Long, level: Int, msg: String) {
        log(level.coerceIn(0, 3), "Go", msg, tsOverride = ts)
    }

    fun log(level: Int, comp: String, rawMsg: String, tsOverride: Long = 0L) {
        val msg = redact(rawMsg)
        val entry = Entry(
            ts = if (tsOverride > 0) tsOverride else System.currentTimeMillis(),
            level = level.coerceIn(0, 3),
            comp = comp.take(24),
            msg = msg,
        )
        synchronized(lock) {
            ring.addLast(entry)
            if (ring.size > RING_CAP) ring.removeFirst()
            val line = format(entry)
            try {
                writer?.write(line)
                writer?.newLine()
                rollingWriter?.write(line)
                rollingWriter?.newLine()
                rollingBytes += line.length + 1
                if (rollingBytes > MAX_ROLLING_BYTES) {
                    rotateRollingLocked()
                }
            } catch (ex: Exception) {
                Log.e(TAG, "debug write failed: ${ex.message}")
            }
            val now = System.currentTimeMillis()
            if (level >= ERROR || now - lastFlushMs > 2000) {
                flushLocked()
                lastFlushMs = now
            }
        }
    }

    /** In-session rolling rotation: the ~5 MiB cap used to be
     * checked only at init, so a long session appended past it
     * forever. Keeps the previous file as .1 for post-mortem. */
    private fun rotateRollingLocked() {
        try {
            rollingWriter?.close()
            val f = rollingFile ?: return
            val backup = File(f.parentFile, "connective-session.log.1")
            if (backup.exists()) backup.delete()
            if (f.exists()) f.renameTo(backup)
            rollingWriter = BufferedWriter(FileWriter(f, true), 8192)
            rollingBytes = 0L
        } catch (ex: Exception) {
            Log.e(TAG, "debug rolling rotate failed: ${ex.message}")
        }
    }

    /** Delete old timestamped session files beyond the newest
     * [keep] (the current session included). One file per process
     * start accumulated forever before this. */
    private fun pruneSessionFiles(dir: File, keep: Int) {
        try {
            val files = dir.listFiles { f ->
                f.isFile && f.name.startsWith("connective-session-") &&
                    f.name.endsWith(".log")
            } ?: return
            val sorted = files.sortedByDescending { it.lastModified() }
            for (old in sorted.drop(keep)) {
                old.delete()
            }
        } catch (ex: Exception) {
            Log.e(TAG, "debug session prune failed: ${ex.message}")
        }
    }

    /** Last [n] ring entries, oldest first — backs `debug.recent`. */
    fun recent(n: Int): List<Entry> = synchronized(lock) {
        val cap = n.coerceIn(1, RING_CAP)
        ring.takeLast(cap).toList()
    }

    fun entryToMap(e: Entry): Map<String, Any?> = mapOf(
        "ts" to e.ts,
        "level" to e.level,
        "comp" to e.comp,
        "msg" to e.msg,
    )

    fun flush() = synchronized(lock) { flushLocked() }

    private fun flushLocked() {
        try {
            writer?.flush()
            rollingWriter?.flush()
        } catch (ex: Exception) {
            Log.e(TAG, "debug flush failed: ${ex.message}")
        }
    }

    /** Flush + close writers. Call from Service/Activity onDestroy. */
    fun close() {
        if (!closed.compareAndSet(false, true)) return
        synchronized(lock) {
            i("Debug", "debug log session closing")
            flushLocked()
            try { writer?.close() } catch (_: Exception) {}
            try { rollingWriter?.close() } catch (_: Exception) {}
            writer = null
            rollingWriter = null
        }
    }

    fun format(e: Entry): String {
        val lvl = when (e.level) {
            0 -> "DEBUG"
            1 -> "INFO"
            2 -> "WARN"
            else -> "ERROR"
        }
        return "${tsFmt.format(Date(e.ts))} [$lvl] [${e.comp}] ${e.msg}"
    }

    // --- redaction (safety net; callers must not log secrets) ---

    private val secretMarkers = listOf(
        "uuid=", "password=", "passwd=", "token=", "secret=",
        "private_key=", "privatekey=", "psk=", "access_token=",
    )

    private val urlCreds = Regex("(https?|socks5?|vless|vmess|trojan|ss)://[^/@\\s]+@")

    // JSON string values: {"uuid": "..."} (case-insensitive key).
    private val jsonSecrets = Regex(
        "\"(uuid|password|passwd|token|secret|private_key|privatekey|psk|access_token)\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"",
        RegexOption.IGNORE_CASE,
    )

    fun redact(msg: String): String {
        var out = msg
        // userinfo in URLs / share links: scheme://***@rest
        out = urlCreds.replace(out) { m -> "${m.groupValues[1]}://***@" }
        // JSON "key":"value" secrets.
        out = jsonSecrets.replace(out) { m -> "\"${m.groupValues[1]}\":\"***\"" }
        // key=value style markers (case-insensitive).
        for (marker in secretMarkers) {
            out = redactMarker(out, marker)
        }
        return out
    }

    private fun redactMarker(msg: String, marker: String): String {
        val lower = msg.lowercase()
        val ml = marker.lowercase()
        val sb = StringBuilder()
        var rest = msg
        var restLower = lower
        while (true) {
            val i = restLower.indexOf(ml)
            if (i < 0) {
                sb.append(rest)
                break
            }
            sb.append(rest.substring(0, i + marker.length))
            val tail = rest.substring(i + marker.length)
            // value ends at whitespace, quote, comma, brace or EOL.
            val idx = tail.indexOfFirst { it in " \t\n\r\"',;}" }
            val end = if (idx < 0) tail.length else idx
            sb.append("***")
            rest = tail.substring(end)
            restLower = rest.lowercase()
        }
        return sb.toString()
    }
}
