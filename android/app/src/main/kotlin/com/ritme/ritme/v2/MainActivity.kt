package com.ritme.ritme.v2

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val BOOT_CHANNEL = "com.ritme.ritme/boot"
    private val WIDGET_CHANNEL = "com.ritme.ritme/widget"

    companion object {
        var pendingMoodValue: Double? = null
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        // Verberg gevoelige medische/dagboek-schermen in het recent-apps-overzicht
        // en voorkom onbedoelde schermafbeeldingen/opnames.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        createNotificationChannels()
        handleWidgetIntent(intent)
        handleBootRescheduleIntent(intent)
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        handleWidgetIntent(intent)
        handleBootRescheduleIntent(intent)
    }

    private fun handleBootRescheduleIntent(intent: android.content.Intent?) {
        if (intent?.action == BootReceiver.ACTION_RESCHEDULE) {
            Log.i("RitmeMainActivity", "Reschedule intent received, notifying Flutter")
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                MethodChannel(messenger, BOOT_CHANNEL).invokeMethod(
                    "rescheduleNotifications",
                    null,
                )
            }
        }
    }

    private fun handleWidgetIntent(intent: android.content.Intent?) {
        if (intent?.action == QuickCheckInWidget.ACTION_MOOD_SELECTED) {
            val moodValue = intent.getDoubleExtra(QuickCheckInWidget.EXTRA_MOOD_VALUE, 0.0)
            pendingMoodValue = moodValue
            // Notify Flutter side
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                MethodChannel(messenger, WIDGET_CHANNEL).invokeMethod(
                    "onMoodSelected",
                    mapOf("mood" to moodValue)
                )
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Boot receiver channel
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BOOT_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "rescheduleNotifications" -> {
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // Widget channel
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WIDGET_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPendingMood" -> {
                    var value = pendingMoodValue
                    if (value == null) {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        val str = prefs.getString("flutter.pendingMoodValue", null)
                        if (str != null) {
                            value = str.toDoubleOrNull()
                            prefs.edit().remove("flutter.pendingMoodValue").apply()
                        }
                    } else {
                        pendingMoodValue = null
                    }
                    result.success(value)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            // Medication reminders channel
            val medicationChannel = NotificationChannel(
                "medication_reminders",
                "Medicatie herinneringen",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Herinneringen voor medicatie inname"
                enableVibration(true)
                enableLights(true)
            }
            notificationManager.createNotificationChannel(medicationChannel)

            // Daily reminder channel
            val dailyChannel = NotificationChannel(
                "daily_reminder",
                "Dagelijkse herinnering",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Dagelijkse check-in herinnering"
                enableVibration(true)
                enableLights(true)
            }
            notificationManager.createNotificationChannel(dailyChannel)
        }
    }
}
