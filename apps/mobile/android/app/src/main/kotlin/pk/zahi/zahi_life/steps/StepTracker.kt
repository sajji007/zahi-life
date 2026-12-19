package pk.zahi.zahi_life.steps

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Counts today's steps from the phone's own step counter (TYPE_STEP_COUNTER,
 * which counts since the phone was switched on). A light alarm reads it about
 * every 30 minutes, so steps walked before the app is opened are counted
 * too. Nothing leaves the phone; the app copies the daily totals into its
 * encrypted database when it opens.
 */
object StepTracker {
    private const val PREFS = "zl_steps"
    private const val REQ = 7301

    fun hasSensor(context: Context): Boolean =
        (context.getSystemService(Context.SENSOR_SERVICE) as SensorManager).getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null

    private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    /**
     * Folds one reading of the counter into today's total.
     * - New day: today starts from the last reading (at most ~30 min before midnight).
     * - Counter went down: the phone restarted; keep what was counted and start again.
     */
    @Synchronized
    fun record(context: Context, total: Long): Int {
        val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val day = today()
        var savedDay = p.getString("day", null)
        var base = p.getLong("base", -1)
        var last = p.getLong("last", -1)
        var carried = p.getLong("carried", 0)
        val history = runCatching { JSONObject(p.getString("history", "{}") ?: "{}") }.getOrDefault(JSONObject())
        if (savedDay != day) {
            base = if (last in 0..total) last else total
            carried = 0
            savedDay = day
        } else if (base < 0) {
            base = total
        }
        if (last >= 0 && total < last) { // restarted
            carried += (last - base).coerceAtLeast(0)
            base = 0
        }
        last = total
        val steps = (carried + total - base).coerceAtLeast(0).toInt()
        history.put(day, steps)
        // keep two weeks
        val keys = history.keys().asSequence().toList().sorted()
        for (k in keys.dropLast(14)) history.remove(k)
        p.edit().putString("day", savedDay).putLong("base", base).putLong("last", last).putLong("carried", carried)
            .putString("history", history.toString()).apply()
        return steps
    }

    /** Daily totals for recent days, "yyyy-MM-dd" to steps. */
    fun history(context: Context): Map<String, Int> {
        val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val h = runCatching { JSONObject(p.getString("history", "{}") ?: "{}") }.getOrDefault(JSONObject())
        return h.keys().asSequence().associateWith { h.optInt(it, 0) }
    }

    /** Reads the counter once, then calls [done] (null when there is no sensor or no reading). */
    fun readOnce(context: Context, done: (Int?) -> Unit) {
        val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensor = sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) ?: return done(null)
        val handler = Handler(Looper.getMainLooper())
        val listener = object : SensorEventListener {
            var finished = false
            override fun onSensorChanged(event: SensorEvent) {
                if (finished) return
                finished = true
                sm.unregisterListener(this)
                done(record(context, event.values[0].toLong()))
            }
            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        if (!sm.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL)) return done(null)
        // Some phones only report after the next step: give up after 5 seconds.
        handler.postDelayed({
            if (!listener.finished) {
                listener.finished = true
                sm.unregisterListener(listener)
                done(null)
            }
        }, 5000)
    }

    private fun alarmIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(context, REQ, Intent(context, StepAlarmReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun start(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean("on", true).apply()
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.setInexactRepeating(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_HALF_HOUR,
            AlarmManager.INTERVAL_HALF_HOUR, alarmIntent(context))
    }

    fun stop(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean("on", false).apply()
        (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(alarmIntent(context))
    }

    fun isOn(context: Context): Boolean = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("on", false)
}

/** Wakes every ~30 minutes (inexact, battery friendly) to read the counter. */
class StepAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        StepTracker.readOnce(context.applicationContext) { pending.finish() }
    }
}

/** Starts the step alarm again after the phone restarts, if it was on. */
class StepBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (StepTracker.isOn(context)) StepTracker.start(context)
    }
}
