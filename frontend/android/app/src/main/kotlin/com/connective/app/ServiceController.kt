package com.connective.app

import android.content.Context
import connective.mobile.Controller

/**
 * Go-engine Controller implementation. Delegates data-plane calls to
 * the running [ConnectiveVpnService] and fails loudly when it is not
 * running — the engine must never observe fake success.
 *
 * Debug build: every call is timed and logged with outcome, so the
 * report shows exactly which side of the Go/Kotlin boundary failed.
 */
class ServiceController(appContext: Context) : Controller {
    private val app = appContext

    private fun service(): ConnectiveVpnService {
        // Consent granted != service ready: onCreate/libbox setup is
        // async. Wait (bounded, Go calling thread, never UI) instead
        // of failing the first connect tap spuriously.
        if (!ConnectiveVpnService.awaitReady(15_000)) {
            throw IllegalStateException("vpn service not ready")
        }
        return ConnectiveVpnService.instance
            ?: throw IllegalStateException("vpn service not running")
    }

    override fun startCore(configJSON: String?) {
        val t0 = System.currentTimeMillis()
        DebugLog.i("Kotlin", "Controller.startCore begin configBytes=${configJSON?.length ?: 0}")
        try {
            service().startCore(configJSON ?: "")
            DebugLog.i(
                "Kotlin",
                "Controller.startCore ok in ${System.currentTimeMillis() - t0}ms " +
                    "(libbox running, TUN handed over)",
            )
        } catch (e: Exception) {
            DebugLog.e(
                "Kotlin",
                "Controller.startCore FAILED after ${System.currentTimeMillis() - t0}ms " +
                    "serviceAlive=${ConnectiveVpnService.instance != null} err=${e.message}",
                e,
            )
            throw e
        }
    }

    override fun stopCore() {
        val t0 = System.currentTimeMillis()
        DebugLog.i("Kotlin", "Controller.stopCore begin")
        try {
            val inst = ConnectiveVpnService.instance
            if (inst == null) {
                DebugLog.w("Kotlin", "Controller.stopCore: service already absent")
            } else {
                inst.stopCore()
            }
            DebugLog.i("Kotlin", "Controller.stopCore ok in ${System.currentTimeMillis() - t0}ms")
        } catch (e: Exception) {
            DebugLog.e("Kotlin", "Controller.stopCore FAILED err=${e.message}", e)
            throw e
        }
    }

    // Go int32 maps to Java int in gomobile bindings.
    override fun protectFd(fd: Int) {
        val s = ConnectiveVpnService.instance ?: throw IllegalStateException(
            "vpn service not running (protectFd)",
        )
        if (!s.protect(fd)) {
            // A refused bypass must fail loudly: swallowing it made the
            // engine believe control-plane sockets bypass the TUN when
            // they actually traverse it (matching sing-box, whose own
            // outbound then cannot be told apart and can loop).
            DebugLog.e("Kotlin", "Controller.protectFd($fd) refused by VpnService")
            throw IllegalStateException("protectFd($fd) refused")
        } else {
            DebugLog.d("Kotlin", "Controller.protectFd($fd) ok")
        }
    }

    override fun fetchStats(): String {
        val s = ConnectiveVpnService.instance
            ?: throw IllegalStateException("not connected")
        try {
            val out = s.fetchStats()
            DebugLog.d("Kotlin", "Controller.fetchStats ok bytes=${out.length}")
            return out
        } catch (e: Exception) {
            DebugLog.w("Kotlin", "Controller.fetchStats FAILED err=${e.message}")
            throw e
        }
    }
}
