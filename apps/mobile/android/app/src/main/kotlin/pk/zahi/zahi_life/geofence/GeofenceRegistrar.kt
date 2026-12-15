package pk.zahi.zahi_life.geofence

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices

/** Registers/removes fences with Google Play services GeofencingClient. */
object GeofenceRegistrar {
    const val MAX_FENCES = 90

    fun pendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, GeofenceBroadcastReceiver::class.java).setAction(GeofenceBroadcastReceiver.ACTION)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        return PendingIntent.getBroadcast(context, 7001, intent, flags)
    }

    fun hasFine(context: Context) =
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    fun hasBackground(context: Context) = Build.VERSION.SDK_INT < 29 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED

    fun access(context: Context): String = when {
        !hasFine(context) -> "denied"
        hasBackground(context) -> "always"
        else -> "whileInUse"
    }

    /** Replaces the OS registration with the fences in [store]. Result is reported via [done]. */
    @SuppressLint("MissingPermission")
    fun registerAll(context: Context, store: GeofenceStore, done: (String) -> Unit) {
        val client = LocationServices.getGeofencingClient(context)
        val pi = pendingIntent(context)
        client.removeGeofences(pi).addOnCompleteListener {
            val fences = store.fences().filter { !(it.oneTime && it.lastTriggered != null) }.take(MAX_FENCES)
            if (fences.isEmpty()) { done("cleared"); return@addOnCompleteListener }
            if (!hasFine(context) || !hasBackground(context)) { done("permission_missing"); return@addOnCompleteListener }
            val list = fences.map { f ->
                val type = when (f.transition) {
                    "exit" -> Geofence.GEOFENCE_TRANSITION_EXIT
                    "dwell" -> Geofence.GEOFENCE_TRANSITION_DWELL
                    else -> Geofence.GEOFENCE_TRANSITION_ENTER
                }
                Geofence.Builder()
                    .setRequestId(f.id)
                    .setCircularRegion(f.lat, f.lng, f.radius.coerceIn(100f, 5000f))
                    .setExpirationDuration(Geofence.NEVER_EXPIRE)
                    .setTransitionTypes(type)
                    .setLoiteringDelay(f.dwellMs.coerceAtLeast(60_000))
                    // battery friendly: let the OS batch location checks
                    .setNotificationResponsiveness(120_000)
                    .build()
            }
            val request = GeofencingRequest.Builder()
                .setInitialTrigger(0) // do not fire just because the user is already inside
                .addGeofences(list)
                .build()
            client.addGeofences(request, pi)
                .addOnSuccessListener { done("registered:${list.size}") }
                .addOnFailureListener { e -> done("failed:${e.javaClass.simpleName}") }
        }
    }
}
