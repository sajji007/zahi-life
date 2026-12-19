package pk.zahi.zahi_life.system

import android.app.Activity
import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import pk.zahi.zahi_life.steps.StepTracker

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
                "hasStepSensor" -> result.success(StepTracker.hasSensor(context))
                "todaySteps" -> StepTracker.readOnce(context.applicationContext) { steps -> result.success(steps) }
                "stepHistory" -> result.success(StepTracker.history(context))
                "startStepTracking" -> { StepTracker.start(context); result.success(null) }
                "stopStepTracking" -> { StepTracker.stop(context); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    companion object {
        fun openBatterySettings(context: Context) {
            val i = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            runCatching { context.startActivity(i) }
        }
    }
}
