package com.example.duitku

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar

/**
 * Pengingat harian mencatat pengeluaran.
 *
 * Dijadwalkan dengan AlarmManager (tidak perlu izin alarm tepat waktu; bisa
 * meleset beberapa menit saat HP hemat daya). Setiap kali berbunyi, ia
 * langsung menjadwalkan hari berikutnya. Dipasang ulang setelah HP restart.
 */
object DailyReminder {
    private const val CHANNEL_ID = "duitku_reminder"
    private const val NOTIF_ID = 7302
    private const val REQ = 7303

    private fun prefs(ctx: Context) = NotifQueue.prefs(ctx)

    fun set(ctx: Context, on: Boolean, minutes: Int) {
        prefs(ctx).edit()
            .putBoolean("reminder_on", on)
            .putInt("reminder_minutes", minutes)
            .apply()
        if (on) schedule(ctx, on, minutes) else cancel(ctx)
    }

    /** Pasang ulang sesuai pengaturan tersimpan (dipanggil saat boot / setelah berbunyi). */
    fun reschedule(ctx: Context) {
        val p = prefs(ctx)
        val on = p.getBoolean("reminder_on", false)
        if (on) schedule(ctx, true, p.getInt("reminder_minutes", 21 * 60)) else cancel(ctx)
    }

    private fun pending(ctx: Context): PendingIntent {
        val i = Intent(ctx, ReminderReceiver::class.java)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(ctx, REQ, i, flags)
    }

    private fun schedule(ctx: Context, on: Boolean, minutes: Int) {
        if (!on) return
        val now = Calendar.getInstance()
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (!after(now)) add(Calendar.DAY_OF_YEAR, 1)
        }
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = pending(ctx)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, next.timeInMillis, pi)
            }
        } catch (_: Exception) {}
    }

    private fun cancel(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        try { am.cancel(pending(ctx)) } catch (_: Exception) {}
    }

    fun show(ctx: Context) {
        val en = prefs(ctx).getString("lang", "id") == "en"
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && nm.getNotificationChannel(CHANNEL_ID) == null) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                if (en) "Daily reminder" else "Pengingat harian",
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            ch.description = if (en) "Reminder to log today's spending" else "Pengingat mencatat pengeluaran hari ini"
            nm.createNotificationChannel(ch)
        }
        val open = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
            ?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) flags = flags or PendingIntent.FLAG_IMMUTABLE
        val pi = open?.let { PendingIntent.getActivity(ctx, REQ + 1, it, flags) }

        val title = if (en) "Logged today's spending?" else "Sudah catat pengeluaran hari ini?"
        val text = if (en) "Cash, parking, snacks, ShopeePay in Shopee… tap to add them now."
        else "Tunai, parkir, jajan, ShopeePay di Shopee… ketuk untuk catat sekarang."

        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            Notification.Builder(ctx, CHANNEL_ID) else Notification.Builder(ctx)
        b.setSmallIcon(R.drawable.ic_stat_duitku)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true)
        if (pi != null) b.setContentIntent(pi)
        try { nm.notify(NOTIF_ID, b.build()) } catch (_: Exception) {}
    }
}

/** Dibangunkan AlarmManager: tampilkan pengingat, lalu jadwalkan besok. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent?) {
        DailyReminder.show(ctx)
        DailyReminder.reschedule(ctx)
    }
}
