package com.connective.app

import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.util.Log
import connective.libbox.InterfaceUpdateListener

/**
 * Underlying-network monitor. Tracks the physical default network
 * (never the VPN interface itself) for three consumers:
 *
 * - [AndroidLocalDNS]: system DNS must be asked on the underlying
 *   network, or queries loop into the TUN;
 * - libbox default-interface monitor (auto_detect_interface):
 *   interface updates are forwarded to the registered
 *   InterfaceUpdateListener;
 * - the Go engine: loss/gain of the underlying network drives
 *   reconnecting/recovery (no polling).
 *
 * Shape mirrors the upstream client's DefaultNetworkMonitor; the actor
 * machinery is replaced by a plain main-thread callback (prototype
 * scope: one listener, no races by construction).
 */
class NetworkMonitor(private val service: ConnectiveVpnService) {
    private val connectivity: ConnectivityManager =
        service.getSystemService(ConnectivityManager::class.java)

    /** Current underlying default network (null when offline). */
    @Volatile
    var defaultNetwork: Network? = null
        private set

    private var libboxListener: InterfaceUpdateListener? = null
    private var registered = false

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            val was = defaultNetwork
            defaultNetwork = connectivity.activeNetwork ?: network
            DebugLog.d("Kotlin", "network onAvailable was=${was != null}")
            pushInterfaceUpdate()
            if (was == null) {
                DebugLog.i("Kotlin", "underlying network available")
                Log.i(TAG, "underlying network available")
                service.onUnderlyingNetworkChanged(true)
            }
        }

        override fun onLost(network: Network) {
            DebugLog.d("Kotlin", "network onLost tracked=${network == defaultNetwork}")
            if (network == defaultNetwork || defaultNetwork == null) {
                defaultNetwork = connectivity.activeNetwork
                pushInterfaceUpdate()
                if (defaultNetwork == null) {
                    DebugLog.w("Kotlin", "underlying network LOST")
                    Log.w(TAG, "underlying network lost")
                    service.onUnderlyingNetworkChanged(false)
                }
            }
        }

        override fun onCapabilitiesChanged(
            network: Network,
            caps: NetworkCapabilities,
        ) {
            if (network == defaultNetwork) {
                DebugLog.d("Kotlin", "network capabilities changed")
                pushInterfaceUpdate()
            }
        }

        override fun onLinkPropertiesChanged(network: Network, props: android.net.LinkProperties) {
            if (network == defaultNetwork) {
                DebugLog.d("Kotlin", "network link properties changed")
                pushInterfaceUpdate()
            }
        }
    }

    fun start() {
        if (registered) return
        registered = true
        DebugLog.i("Kotlin", "network monitor start")
        val req = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        connectivity.registerNetworkCallback(req, callback)
        defaultNetwork = connectivity.activeNetwork
        DebugLog.i("Kotlin", "network monitor started defaultPresent=${defaultNetwork != null}")
    }

    fun stop() {
        if (!registered) return
        registered = false
        DebugLog.i("Kotlin", "network monitor stop")
        try {
            connectivity.unregisterNetworkCallback(callback)
        } catch (e: Exception) {
            DebugLog.w("Kotlin", "network monitor unregister FAILED err=${e.message}")
        }
        defaultNetwork = null
    }

    fun setListener(listener: InterfaceUpdateListener?) {
        libboxListener = listener
        if (listener != null) pushInterfaceUpdate()
    }

    /** Interface type mapping identical to the upstream client. */
    fun interfaceType(network: Network): Int {
        val caps = connectivity.getNetworkCapabilities(network)
            ?: return connective.libbox.Libbox.InterfaceTypeOther
        return when {
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ->
                connective.libbox.Libbox.InterfaceTypeWIFI
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ->
                connective.libbox.Libbox.InterfaceTypeCellular
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ->
                connective.libbox.Libbox.InterfaceTypeEthernet
            else -> connective.libbox.Libbox.InterfaceTypeOther
        }
    }

    private fun pushInterfaceUpdate() {
        val listener = libboxListener ?: return
        val network = defaultNetwork ?: return
        try {
            val props = connectivity.getLinkProperties(network) ?: return
            val caps = connectivity.getNetworkCapabilities(network)
            val ifName = props.interfaceName ?: return
            val ni = try {
                java.net.NetworkInterface.getByName(ifName)
            } catch (_: Exception) {
                null
            }
            val index = ni?.index ?: 0
            val expensive = caps?.hasCapability(
                NetworkCapabilities.NET_CAPABILITY_NOT_METERED,
            ) != true
            val constrained = caps?.hasCapability(
                NetworkCapabilities.NET_CAPABILITY_NOT_RESTRICTED,
            ) != true
            try {
                listener.updateDefaultInterface(ifName, index, expensive, constrained)
                DebugLog.d("Kotlin", "interface update -> libbox if=$ifName idx=$index")
            } catch (e: Exception) {
                DebugLog.w("Kotlin", "updateDefaultInterface FAILED err=${e.message}")
                Log.w(TAG, "updateDefaultInterface: ${e.message}")
            }
        } catch (e: Exception) {
            DebugLog.w("Kotlin", "pushInterfaceUpdate FAILED err=${e.message}")
            Log.w(TAG, "pushInterfaceUpdate: ${e.message}")
        }
    }

    companion object {
        private const val TAG = "ConnectiveNet"
    }
}
