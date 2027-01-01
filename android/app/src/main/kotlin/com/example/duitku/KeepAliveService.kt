package com.example.duitku

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Foreground service dengan notifikasi tetap (seperti app VPN).
 *
 * Tujuannya menjaga proses DuitKu tetap hidup supaya MIUI/HyperOS tidak
 * membunuh pendengar notifikasi. Layanan ini juga mengecek apakah
 * pendengar masih tersambung dan menyambungkannya ulang bila putus.
 */
class KeepAliveService : Service() {

    companion object {
        private const val CHANNEL_ID = "duitku_keepalive"
        private const val NOTIF_ID = 7301
        private const val CHECK_MS = 15 * 60 * 1000L // cek tiap 15 menit

        @Volatile var running = false

        fun start(ctx: Context) {
            val i = Intent(ctx, KeepAliveService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) ctx.startForegroundService(i)
                else ctx.startService(i)
            } catch (_: Exception) {
                // Android 12+ bisa menolak start dari latar belakang;
                // akan dicoba lagi saat app dibuka / pendengar tersambung.
            }
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, KeepAliveService::class.java))
        }

        /** Perbarui teks notifikasi tetap dengan transaksi terakhir yang tertangkap. */
        fun updateLast(ctx: Context, pkg: String) {
            if (!running) return
            try {
                val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.notify(NOTIF_ID, build(ctx))
            } catch (_: Exception) {}
        }

        private fun appLabel(ctx: Context, pkg: String): String = try {
            val pm = ctx.packageManager
            val ai: ApplicationInfo = pm.getApplicationInfo(pkg, 0)
            pm.getApplicationLabel(ai).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            pkg
        }

        private fun build(ctx: Context): Notification {
            val p = NotifQueue.prefs(ctx)
            val waiting = NotifQueue.size(ctx)
            val lastPkg = p.getString("lastPkg", null)
            val lastTime = p.getLong("lastTime", 0L)
            val en = p.getString("lang", "id") == "en"

            val text = buildString {
                if (lastPkg != null && lastTime > 0) {
                    val jam = SimpleDateFormat("HH:mm", Locale("id", "ID")).format(Date(lastTime))
                    append(if (en) "Last: " else "Terakhir: ")
                    append("${appLabel(ctx, lastPkg)} • $jam")
                } else {
                    append(if (en) "Waiting for payment notifications" else "Menunggu notifikasi pembayaran")
                }
                if (waiting > 0) {
                    append(if (en) "  •  $waiting not processed (open app)" else "  •  $waiting belum diproses (buka app)")
                }
            }

            val open = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
                ?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            var piFlags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) piFlags = piFlags or PendingIntent.FLAG_IMMUTABLE
            val pi = open?.let { PendingIntent.getActivity(ctx, 0, it, piFlags) }

            @Suppress("DEPRECATION")
            val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                Notification.Builder(ctx, CHANNEL_ID) else Notification.Builder(ctx)

            b.setSmallIcon(R.drawable.ic_stat_duitku)
                .setContentTitle(if (en) "DuitKu is reading notifications" else "DuitKu aktif membaca notifikasi")
                .setContentText(text)
                .setOngoing(true)
                .setShowWhen(false)
                .setOnlyAlertOnce(true)
            if (pi != null) b.setContentIntent(pi)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return b.build()
        }

        private fun ensureChannel(ctx: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL_ID) != null) return
            val ch = NotificationChannel(CHANNEL_ID, "Layanan baca notifikasi", NotificationManager.IMPORTANCE_LOW)
            ch.description = "Notifikasi tetap supaya DuitKu tidak dimatikan sistem"
            ch.setShowBadge(false)
            ch.setSound(null, null)
            ch.enableVibration(false)
            nm.createNotificationChannel(ch)
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val checker = object : Runnable {
        override fun run() {
            checkListener()
            handler.postDelayed(this, CHECK_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel(this)
        goForeground()
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!NotifQueue.isEnabled(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        goForeground()
        handler.removeCallbacks(checker)
        // cek pertama sebentar lagi, lalu berkala
        handler.postDelayed(checker, 5_000L)
        // START_STICKY: kalau sistem membunuh layanan, ia akan dinyalakan lagi.
        return START_STICKY
    }

    private fun goForeground() {
        val n = build(this)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(NOTIF_ID, n)
            }
        } catch (_: Exception) {
            stopSelf()
        }
    }

    private fun checkListener() {
        if (!DuitkuNotifListener.connected && DuitkuNotifListener.isPermissionGranted(this)) {
            DuitkuNotifListener.forceRebind(this)
        }
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // App di-swipe dari recent: nyalakan lagi layanan.
        if (NotifQueue.isEnabled(this)) start(applicationContext)
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        running = false
        handler.removeCallbacks(checker)
        super.onDestroy()
    }
}
