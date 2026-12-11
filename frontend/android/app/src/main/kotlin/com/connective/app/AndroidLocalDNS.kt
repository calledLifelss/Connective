package com.connective.app

import android.net.DnsResolver
import android.os.Build
import android.os.CancellationSignal
import android.system.ErrnoException
import androidx.annotation.RequiresApi
import connective.libbox.ExchangeContext
import connective.libbox.LocalDNSTransport
import java.net.InetAddress
import java.net.UnknownHostException
import java.util.concurrent.CancellationException
import java.util.concurrent.Executors
import kotlin.coroutines.Continuation
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.coroutines.suspendCoroutine
import kotlinx.coroutines.runBlocking

/**
 * Platform `local` DNS transport backed by Android's resolver on the
 * UNDERLYING network (never the VPN interface — that would loop).
 * Mirrors the upstream client's LocalResolver.
 *
 * raw() is true on API 29+ (DnsResolver.rawQuery exists since Q);
 * older devices use the Lookup path. sing-box picks accordingly, so
 * both `proxy-aware` (DoT via proxy) and `system` DNS modes resolve
 * for real on API 29+. On API 26–28 raw DNS messages are unavailable;
 * Lookup still answers A/AAAA through the framework resolver.
 */
class AndroidLocalDNS(private val monitor: NetworkMonitor) : LocalDNSTransport {
    private val executor = Executors.newCachedThreadPool()

    // Answer-vs-cancel race: plain resume() throws
    // IllegalStateException when the continuation was already
    // resumed (e.g. ctx.onCancel fires after onAnswer). Guard every
    // resume path with a once-flag (CancellableContinuation.tryResume
    // is internal API in this kotlinx version, so we cannot use it).
    private class OnceResume<T>(private val cont: Continuation<T>) {
        private val done = java.util.concurrent.atomic.AtomicBoolean(false)
        fun resume(value: T) {
            if (done.compareAndSet(false, true)) cont.resume(value)
        }
        fun resumeWithException(e: Throwable) {
            if (done.compareAndSet(false, true)) cont.resumeWithException(e)
        }
    }

    override fun raw(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

    @RequiresApi(Build.VERSION_CODES.Q)
    override fun exchange(ctx: ExchangeContext, message: ByteArray) {
        val network = monitor.defaultNetwork ?: run {
            DebugLog.e("Kotlin", "local DNS exchange FAILED: no underlying network (offline?)")
            error("missing default interface")
        }
        return runBlocking {
            suspendCoroutine { cont ->
                    val resume = OnceResume(cont)
                val signal = CancellationSignal()
                ctx.onCancel {
                    signal.cancel()
                    resume.resumeWithException(CancellationException())
                }
                val callback = object : DnsResolver.Callback<ByteArray> {
                    override fun onAnswer(answer: ByteArray, rcode: Int) {
                        if (rcode == 0) ctx.rawSuccess(answer) else ctx.errorCode(rcode)
                        resume.resume(Unit)
                    }

                    override fun onError(error: DnsResolver.DnsException) {
                        DebugLog.w("Kotlin", "local DNS rawQuery FAILED err=${error.message}")
                        val cause = error.cause
                        if (cause is ErrnoException) {
                            ctx.errnoCode(cause.errno)
                            resume.resume(Unit)
                        } else {
                            resume.resumeWithException(error)
                        }
                    }
                }
                DnsResolver.getInstance().rawQuery(
                    network, message, DnsResolver.FLAG_NO_RETRY,
                    executor, signal, callback,
                )
            }
        }
    }

    override fun lookup(ctx: ExchangeContext, network: String, domain: String) {
        val active = monitor.defaultNetwork ?: run {
            DebugLog.e("Kotlin", "local DNS lookup FAILED domain=$domain: no underlying network (offline?)")
            error("missing default interface")
        }
        return runBlocking {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                suspendCoroutine { cont ->
                    val resume = OnceResume(cont)
                    val signal = CancellationSignal()
                    ctx.onCancel {
                        signal.cancel()
                        resume.resumeWithException(CancellationException())
                    }
                    val callback = object : DnsResolver.Callback<Collection<InetAddress>> {
                        override fun onAnswer(answer: Collection<InetAddress>, rcode: Int) {
                            if (rcode == 0) {
                                ctx.success(answer.mapNotNull { it.hostAddress }.joinToString("\n"))
                            } else {
                                ctx.errorCode(rcode)
                            }
                            resume.resume(Unit)
                        }

                        override fun onError(error: DnsResolver.DnsException) {
                            DebugLog.w("Kotlin", "local DNS lookup FAILED domain=$domain err=${error.message}")
                            val cause = error.cause
                            if (cause is ErrnoException) {
                                ctx.errnoCode(cause.errno)
                                resume.resume(Unit)
                            } else {
                                resume.resumeWithException(error)
                            }
                        }
                    }
                    val type = when {
                        network.endsWith("4") -> DnsResolver.TYPE_A
                        network.endsWith("6") -> DnsResolver.TYPE_AAAA
                        else -> null
                    }
                    if (type != null) {
                        DnsResolver.getInstance().query(
                            active, domain, type, DnsResolver.FLAG_NO_RETRY,
                            executor, signal, callback,
                        )
                    } else {
                        try {
                            val addrs = active.getAllByName(domain)
                            ctx.success(addrs.mapNotNull { it.hostAddress }.joinToString("\n"))
                            resume.resume(Unit)
                        } catch (e: UnknownHostException) {
                            ctx.errorCode(3) // NXDOMAIN
                            resume.resume(Unit)
                        }
                    }
                }
            } else {
                // API 26–28: framework resolver on the underlying
                // network handle (no raw messages available).
                try {
                    val addrs = active.getAllByName(domain)
                    ctx.success(addrs.mapNotNull { it.hostAddress }.joinToString("\n"))
                } catch (e: UnknownHostException) {
                    ctx.errorCode(3)
                }
            }
        }
    }
}
