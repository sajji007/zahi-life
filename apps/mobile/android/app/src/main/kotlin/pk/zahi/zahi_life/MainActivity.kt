package pk.zahi.zahi_life

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import pk.zahi.zahi_life.geofence.GeofenceChannel
import pk.zahi.zahi_life.system.SystemChannel

/**
 * FlutterFragmentActivity is required by local_auth (biometric prompt).
 * Native channels are registered here; they hold no static references to the activity.
 */
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        GeofenceChannel(applicationContext, this).attach(flutterEngine.dartExecutor.binaryMessenger)
        SystemChannel(applicationContext, this).attach(flutterEngine.dartExecutor.binaryMessenger)
    }
}
