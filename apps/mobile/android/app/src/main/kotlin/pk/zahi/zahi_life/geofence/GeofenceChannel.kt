package pk.zahi.zahi_life.geofence

import android.app.Activity
import android.content.Context
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class GeofenceChannel(private val context: Context, @Suppress("unused") private val activity: Activity) {
    private val store = GeofenceStore(context)

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "pk.zahi.life/geofence").setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> result.success(
                    GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) == ConnectionResult.SUCCESS)
                "locationAccess" -> result.success(GeofenceRegistrar.access(context))
                "sync" -> {
                    val json = call.argument<String>("fences") ?: "[]"
                    runCatching { store.replaceAll(json) }.onFailure { result.error("bad_payload", it.message, null); return@setMethodCallHandler }
                    GeofenceRegistrar.registerAll(context, store) { status -> result.success(status) }
                }
                "drainEvents" -> result.success(store.drainEvents())
                "openBatterySettings" -> { pk.zahi.zahi_life.system.SystemChannel.openBatterySettings(context); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }
}
