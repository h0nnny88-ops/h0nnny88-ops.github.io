package com.h0nnny88.planner_app

import android.Manifest
import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val planner = Planner(applicationContext)
        planner.createChannels()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "planner/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startTimer" -> {
                        planner.startTimer(
                            title = call.argument<String>("title")!!,
                            startedAt = call.argument<Number>("startedAt")!!.toLong(),
                            endsAt = call.argument<Number>("endsAt")!!.toLong(),
                            dnd = call.argument<Boolean>("dnd")!!,
                        )
                        result.success(null)
                    }
                    "cancelTimer" -> {
                        planner.cancelTimer()
                        result.success(null)
                    }
                    "stopRinging" -> {
                        planner.stopRinging()
                        result.success(null)
                    }
                    "syncReminders" -> {
                        @Suppress("UNCHECKED_CAST")
                        val list = call.arguments as List<Map<String, Any?>>
                        planner.syncReminders(
                            list.map {
                                Reminder(
                                    at = (it["at"] as Number).toLong(),
                                    title = it["title"] as String,
                                    body = it["body"] as String,
                                    weekly = it["weekly"] as Boolean,
                                    until = (it["until"] as Number).toLong(),
                                )
                            },
                        )
                        result.success(null)
                    }
                    "hasDndAccess" -> result.success(planner.hasDndAccess())
                    "openDndSettings" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                        result.success(null)
                    }
                    "hasNotificationAccess" -> result.success(planner.notificationsEnabled())
                    "requestNotificationAccess" -> {
                        requestNotifications()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestNotifications() {
        val prefs = getPreferences(MODE_PRIVATE)
        val asked = prefs.getBoolean("askedNotifications", false)
        val canPrompt = Build.VERSION.SDK_INT >= 33 &&
            (!asked || shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))
        if (canPrompt) {
            prefs.edit().putBoolean("askedNotifications", true).apply()
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        } else if (Build.VERSION.SDK_INT >= 26) {
            // 이미 거부된 경우 시스템 창이 뜨지 않으므로 설정 화면으로 보낸다.
            startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
            )
        }
    }
}
