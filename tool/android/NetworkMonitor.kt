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

/** One OS callback, no HTTP probes or polling. All Flutter events run on main. */
class NetworkMonitor(context: Context, messenger: BinaryMessenger) : EventChannel.StreamHandler {
    private val manager = context.applicationContext.getSystemService(
        Context.CONNECTIVITY_SERVICE
    ) as ConnectivityManager
    private val channel = EventChannel(messenger, "notesnav/network")
    private val handler = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var callback: ConnectivityManager.NetworkCallback? = null
    private var last: Boolean? = null

    init {
        channel.setStreamHandler(this)
    }

    private fun publish() {
        val active = manager.activeNetwork
        val caps = active?.let { manager.getNetworkCapabilities(it) }
        val online = caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        if (last != online) {
            last = online
            sink?.success(online)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        sink = events
        val listener = object : ConnectivityManager.NetworkCallback() {
            private fun changed() {
                handler.post {
                    if (callback === this) publish()
                }
            }
            override fun onAvailable(network: Network) = changed()
            override fun onLost(network: Network) = changed()
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = changed()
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
    }
}
