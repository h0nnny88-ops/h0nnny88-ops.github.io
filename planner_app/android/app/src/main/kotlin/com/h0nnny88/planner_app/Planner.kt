package com.h0nnny88.planner_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

data class Reminder(
    val at: Long,
    val title: String,
    val body: String,
    val weekly: Boolean,
    val until: Long, // 0이면 제한 없음
)

/**
 * 타이머 종료 알람, 할 일 알림, 방해금지 모드를 담당한다.
 * 앱 프로세스가 죽어 있어도 AlarmManager -> AlarmReceiver 경로로 동작하도록
 * 필요한 상태는 모두 SharedPreferences에 저장한다.
 */
class Planner(private val context: Context) {
    private val prefs = context.getSharedPreferences("planner_native", Context.MODE_PRIVATE)
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)

    fun createChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        val alarmSound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        notifications.createNotificationChannels(
            listOf(
                NotificationChannel(CH_RUNNING, "진행 중인 타이머", NotificationManager.IMPORTANCE_LOW),
                NotificationChannel(CH_REMINDER, "할 일 알림", NotificationManager.IMPORTANCE_HIGH),
                NotificationChannel(CH_ALARM, "목표 시간 알람", NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(
                        alarmSound,
                        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
                    )
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 600, 400, 600)
                },
            ),
        )
    }

    // ------------------------------------------------------------ 타이머

    fun startTimer(title: String, startedAt: Long, endsAt: Long, dnd: Boolean) {
        stopRinging()
        prefs.edit()
            .putString("timerTitle", title)
            .putLong("timerStartedAt", startedAt)
            .putLong("timerEndsAt", endsAt)
            .apply()
        if (dnd) enableDnd()
        scheduleTimer()
    }

    private fun scheduleTimer() {
        val title = prefs.getString("timerTitle", null) ?: return
        val startedAt = prefs.getLong("timerStartedAt", 0)
        val endsAt = prefs.getLong("timerEndsAt", 0)
        if (endsAt > 0) {
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(endsAt, openApp()), timerIntent())
        }
        val n = builder(CH_RUNNING)
            .setContentTitle(title)
            .setContentText(if (endsAt > 0) "목표까지 남은 시간" else "시간 측정 중")
            .setOngoing(true)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setWhen(if (endsAt > 0) endsAt else startedAt)
            .setChronometerCountDown(endsAt > 0)
        notifications.notify(ID_RUNNING, n.build())
    }

    fun cancelTimer() {
        alarms.cancel(timerIntent())
        clearTimer()
    }

    private fun clearTimer() {
        prefs.edit().remove("timerTitle").remove("timerStartedAt").remove("timerEndsAt").apply()
        notifications.cancel(ID_RUNNING)
        restoreDnd()
    }

    fun onTimerFinished() {
        val title = prefs.getString("timerTitle", null) ?: return
        clearTimer() // 방해금지를 먼저 풀어야 알람이 들린다
        createChannels()
        val stop = PendingIntent.getBroadcast(
            context, 1, Intent(context, AlarmReceiver::class.java).setAction(ACTION_STOP), FLAGS,
        )
        @Suppress("DEPRECATION")
        val n = builder(CH_ALARM)
            .setContentTitle("목표 시간 달성!")
            .setContentText(title)
            .setCategory(Notification.CATEGORY_ALARM)
            .setAutoCancel(true)
            .addAction(Notification.Action.Builder(null, "알람 끄기", stop).build())
        if (Build.VERSION.SDK_INT >= 26) {
            n.setTimeoutAfter(RING_LIMIT_MS)
        } else {
            @Suppress("DEPRECATION")
            n.setPriority(Notification.PRIORITY_MAX)
                .setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM))
        }
        // 확인할 때까지 소리를 반복한다 (최대 RING_LIMIT_MS).
        notifications.notify(ID_ALARM, n.build().apply { flags = flags or Notification.FLAG_INSISTENT })
    }

    fun stopRinging() = notifications.cancel(ID_ALARM)

    // ------------------------------------------------------------ 방해금지

    fun hasDndAccess() = notifications.isNotificationPolicyAccessGranted

    private fun enableDnd() {
        if (!hasDndAccess() || prefs.getBoolean("dndOn", false)) return
        prefs.edit()
            .putBoolean("dndOn", true)
            .putInt("dndPrevious", notifications.currentInterruptionFilter)
            .apply()
        // PRIORITY: 사용자가 시스템에서 허용해 둔 예외(즐겨찾는 연락처 등)는 유지된다.
        notifications.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
    }

    private fun restoreDnd() {
        if (!prefs.getBoolean("dndOn", false)) return
        val previous = prefs.getInt("dndPrevious", NotificationManager.INTERRUPTION_FILTER_ALL)
        prefs.edit().remove("dndOn").remove("dndPrevious").apply()
        if (!hasDndAccess()) return
        // Android 15+에서는 이 호출이 앱 전용 규칙만 켜고 끄므로, ALL로 두면
        // 사용자가 직접 켠 방해금지는 그대로 유지된다. 이전 버전은 원래 값으로 복원한다.
        val filter = if (Build.VERSION.SDK_INT >= 35 ||
            previous == NotificationManager.INTERRUPTION_FILTER_UNKNOWN
        ) {
            NotificationManager.INTERRUPTION_FILTER_ALL
        } else {
            previous
        }
        notifications.setInterruptionFilter(filter)
    }

    // ------------------------------------------------------------ 할 일 알림

    fun syncReminders(list: List<Reminder>) {
        loadReminders().indices.forEach { alarms.cancel(reminderIntent(it)) }
        saveReminders(list)
        list.forEachIndexed { i, r -> schedule(i, r) }
    }

    fun onReminder(index: Int, now: Long = System.currentTimeMillis()) {
        val list = loadReminders().toMutableList()
        val r = list.getOrNull(index) ?: return
        if (r.at > now) return // 동기화 직전에 발송된 이전 알람
        createChannels()
        notifications.notify(
            ID_REMINDER_BASE + index,
            builder(CH_REMINDER).setContentTitle(r.title).setContentText(r.body)
                .setAutoCancel(true).build(),
        )
        list[index] = advance(r, now)
        saveReminders(list)
        schedule(index, list[index])
    }

    /** 다음 발송 시각으로 옮긴다. 반복이 아니면 at=0(완료)으로 표시. */
    private fun advance(r: Reminder, now: Long): Reminder {
        if (!r.weekly) return r.copy(at = 0)
        val c = Calendar.getInstance().apply { timeInMillis = r.at }
        while (c.timeInMillis <= now) c.add(Calendar.DAY_OF_YEAR, 7)
        return r.copy(at = c.timeInMillis)
    }

    private fun schedule(index: Int, r: Reminder) {
        if (r.at == 0L || (r.until != 0L && r.at >= r.until)) return
        val exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
        if (exact) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, r.at, reminderIntent(index))
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, r.at, reminderIntent(index))
        }
    }

    /** 재부팅/앱 업데이트 후 사라진 알람을 다시 등록한다. */
    fun restoreAll(now: Long = System.currentTimeMillis()) {
        createChannels()
        val endsAt = prefs.getLong("timerEndsAt", 0)
        if (prefs.contains("timerTitle")) {
            if (endsAt in 1..now) onTimerFinished() else scheduleTimer()
        }
        val list = loadReminders().map { if (it.at in 1..now) advance(it, now) else it }
        saveReminders(list)
        list.forEachIndexed { i, r -> schedule(i, r) }
    }

    fun loadReminders(): List<Reminder> {
        val a = JSONArray(prefs.getString("reminders", "[]"))
        return (0 until a.length()).map {
            val o = a.getJSONObject(it)
            Reminder(
                o.getLong("at"), o.getString("title"), o.getString("body"),
                o.getBoolean("weekly"), o.getLong("until"),
            )
        }
    }

    private fun saveReminders(list: List<Reminder>) {
        val a = JSONArray()
        list.forEach {
            a.put(
                JSONObject().put("at", it.at).put("title", it.title).put("body", it.body)
                    .put("weekly", it.weekly).put("until", it.until),
            )
        }
        prefs.edit().putString("reminders", a.toString()).apply()
    }

    // ------------------------------------------------------------ 공통

    fun notificationsEnabled() = notifications.areNotificationsEnabled()

    private fun builder(channel: String): Notification.Builder {
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, channel)
        } else {
            Notification.Builder(context)
        }
        return b.setSmallIcon(R.drawable.ic_stat_timer).setContentIntent(openApp())
    }

    private fun openApp() = PendingIntent.getActivity(
        context, 0,
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        FLAGS,
    )

    private fun timerIntent() = PendingIntent.getBroadcast(
        context, 0, Intent(context, AlarmReceiver::class.java).setAction(ACTION_TIMER), FLAGS,
    )

    private fun reminderIntent(index: Int) = PendingIntent.getBroadcast(
        context, index,
        Intent(context, AlarmReceiver::class.java).setAction(ACTION_REMINDER).putExtra("index", index),
        FLAGS,
    )

    companion object {
        const val CH_RUNNING = "running"
        const val CH_REMINDER = "reminder"
        const val CH_ALARM = "alarm"
        const val ID_RUNNING = 1
        const val ID_ALARM = 2
        const val ID_REMINDER_BASE = 1000
        const val ACTION_TIMER = "planner.TIMER_FINISHED"
        const val ACTION_REMINDER = "planner.REMINDER"
        const val ACTION_STOP = "planner.STOP_RINGING"
        const val RING_LIMIT_MS = 2 * 60 * 1000L
        private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    }
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val planner = Planner(context.applicationContext)
        when (intent.action) {
            Planner.ACTION_TIMER -> planner.onTimerFinished()
            Planner.ACTION_REMINDER -> planner.onReminder(intent.getIntExtra("index", -1))
            Planner.ACTION_STOP -> planner.stopRinging()
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> planner.restoreAll()
        }
    }
}
