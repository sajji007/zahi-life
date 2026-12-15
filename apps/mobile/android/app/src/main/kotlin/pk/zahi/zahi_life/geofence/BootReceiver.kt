package pk.zahi.zahi_life.geofence

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Geofences are cleared by the OS on reboot and app update; register them again. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, "android.intent.action.QUICKBOOT_POWERON" -> {
                val pending = goAsync()
                GeofenceRegistrar.registerAll(context.applicationContext, GeofenceStore(context)) { pending.finish() }
            }
        }
    }
}
