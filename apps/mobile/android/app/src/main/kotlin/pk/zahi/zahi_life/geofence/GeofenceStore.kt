package pk.zahi.zahi_life.geofence

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

data class StoredFence(
    val id: String,
    val lat: Double,
    val lng: Double,
    val radius: Float,
    val transition: String,
    val dwellMs: Int,
    val title: String,
    val message: String,
    val windowStart: Int?,
    val windowEnd: Int?,
    val daysMask: Int,
    val oneTime: Boolean,
    val cooldownMin: Int,
    val lastTriggered: Long?,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id); put("lat", lat); put("lng", lng); put("radius", radius.toDouble())
        put("transition", transition); put("dwellMs", dwellMs); put("title", title); put("message", message)
        put("windowStart", windowStart ?: JSONObject.NULL); put("windowEnd", windowEnd ?: JSONObject.NULL)
        put("daysMask", daysMask); put("oneTime", oneTime); put("cooldownMin", cooldownMin)
        put("lastTriggered", lastTriggered ?: JSONObject.NULL)
    }

    companion object {
        fun fromJson(o: JSONObject) = StoredFence(
            id = o.getString("id"),
            lat = o.getDouble("lat"),
            lng = o.getDouble("lng"),
            radius = o.getDouble("radius").toFloat(),
            transition = o.optString("transition", "enter"),
            dwellMs = o.optInt("dwellMs", 300_000),
            title = o.optString("title", ""),
            message = o.optString("message", ""),
            windowStart = if (o.isNull("windowStart")) null else o.optInt("windowStart"),
            windowEnd = if (o.isNull("windowEnd")) null else o.optInt("windowEnd"),
            daysMask = o.optInt("daysMask", 127),
            oneTime = o.optBoolean("oneTime", false),
            cooldownMin = o.optInt("cooldownMin", 30),
            lastTriggered = if (o.isNull("lastTriggered")) null else o.optLong("lastTriggered"),
        )
    }
}

/**
 * Small SharedPreferences store so the receiver can work without the Flutter
 * engine and fences can be re-registered after reboot. Holds no location history:
 * only the saved place centre the user chose and an event queue without coordinates.
 */
class GeofenceStore(context: Context) {
    private val prefs = context.getSharedPreferences("zl_geofences", Context.MODE_PRIVATE)

    @Synchronized
    fun fences(): List<StoredFence> {
        val arr = JSONArray(prefs.getString(KEY_FENCES, "[]"))
        return (0 until arr.length()).mapNotNull { runCatching { StoredFence.fromJson(arr.getJSONObject(it)) }.getOrNull() }
    }

    @Synchronized
    fun replaceAll(json: String) {
        val incoming = JSONArray(json)
        val old = fences().associateBy { it.id }
        val out = JSONArray()
        for (i in 0 until incoming.length()) {
            val f = StoredFence.fromJson(incoming.getJSONObject(i))
            // keep the newest trigger time known natively (Dart may not have imported it yet)
            val nativeLast = old[f.id]?.lastTriggered
            val merged = if (nativeLast != null && (f.lastTriggered == null || nativeLast > f.lastTriggered)) f.copy(lastTriggered = nativeLast) else f
            out.put(merged.toJson())
        }
        prefs.edit().putString(KEY_FENCES, out.toString()).apply()
    }

    @Synchronized
    fun markTriggered(id: String, at: Long) {
        val updated = JSONArray()
        fences().forEach { f -> updated.put((if (f.id == id) f.copy(lastTriggered = at) else f).toJson()) }
        prefs.edit().putString(KEY_FENCES, updated.toString()).apply()
    }

    @Synchronized
    fun appendEvent(fenceId: String, transition: String, at: Long, delivered: Boolean, reason: String?) {
        val arr = JSONArray(prefs.getString(KEY_EVENTS, "[]"))
        arr.put(JSONObject().apply {
            put("id", UUID.randomUUID().toString()); put("geofenceId", fenceId); put("transition", transition)
            put("at", at); put("delivered", delivered); put("reason", reason ?: JSONObject.NULL)
        })
        // bounded queue
        val trimmed = JSONArray()
        val start = maxOf(0, arr.length() - MAX_EVENTS)
        for (i in start until arr.length()) trimmed.put(arr.get(i))
        prefs.edit().putString(KEY_EVENTS, trimmed.toString()).apply()
    }

    @Synchronized
    fun drainEvents(): String {
        val s = prefs.getString(KEY_EVENTS, "[]") ?: "[]"
        prefs.edit().putString(KEY_EVENTS, "[]").apply()
        return s
    }

    companion object {
        private const val KEY_FENCES = "fences"
        private const val KEY_EVENTS = "events"
        private const val MAX_EVENTS = 200
    }
}
