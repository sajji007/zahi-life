package pk.zahi.zahi_life.geofence

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import pk.zahi.zahi_life.MainActivity
import pk.zahi.zahi_life.R

/** Receives geofence transitions from Play services and shows a local notification. */
class GeofenceBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) return
        val transition = when (event.geofenceTransition) {
            Geofence.GEOFENCE_TRANSITION_ENTER -> "enter"
            Geofence.GEOFENCE_TRANSITION_EXIT -> "exit"
            Geofence.GEOFENCE_TRANSITION_DWELL -> "dwell"
            else -> return
        }
        val store = GeofenceStore(context)
        val byId = store.fences().associateBy { it.id }
        val now = System.currentTimeMillis()
        // Note: the event location is deliberately ignored and never stored.
        for (g in event.triggeringGeofences.orEmpty()) {
            val fence = byId[g.requestId] ?: continue
            val reason = GeofenceRules.check(fence, now)
            if (reason == null) {
                val shown = notify(context, fence)
                store.markTriggered(fence.id, now)
                store.appendEvent(fence.id, transition, now, shown, if (shown) null else "notifications_blocked")
            } else {
                store.appendEvent(fence.id, transition, now, false, reason)
            }
        }
    }

    private fun notify(context: Context, fence: StoredFence): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            return false
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Location reminders", NotificationManager.IMPORTANCE_HIGH))
        }
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("route", "/more/places")
        val pi = PendingIntent.getActivity(context, fence.id.hashCode(), open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_zl)
            .setContentTitle(fence.title)
            .setContentText(fence.message)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        return runCatching {
            NotificationManagerCompat.from(context).notify(notificationId(fence.id), n)
            true
        }.getOrDefault(false)
    }

    companion object {
        const val ACTION = "pk.zahi.zahi_life.GEOFENCE_EVENT"
        const val CHANNEL = "location_reminders"

        /** Negative ids keep geofence alerts apart from reminder ids (always positive). */
        fun notificationId(id: String) = -(id.hashCode() and 0x3FFFFFFF) - 1
    }
}
