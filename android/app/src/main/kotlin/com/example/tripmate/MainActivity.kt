package com.example.tripmate

import android.Manifest
import android.app.AlarmManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null
    private val notificationRequest = 6041
    private val locationRequest = 6042

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripmate/reminders")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "status" -> result.success(TripMateReminders.status(this))
                        "sync" -> TripMateReminders.sync(this,
                            call.argument<String>("accountId") ?: "",
                            call.argument<List<*>>("items") ?: emptyList<Any>()) { result.success(it) }
                        "clear" -> TripMateReminders.clear(this) { result.success(it) }
                        "requestNotificationPermission" -> {
                            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                request(result, arrayOf(Manifest.permission.POST_NOTIFICATIONS), notificationRequest)
                            } else result.success(TripMateReminders.status(this))
                        }
                        "requestLocationPermission" -> {
                            if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
                                request(result, arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION,
                                    Manifest.permission.ACCESS_FINE_LOCATION), locationRequest)
                            } else result.success(TripMateReminders.status(this))
                        }
                        "requestExactAlarmPermission" -> {
                            if (Build.VERSION.SDK_INT >= 31 && !getSystemService(AlarmManager::class.java).canScheduleExactAlarms()) {
                                startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                    Uri.parse("package:$packageName")))
                            }
                            result.success(TripMateReminders.status(this))
                        }
                        "openBackgroundLocationSettings" -> {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")))
                            result.success(TripMateReminders.status(this))
                        }
                        "openNotificationSettings" -> {
                            val settings = if (Build.VERSION.SDK_INT >= 26)
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"))
                            startActivity(settings)
                            result.success(TripMateReminders.status(this))
                        }
                        "openLocationSettings" -> {
                            startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                            result.success(TripMateReminders.status(this))
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: SecurityException) {
                    result.error("permission", "Android permission is required for this reminder setting.", null)
                } catch (_: Exception) {
                    result.error("reminder_settings", "The phone could not update reminder settings.", null)
                }
            }
    }

    private fun request(result: MethodChannel.Result, permissions: Array<String>, code: Int) {
        if (permissionResult != null) {
            result.error("permission_busy", "Complete the open permission request first.", null)
            return
        }
        permissionResult = result
        requestPermissions(permissions, code)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != notificationRequest && requestCode != locationRequest) return
        permissionResult?.success(TripMateReminders.status(this))
        permissionResult = null
    }
}
