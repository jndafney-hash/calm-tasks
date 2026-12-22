package com.calmtasks.calm_tasks

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

/**
 * Approximate location for the weather (channel `calm_tasks/location`).
 * One reading when asked, never tracking: the last fix any app got, or
 * one fresh network fix (Android 11+), so it costs next to no battery.
 */
class WeatherLocation(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null

    fun handle(method: String, result: MethodChannel.Result) {
        when (method) {
            "state" -> result.success(state())
            "request" -> {
                if (state() == "on") {
                    result.success("on")
                } else {
                    pending?.success(state())
                    pending = result
                    activity.getSharedPreferences("location", Activity.MODE_PRIVATE)
                        .edit().putBoolean("asked", true).apply()
                    activity.requestPermissions(
                        arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION),
                        REQUEST,
                    )
                }
            }
            "where" -> where(result)
            else -> result.notImplemented()
        }
    }

    /** From MainActivity.onRequestPermissionsResult. */
    fun onPermission(requestCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        pending?.success(state())
        pending = null
        return true
    }

    private fun granted() = ContextCompat.checkSelfPermission(
        activity, Manifest.permission.ACCESS_COARSE_LOCATION,
    ) == PackageManager.PERMISSION_GRANTED

    /** "on", "ask" or "off" (refused for good: only Settings can fix it). */
    private fun state(): String {
        if (granted()) return "on"
        val asked = activity.getSharedPreferences("location", Activity.MODE_PRIVATE)
            .getBoolean("asked", false)
        return if (!asked ||
            activity.shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION)
        ) "ask" else "off"
    }

    @SuppressLint("MissingPermission")
    private fun where(result: MethodChannel.Result) {
        if (!granted()) return result.success(null)
        val lm = activity.getSystemService(LocationManager::class.java)
            ?: return result.success(null)
        val known = listOf(
            LocationManager.NETWORK_PROVIDER,
            LocationManager.PASSIVE_PROVIDER,
            LocationManager.GPS_PROVIDER,
        ).mapNotNull {
            try {
                lm.getLastKnownLocation(it)
            } catch (_: Exception) {
                null
            }
        }.maxByOrNull { it.time }
        val fresh = known != null && System.currentTimeMillis() - known.time < MAX_AGE_MS
        if (fresh || Build.VERSION.SDK_INT < 30 ||
            !lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
        ) {
            return result.success(known?.let(::toMap))
        }
        // One network fix (no GPS), given up after a few seconds.
        var done = false
        val main = Handler(Looper.getMainLooper())
        val cancel = CancellationSignal()
        fun finish(l: Location?) {
            if (done) return
            done = true
            result.success((l ?: known)?.let(::toMap))
        }
        main.postDelayed({ cancel.cancel(); finish(null) }, 8_000)
        try {
            lm.getCurrentLocation(
                LocationManager.NETWORK_PROVIDER, cancel, activity.mainExecutor,
            ) { finish(it) }
        } catch (_: Exception) {
            finish(null)
        }
    }

    private fun toMap(l: Location) = mapOf("lat" to l.latitude, "lon" to l.longitude)

    companion object {
        const val CHANNEL = "calm_tasks/location"
        private const val REQUEST = 42
        private const val MAX_AGE_MS = 3 * 60 * 60 * 1000L
    }
}
