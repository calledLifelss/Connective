package com.connective.app

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.EventChannel
import connective.mobile.Engine
import connective.mobile.Mobile

/**
 * In-process Go engine holder. The engine (backend/mobile
 * bound via gomobile into engine.aar) owns business truth: state
 * machine, selector, subscriptions, config generation, persistence.
 *
 * Control-plane calls (backend.call) work with or without the VPN
 * service running. Data-plane calls (StartCore/StopCore/ProtectFd/
 * FetchStats) delegate to [ConnectiveVpnService] when it runs and
 * fail loudly otherwise — never fake success.
 */
object EngineHolder {
    private const val TAG = "ConnectiveEngine"
    private var engine: Engine? = null
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())
    @Volatile
    private var polling = false
    private val pending = ArrayDeque<Map<String, Any?>>()

    @Volatile
    private var goDrainStarted = false

    @Synchronized
    fun ensure(context: Context): Engine {
        engine?.let { return it }
        // combined.aar ships a single Go runtime as libgojni.so (see
        // scripts/build-android-libs.sh — engine + libbox share one
        // go.Seq bridge). Load it explicitly so a missing native library
        // fails here with a clear log line instead of inside Mobile.open.
        try {
            System.loadLibrary("gojni")
            DebugLog.i("Kotlin", "libgojni.so loaded")
        } catch (e: UnsatisfiedLinkError) {
            DebugLog.e("Kotlin", "libgojni.so load FAILED err=${e.message}", e)
            throw e
        }
        DebugLog.init(context.applicationContext)
        val dir = context.filesDir.absolutePath + "/connective"
        val t0 = System.currentTimeMillis()
        DebugLog.i("Kotlin", "engine open begin dir=$dir")
        try {
            val opened = Mobile.open(dir, ServiceController(context.applicationContext))
            engine = opened
            DebugLog.i("Kotlin", "engine opened at $dir in ${System.currentTimeMillis() - t0}ms")
            Log.i(TAG, "engine opened at $dir")
            startGoDrain()
            return opened
        } catch (e: Exception) {
            DebugLog.e("Kotlin", "engine open FAILED dir=$dir err=${e.message}", e)
            Log.e(TAG, "engine open failed", e)
            throw e
        }
    }

    /**
     * Process-lifetime Go-log drain. The event-channel poll only runs
     * while the UI listens, but the VPN (and engine health loop) keeps
     * running in the background — without this, background-session
     * lines would never reach the file and could age out of the
     * engine's ring. Tiny JSON poll every 2s; negligible next to VPN.
     */
    private fun startGoDrain() {
        if (goDrainStarted) return
        goDrainStarted = true
        Thread({
            while (true) {
                try {
                    Thread.sleep(2000)
                } catch (_: InterruptedException) {
                    return@Thread
                }
                try {
                    peek()?.let { drainGoLogs(it) }
                } catch (ex: Exception) {
                    Log.w(TAG, "go-log background drain: ${ex.message}")
                }
            }
        }, "go-log-drain").apply { isDaemon = true }.start()
        DebugLog.i("Kotlin", "background Go-log drain started (2s cadence, process lifetime)")
    }

    @Synchronized
    fun peek(): Engine? = engine

    @Synchronized
    fun attachSink(s: EventChannel.EventSink) {
        sink = s
        flushPending()
        startPolling()
    }

    @Synchronized
    fun detachSink() {
        sink = null
        polling = false
        pollFuture?.cancel(false)
        pollFuture = null
        main.removeCallbacksAndMessages(null)
    }

    /** Service-side events (consent results, revoke, network)
     * forwarded to Flutter with the same {type, payload} framing. */
    @Synchronized
    fun emit(type: String, payload: Any?) {
        val frame = mapOf("type" to type, "payload" to payload)
        val s = sink
        if (s != null) {
            main.post { try { s.success(frame) } catch (_: Exception) {} }
        } else if (type == "event.vpnConsent") {
            // Never queue a consent verdict: a stale granted replayed
            // to a later request fakes consent after revoke/denial.
            DebugLog.w("Kotlin", "dropping consent verdict with no sink attached")
        } else {
            pending.addLast(frame)
            if (pending.size > 100) pending.removeFirst()
        }
    }

    private fun flushPending() {
        val s = sink ?: return
        while (pending.isNotEmpty()) {
            val f = pending.removeFirst()
            try { s.success(f) } catch (_: Exception) { break }
        }
    }

    // Event poll runs on a background scheduled executor (the JNI
    // pollEvents call + fan-out parsing must not occupy the main
    // thread every 500ms); only sink.success hops back to main.
    private val pollExecutor = java.util.concurrent.Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "engine-event-poll").apply { isDaemon = true }
    }
    @Volatile
    private var pollFuture: java.util.concurrent.ScheduledFuture<*>? = null

    private fun startPolling() {
        if (polling) return
        polling = true
        pollFuture = pollExecutor.scheduleWithFixedDelay({
            if (!polling) return@scheduleWithFixedDelay
            try {
                val e = peek() ?: return@scheduleWithFixedDelay
                val raw = e.pollEvents()
                val frames = splitFrames(raw)
                if (frames.isNotEmpty()) {
                    main.post {
                        val s = sink ?: return@post
                        for (frame in frames) {
                            try { s.success(frame) } catch (_: Exception) { break }
                        }
                    }
                }
                // NOTE: no drainGoLogs here — the 2s background
                // drain thread is the SINGLE drain owner (bug30).
            } catch (ex: Exception) {
                DebugLog.w("Kotlin", "event poll failed err=${ex.message}")
                Log.w(TAG, "poll: ${ex.message}")
            }
        }, 0, 500, java.util.concurrent.TimeUnit.MILLISECONDS)
    }

    /** Pulls Go engine log lines (see mobile.DrainLogs) into the
     * debug file. Runs on the poll tick; never throws. */
    private fun drainGoLogs(e: Engine) {
        val raw = try {
            e.drainLogs()
        } catch (ex: Exception) {
            DebugLog.w("Kotlin", "DrainLogs call failed err=${ex.message}")
            return
        }
        val t = raw.trim()
        if (t.isEmpty() || t == "[]") return
        try {
            val arr = org.json.JSONArray(t)
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                DebugLog.logGo(
                    ts = o.optLong("ts", 0L),
                    level = o.optInt("level", 0),
                    msg = o.optString("msg", ""),
                )
            }
        } catch (ex: Exception) {
            DebugLog.w("Kotlin", "go-log drain parse failed err=${ex.message} bytes=${t.length}")
        }
    }

    private fun splitFrames(raw: String): List<Map<String, Any?>> {
        val t = raw.trim()
        if (t.isEmpty() || t == "[]") return emptyList()
        return try {
            val arr = org.json.JSONArray(t)
            (0 until arr.length()).mapNotNull {
                val o = arr.optJSONObject(it) ?: return@mapNotNull null
                mapOf(
                    "type" to o.optString("type"),
                    "payload" to jsonToAny(o.opt("payload")),
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "splitFrames: ${e.message}")
            emptyList()
        }
    }

    private fun jsonToAny(v: Any?): Any? = when (v) {
        is org.json.JSONObject -> {
            val m = mutableMapOf<String, Any?>()
            val it = v.keys()
            while (it.hasNext()) {
                val k = it.next()
                m[k] = jsonToAny(v.opt(k))
            }
            m
        }
        is org.json.JSONArray -> (0 until v.length()).map { jsonToAny(v.opt(it)) }
        org.json.JSONObject.NULL -> null
        else -> v
    }

    fun startVpnService(context: Context) {
        val intent = Intent(context, ConnectiveVpnService::class.java).apply {
            action = ConnectiveVpnService.ACTION_START
        }
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            context.startForegroundService(intent)
        } else {
            context.startService(intent)
        }
    }
}
