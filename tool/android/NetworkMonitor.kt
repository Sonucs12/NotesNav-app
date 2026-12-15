package com.example.notesnav_app

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** One OS callback, no HTTP probes or polling. All Flutter events run on main. */
class NetworkMonitor(context: Context, messenger: BinaryMessenger) : EventChannel.StreamHandler {
    private val manager = context.applicationContext.getSystemService(
        Context.CONNECTIVITY_SERVICE
    ) as ConnectivityManager
    private val channel = EventChannel(messenger, "notesnav/network")
    private val statusChannel = MethodChannel(messenger, "notesnav/network_status")
    private val handler = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var callback: ConnectivityManager.NetworkCallback? = null
    private var last: Boolean? = null

    init {
        channel.setStreamHandler(this)
        statusChannel.setMethodCallHandler { call, result ->
            if (call.method == "isOnline") {
                try { result.success(isOnline()) } catch (e: Exception) {
                    result.error("network_status", e.message, null)
                }
            } else result.notImplemented()
        }
    }

    private fun validated(caps: NetworkCapabilities?): Boolean =
        caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)

    private fun isOnline(): Boolean =
        validated(manager.activeNetwork?.let { manager.getNetworkCapabilities(it) })

    private fun publish(online: Boolean = isOnline()) {
        if (last != online) {
            last = online
            sink?.success(online)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        sink = events
        val listener = object : ConnectivityManager.NetworkCallback() {
            // On API 24+, callbacks refer to the default network. Use the
            // supplied capabilities rather than a potentially stale OS query.
            private var current: Network? = null
            override fun onAvailable(network: Network) {
                handler.post {
                    if (callback !== this) return@post
                    current = network
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) publish()
                }
            }
            override fun onLost(network: Network) {
                handler.post {
                    if (callback !== this) return@post
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) publish()
                    else if (current == network || current == null) {
                        current = null
                        publish(false)
                    }
                }
            }
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                val online = validated(caps)
                handler.post {
                    if (callback !== this) return@post
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) publish()
                    else if (current == network || current == null) {
                        current = network
                        publish(online)
                    }
                }
            }
        }
        callback = listener
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                manager.registerDefaultNetworkCallback(listener)
            } else {
                manager.registerNetworkCallback(
                    NetworkRequest.Builder()
                        .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                        .build(), listener
                )
            }
            publish()
        } catch (e: Exception) {
            events.error("network_monitor", e.message, null)
            stop()
        }
    }

    override fun onCancel(arguments: Any?) = stop()

    private fun stop() {
        val previous = callback
        callback = null
        if (previous != null) {
            try { manager.unregisterNetworkCallback(previous) } catch (_: Exception) {}
        }
        sink = null
        last = null
    }

    fun dispose() {
        stop()
        channel.setStreamHandler(null)
        statusChannel.setMethodCallHandler(null)
    }
}
