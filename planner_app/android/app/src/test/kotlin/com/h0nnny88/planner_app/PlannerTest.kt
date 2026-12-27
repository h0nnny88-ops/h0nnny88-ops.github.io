package com.h0nnny88.planner_app

import android.app.AlarmManager
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class PlannerTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val nm = context.getSystemService(NotificationManager::class.java)
    private val am = context.getSystemService(AlarmManager::class.java)
    private val planner = Planner(context)
    private val now = System.currentTimeMillis()
    private val week = 7 * 24 * 3600_000L

    @Before
    fun setUp() {
        shadowOf(nm).setNotificationPolicyAccessGranted(true)
        nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALL)
        planner.createChannels()
    }

    private fun send(action: String, index: Int = -1) =
        AlarmReceiver().onReceive(context, Intent(action).putExtra("index", index))

    private fun posted(id: Int): Notification? = shadowOf(nm).getNotification(id)

    @Test
    fun timerTurnsDndOnAndAlarmTurnsItOffAndRings() {
        planner.startTimer("공부", now, now + 60_000, dnd = true)
        assertEquals(NotificationManager.INTERRUPTION_FILTER_PRIORITY, nm.currentInterruptionFilter)
        assertEquals(now + 60_000, am.nextAlarmClock.triggerTime)
        assertNotNull(posted(Planner.ID_RUNNING))

        send(Planner.ACTION_TIMER)
        assertEquals(NotificationManager.INTERRUPTION_FILTER_ALL, nm.currentInterruptionFilter)
        assertNull(posted(Planner.ID_RUNNING))
        val ring = posted(Planner.ID_ALARM)!!
        assertEquals(Planner.CH_ALARM, ring.channelId)
        assertTrue(ring.flags and Notification.FLAG_INSISTENT != 0)

        send(Planner.ACTION_STOP)
        assertNull(posted(Planner.ID_ALARM))
    }

    @Test
    fun cancelRestoresPreviousDndAndRemovesAlarm() {
        nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALARMS)
        planner.startTimer("공부", now, now + 60_000, dnd = true)
        planner.cancelTimer()
        assertEquals(NotificationManager.INTERRUPTION_FILTER_ALARMS, nm.currentInterruptionFilter)
        assertTrue(shadowOf(am).scheduledAlarms.isEmpty())
        send(Planner.ACTION_TIMER) // 늦게 도착한 알람은 무시
        assertNull(posted(Planner.ID_ALARM))
    }

    @Test
    @Config(sdk = [35])
    fun android15AlwaysReleasesOwnDndRule() {
        nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALARMS)
        planner.startTimer("공부", now, now + 60_000, dnd = true)
        planner.cancelTimer()
        assertEquals(NotificationManager.INTERRUPTION_FILTER_ALL, nm.currentInterruptionFilter)
    }

    @Test
    fun withoutDndAccessTimerStillWorks() {
        shadowOf(nm).setNotificationPolicyAccessGranted(false)
        planner.startTimer("공부", now, now + 60_000, dnd = true)
        send(Planner.ACTION_TIMER)
        assertNotNull(posted(Planner.ID_ALARM))
    }

    @Test
    fun weeklyReminderReschedulesItself() {
        planner.syncReminders(listOf(Reminder(now - 1000, "운동", "07:00", weekly = true, until = 0)))
        send(Planner.ACTION_REMINDER, 0)
        assertNotNull(posted(Planner.ID_REMINDER_BASE))
        assertTrue(planner.loadReminders()[0].at in (now + week - 2 * 3600_000L)..(now + week + 2 * 3600_000L))
        assertEquals(1, shadowOf(am).scheduledAlarms.size)
    }

    @Test
    fun reminderStopsAfterUntilAndOneShotDoesNotRepeat() {
        planner.syncReminders(
            listOf(
                Reminder(now - 1000, "a", "", weekly = true, until = now + 1000),
                Reminder(now - 1000, "b", "", weekly = false, until = 0),
            ),
        )
        shadowOf(am).scheduledAlarms.clear()
        am.cancelAll()
        send(Planner.ACTION_REMINDER, 0)
        send(Planner.ACTION_REMINDER, 1)
        assertTrue(shadowOf(am).scheduledAlarms.isEmpty())
    }

    @Test
    fun syncReplacesOldReminders() {
        val r = Reminder(now + 60_000, "a", "", weekly = true, until = 0)
        planner.syncReminders(listOf(r, r, r))
        assertEquals(3, shadowOf(am).scheduledAlarms.size)
        planner.syncReminders(listOf(r))
        assertEquals(1, shadowOf(am).scheduledAlarms.size)
    }

    @Test
    fun bootRingsForTimerThatEndedWhilePoweredOff() {
        planner.startTimer("공부", now - 120_000, now - 60_000, dnd = true)
        send(Intent.ACTION_BOOT_COMPLETED)
        assertNotNull(posted(Planner.ID_ALARM))
        assertEquals(NotificationManager.INTERRUPTION_FILTER_ALL, nm.currentInterruptionFilter)
    }
}
