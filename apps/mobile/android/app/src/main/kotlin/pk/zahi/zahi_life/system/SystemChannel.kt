package pk.zahi.zahi_life.system

import android.app.Activity
import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Device capability checks and settings shortcuts used by reminders and wellness. */
class SystemChannel(private val context: Context, private val activity: Activity) {
    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "pk.zahi.life/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "canScheduleExactAlarms" -> result.success(
                    if (Build.VERSION.SDK_INT >= 31) (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms() else true)
                "isIgnoringBatteryOptimizations" -> {
                    val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(context.packageName))
                }
                "openBatterySettings" -> { openBatterySettings(activity); result.success(null) }
                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= 31) {
                        runCatching {
                            activity.startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}")))
                        }
                    }
                    result.success(null)
                }
                "openAppSettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}")))
                    result.success(null)
                }
                "hasStepSensor" -> result.success(
                    (context.getSystemService(Context.SENSOR_SERVICE) as SensorManager).getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null)
                "todaySteps" -> readTodaySteps { steps -> result.success(steps) }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * TYPE_STEP_COUNTER reports steps since boot. We keep a per-day baseline so the
     * app can show today's steps while open. Background counting is not implemented.
     */
    private fun readTodaySteps(done: (Int?) -> Unit) {
        val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensor = sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) ?: return done(null)
        val prefs: SharedPreferences = context.getSharedPreferences("zl_steps", Context.MODE_PRIVATE)
        val listener = object : SensorEventListener {
            var delivered = false
            override fun onSensorChanged(event: SensorEvent) {
                if (delivered) return
                delivered = true
                sm.unregisterListener(this)
                val total = event.values[0].toLong()
                val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                var day = prefs.getString("day", null)
                var base = prefs.getLong("base", -1)
                if (day != today || base < 0 || total < base) { // new day or device rebooted
                    day = today; base = total
                    prefs.edit().putString("day", day).putLong("base", base).apply()
                }
                done((total - base).toInt())
            }
            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        if (!sm.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL)) done(null)
    }

    companion object {
        fun openBatterySettings(context: Context) {
            val i = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            runCatching { context.startActivity(i) }
        }
    }
}
