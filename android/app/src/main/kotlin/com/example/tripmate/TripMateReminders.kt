package com.example.tripmate

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.util.ArrayDeque

/** Local OS delivery state. Account data and passwords never enter this bridge. */
object TripMateReminders {
    private const val STORE = "tripmate_reminders_v1"
    private const val CHANNEL = "tripmate_travel_reminders"
    private const val ACTION_TIME = "com.example.tripmate.REMINDER"
    private const val ACTION_START = "com.example.tripmate.START_GEOFENCES"
    private val main = Handler(Looper.getMainLooper())
    private val work = ArrayDeque<Pair<Context, (Map<String, Any?>) -> Unit>>()
    private var working = false

    private data class Item(
        val key: String, val title: String, val body: String, val tripId: String,
        val kind: String, val at: Long, val latitude: Double, val longitude: Double,
        val radius: Float, val startsAt: Long, val expiresAt: Long,
    ) {
        val fenceId: String get() = digest(key)
        val fingerprint: String get() = digest(JSONArray(listOf(
            key, title, body, tripId, kind, at, latitude, longitude, radius, startsAt, expiresAt
        )).toString())
        fun json() = JSONObject().put("key", key).put("title", title)
            .put("body", body).put("tripId", tripId).put("kind", kind).put("at", at)
            .put("latitude", latitude).put("longitude", longitude).put("radius", radius)
            .put("startsAt", startsAt).put("expiresAt", expiresAt)
    }

    private fun digest(value: String): String = MessageDigest.getInstance("SHA-256")
        .digest(value.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }

    private fun preferences(context: Context) = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
    private fun has(context: Context, permission: String) =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)
    private fun alarm(context: Context) = context.getSystemService(AlarmManager::class.java)

    private fun channel(context: Context) {
        if (Build.VERSION.SDK_INT >= 26) {
            manager(context).createNotificationChannel(NotificationChannel(
                CHANNEL, "Travel reminders", NotificationManager.IMPORTANCE_DEFAULT
            ).apply { description = "Trip activities, dates and arrival reminders" })
        }
    }

    private fun notificationsAllowed(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && !has(context, Manifest.permission.POST_NOTIFICATIONS)) return false
        if (Build.VERSION.SDK_INT >= 24 && !manager(context).areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 26 || manager(context).getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    private fun backgroundAllowed(context: Context) = Build.VERSION.SDK_INT < 29 ||
        has(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION)

    private fun locationEnabled(context: Context): Boolean {
        val location = context.getSystemService(LocationManager::class.java)
        return if (Build.VERSION.SDK_INT >= 28) location.isLocationEnabled else
            location.isProviderEnabled(LocationManager.GPS_PROVIDER) || location.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
    }

    fun status(context: Context): Map<String, Any?> {
        channel(context)
        val prefs = preferences(context)
        return mapOf(
            "supported" to true,
            "notifications" to notificationsAllowed(context),
            "preciseLocation" to has(context, Manifest.permission.ACCESS_FINE_LOCATION),
            "backgroundLocation" to backgroundAllowed(context),
            "locationEnabled" to locationEnabled(context),
            "playServices" to (GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) == ConnectionResult.SUCCESS),
            "exactAlarms" to (Build.VERSION.SDK_INT < 31 || alarm(context).canScheduleExactAlarms()),
            "scheduled" to prefs.getInt("scheduled", 0),
            "geofences" to prefs.getInt("geofences", 0),
            "message" to prefs.getString("message", null),
        )
    }

    private fun parse(value: JSONObject, account: String): Item? {
        val key = value.optString("key")
        val title = value.optString("title").take(100)
        val kind = value.optString("kind")
        if (!key.startsWith("$account|") || key.length > 500 || title.isBlank() || kind !in listOf("time", "location")) return null
        val item = Item(
            key, title, value.optString("body").take(200), value.optString("tripId").take(100), kind,
            value.optLong("at"), value.optDouble("latitude", 0.0), value.optDouble("longitude", 0.0),
            value.optDouble("radius", 200.0).toFloat(), value.optLong("startsAt"), value.optLong("expiresAt")
        )
        if (kind == "location" && (!item.latitude.isFinite() || !item.longitude.isFinite() ||
            item.latitude !in -90.0..90.0 || item.longitude !in -180.0..180.0 || item.radius !in 100f..5000f)) return null
        return item
    }

    private fun items(context: Context): List<Item> {
        val prefs = preferences(context)
        val account = prefs.getString("account", "") ?: ""
        if (account.isEmpty()) return emptyList()
        return try {
            val list = JSONArray(prefs.getString("items", "[]"))
            (0 until list.length()).mapNotNull { parse(list.getJSONObject(it), account) }
        } catch (_: Exception) { emptyList() }
    }

    private fun fired(context: Context): JSONObject = try {
        JSONObject(preferences(context).getString("fired", "{}"))
    } catch (_: Exception) { JSONObject() }

    private fun pending(context: Context, item: Item, start: Boolean = false): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = if (start) ACTION_START else ACTION_TIME
            data = Uri.parse("tripmate-local:${item.fenceId}:${if (start) "start" else "time"}")
            putExtra("key", item.key)
            putExtra("fingerprint", item.fingerprint)
        }
        return PendingIntent.getBroadcast(context, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun fencePending(context: Context): PendingIntent {
        // Play Services must add transition extras; receiver remains non-exported.
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        return PendingIntent.getBroadcast(context, 1,
            Intent(context, GeofenceReceiver::class.java).setAction("com.example.tripmate.GEOFENCE"), flags)
    }

    fun sync(context: Context, account: String, incoming: List<*>, complete: (Map<String, Any?>) -> Unit) {
        require(account.isNotBlank() && account.length <= 100) { "Invalid reminder account" }
        require(incoming.size <= 1000) { "Too many reminders on this device" }
        val app = context.applicationContext
        val previous = items(app)
        val next = incoming.mapNotNull { raw ->
            val map = raw as? Map<*, *> ?: return@mapNotNull null
            parse(JSONObject(map), account)
        }.distinctBy { it.key }
        val prefs = preferences(app)
        val oldAccount = prefs.getString("account", null)
        val marks = if (oldAccount == account) fired(app) else JSONObject()
        val retained = JSONObject()
        next.forEach { item -> if (marks.optString(item.key) == item.fingerprint) retained.put(item.key, item.fingerprint) }
        previous.forEach { item ->
            alarm(app).cancel(pending(app, item))
            alarm(app).cancel(pending(app, item, true))
            if (oldAccount != account || next.none { it.key == item.key }) manager(app).cancel(item.key, 1)
        }
        prefs.edit().putString("account", account).putString("items", JSONArray(next.map { it.json() }).toString())
            .putString("fired", retained.toString()).putString("message", null).commit()
        scheduleTime(app)
        enqueueGeofences(app, complete)
    }

    fun clear(context: Context, complete: (Map<String, Any?>) -> Unit) {
        val app = context.applicationContext
        items(app).forEach { item ->
            alarm(app).cancel(pending(app, item)); alarm(app).cancel(pending(app, item, true))
            manager(app).cancel(item.key, 1)
        }
        preferences(app).edit().clear().commit()
        enqueueGeofences(app, complete)
    }

    private fun schedule(context: Context, item: Item, at: Long, start: Boolean) {
        if (at <= System.currentTimeMillis()) return
        val intent = pending(context, item, start)
        try {
            if (Build.VERSION.SDK_INT < 31 || alarm(context).canScheduleExactAlarms()) {
                alarm(context).setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
            } else {
            // No special permission is silently assumed. The UI exposes exact
            // alarm settings; Android may delay this battery-friendly fallback.
                alarm(context).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
            }
        } catch (_: SecurityException) {
            // A permission can change between checking it and scheduling.
            alarm(context).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        }
    }

    private fun scheduleTime(context: Context) {
        val now = System.currentTimeMillis()
        val marks = fired(context)
        var count = 0
        items(context).forEach { item ->
            if (marks.optString(item.key) == item.fingerprint) return@forEach
            if (item.kind == "time" && item.at > now && notificationsAllowed(context)) {
                schedule(context, item, item.at, false); count++
            } else if (item.kind == "location" && item.startsAt > now && item.expiresAt > now) {
                schedule(context, item, item.startsAt, true)
            }
        }
        preferences(context).edit().putInt("scheduled", count).apply()
    }

    private fun enqueueGeofences(context: Context, complete: (Map<String, Any?>) -> Unit) {
        var replied = false
        val deadline = Runnable {
            if (!replied) {
                replied = true
                complete(status(context) + ("message" to "Arrival alerts are still being registered. Reopen reminder settings to check their status."))
            }
        }
        main.postDelayed(deadline, 7_000)
        work.add(context to { result ->
            main.removeCallbacks(deadline)
            if (!replied) { replied = true; complete(result) }
        })
        if (!working) nextGeofences()
    }

    private fun nextGeofences() {
        val job = work.poll() ?: run { working = false; return }
        working = true
        val (context, callback) = job
        if (GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) != ConnectionResult.SUCCESS) {
            preferences(context).edit().putInt("geofences", 0).apply()
            callback(status(context) + ("message" to "Arrival alerts require Google Play services on this Android phone."))
            nextGeofences()
            return
        }
        val client = LocationServices.getGeofencingClient(context)
        var done = false
        fun finish(message: String?, count: Int) {
            if (done) return
            done = true
            preferences(context).edit().putString("message", message).putInt("geofences", count).apply()
            callback(status(context))
            nextGeofences()
        }
        // Queue ordering prevents an older removal from deleting newer fences.
        try { client.removeGeofences(fencePending(context)).addOnCompleteListener {
            if (!it.isSuccessful) {
                finish("Arrival alerts could not refresh. Check Google Play services and try again.", 0)
                return@addOnCompleteListener
            }
            val now = System.currentTimeMillis()
            val marks = fired(context)
            val ready = items(context).filter { it.kind == "location" &&
                it.startsAt <= now && it.expiresAt > now && marks.optString(it.key) != it.fingerprint }
            if (ready.isEmpty()) { finish(null, 0); return@addOnCompleteListener }
            if (!notificationsAllowed(context) || !has(context, Manifest.permission.ACCESS_FINE_LOCATION) ||
                !backgroundAllowed(context) || !locationEnabled(context)) {
                finish("Arrival alerts need notifications, precise location and Allow all the time location access.", 0)
                return@addOnCompleteListener
            }
            if (GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) != ConnectionResult.SUCCESS) {
                finish("Arrival alerts require Google Play services on this Android phone.", 0)
                return@addOnCompleteListener
            }
            val selected = ready.sortedBy { it.expiresAt }.take(100)
            val request = GeofencingRequest.Builder().setInitialTrigger(GeofencingRequest.INITIAL_TRIGGER_ENTER)
                .addGeofences(selected.map { item -> Geofence.Builder()
                    .setRequestId(item.fenceId).setCircularRegion(item.latitude, item.longitude, item.radius)
                    .setExpirationDuration(item.expiresAt - now).setTransitionTypes(Geofence.GEOFENCE_TRANSITION_ENTER)
                    .setNotificationResponsiveness(60_000).build() }).build()
            try {
                client.addGeofences(request, fencePending(context)).addOnSuccessListener {
                    finish(if (ready.size > 100) "Android supports 100 arrival alerts; the nearest trip end dates are active." else null, selected.size)
                }.addOnFailureListener {
                    finish("Arrival alerts could not start. Check phone location settings and try again.", 0)
                }
            } catch (_: SecurityException) {
                finish("Location permission changed. Enable it in reminder settings to restore arrival alerts.", 0)
            }
        } } catch (_: Exception) { finish("Arrival alerts could not refresh. Check location permission and try again.", 0) }
    }

    fun restore(context: Context, complete: () -> Unit) {
        val app = context.applicationContext
        try { scheduleTime(app); enqueueGeofences(app) { complete() } }
        catch (_: Exception) { complete() }
    }

    fun receiveAlarm(context: Context, intent: Intent, complete: () -> Unit) {
        if (intent.action == ACTION_START) { restore(context, complete); return }
        if (intent.action != ACTION_TIME) { complete(); return }
        val key = intent.getStringExtra("key")
        val item = items(context).firstOrNull { it.key == key }
        if (item != null && item.kind == "time" && item.fingerprint == intent.getStringExtra("fingerprint") &&
            item.at <= System.currentTimeMillis()) deliver(context, item)
        complete()
    }

    fun receiveFence(context: Context, intent: Intent, complete: () -> Unit) {
        val event = GeofencingEvent.fromIntent(intent)
        if (event?.hasError() == true) {
            preferences(context).edit().putInt("geofences", 0)
                .putString("message", "Arrival monitoring paused. Check phone location settings and refresh your reminders.").apply()
            complete(); return
        }
        if (event == null || event.geofenceTransition != Geofence.GEOFENCE_TRANSITION_ENTER) {
            complete(); return
        }
        val ids = event.triggeringGeofences?.map { it.requestId }?.toSet() ?: emptySet()
        val now = System.currentTimeMillis()
        items(context).filter { it.kind == "location" && it.fenceId in ids &&
            now >= it.startsAt && now < it.expiresAt }.forEach { deliver(context, it) }
        // Delivered fences are removed, and Android cannot repeat the same alert.
        enqueueGeofences(context.applicationContext) { complete() }
    }

    private fun deliver(context: Context, item: Item) {
        if (!notificationsAllowed(context)) return
        val marks = fired(context)
        if (marks.optString(item.key) == item.fingerprint) return
        channel(context)
        val open = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            data = Uri.parse("tripmate-local:open:${item.fenceId}")
            putExtra("tripmate_trip_id", item.tripId)
        }
        val content = PendingIntent.getActivity(context, 0, open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
        val notification = builder.setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(item.title).setContentText(item.body)
            .setStyle(Notification.BigTextStyle().bigText(item.body))
            .setContentIntent(content).setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setCategory(Notification.CATEGORY_REMINDER).build()
        try { manager(context).notify(item.key, 1, notification) }
        catch (_: SecurityException) { return }
        marks.put(item.key, item.fingerprint)
        val remaining = items(context).count { it.kind == "time" && it.at > System.currentTimeMillis() &&
            marks.optString(it.key) != it.fingerprint }
        preferences(context).edit().putString("fired", marks.toString()).putInt("scheduled", remaining).commit()
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        TripMateReminders.receiveAlarm(context, intent) { pending.finish() }
    }
}

class GeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        TripMateReminders.receiveFence(context, intent) { pending.finish() }
    }
}

class ReminderRestoreReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
                AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)) return
        val pending = goAsync()
        TripMateReminders.restore(context) { pending.finish() }
    }
}
