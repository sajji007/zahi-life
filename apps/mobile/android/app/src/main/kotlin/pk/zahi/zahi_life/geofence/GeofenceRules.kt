package pk.zahi.zahi_life.geofence

import java.util.Calendar

/**
 * Mirror of lib/features/places/geofence_policy.dart. Returns null when the alert
 * should be shown, otherwise the suppression reason. Pure logic (unit-testable).
 */
object GeofenceRules {
    const val DUPLICATE_WINDOW_MS = 90_000L

    fun check(fence: StoredFence, nowMs: Long, cal: Calendar = Calendar.getInstance()): String? {
        if (fence.oneTime && fence.lastTriggered != null) return "already_triggered"
        cal.timeInMillis = nowMs
        // Calendar: SUNDAY=1..SATURDAY=7 -> ISO Monday=1..Sunday=7
        val iso = ((cal.get(Calendar.DAY_OF_WEEK) + 5) % 7) + 1
        if (fence.daysMask and (1 shl (iso - 1)) == 0) return "day_not_selected"
        val minute = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        if (fence.windowStart != null || fence.windowEnd != null) {
            val s = fence.windowStart ?: 0
            val e = fence.windowEnd ?: 1439
            val inside = if (s <= e) minute in s..e else (minute >= s || minute <= e)
            if (!inside) return "outside_time_window"
        }
        val last = fence.lastTriggered
        if (last != null) {
            val since = nowMs - last
            if (since < DUPLICATE_WINDOW_MS) return "duplicate"
            if (since < fence.cooldownMin * 60_000L) return "cooldown"
        }
        return null
    }
}
