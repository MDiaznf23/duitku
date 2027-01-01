package com.example.duitku

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Pendengar notifikasi milik DuitKu sendiri.
 *
 * Bedanya dengan plugin lama: notifikasi TIDAK dikirim langsung ke Flutter
 * (yang bisa saja sudah mati), tapi ditulis ke [NotifQueue]. Flutter
 * mengambilnya nanti. Kalau Flutter sedang hidup, ia diberi "colekan"
 * lewat [onNewItem] supaya langsung memproses.
 */
class DuitkuNotifListener : NotificationListenerService() {

    companion object {
        @Volatile var connected = false
        @Volatile var lastConnectedAt = 0L

        /** Diisi MainActivity saat Flutter hidup. Dipanggil di main thread. */
        @Volatile var onNewItem: (() -> Unit)? = null

        private val main = Handler(Looper.getMainLooper())

        fun component(ctx: Context) = ComponentName(ctx, DuitkuNotifListener::class.java)

        fun isPermissionGranted(ctx: Context): Boolean {
            val flat = Settings.Secure.getString(ctx.contentResolver, "enabled_notification_listeners")
                ?: return false
            val me = component(ctx)
            return flat.split(":").any {
                val cn = ComponentName.unflattenFromString(it)
                cn != null && cn.packageName == me.packageName && cn.className == me.className
            }
        }

        /**
         * Paksa Android menyambung ulang pendengar. Di MIUI/HyperOS pendengar
         * sering "putus" setelah app dibunuh dan tidak disambung lagi sampai
         * komponennya dimatikan-dinyalakan.
         */
        fun forceRebind(ctx: Context) {
            if (!isPermissionGranted(ctx)) return
            val pm = ctx.packageManager
            val cn = component(ctx)
            try {
                pm.setComponentEnabledSetting(cn,
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                pm.setComponentEnabledSetting(cn,
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            } catch (_: Exception) {}
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                try { NotificationListenerService.requestRebind(cn) } catch (_: Exception) {}
            }
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        connected = true
        lastConnectedAt = System.currentTimeMillis()
        // Pastikan notifikasi tetap (foreground service) ikut hidup.
        if (NotifQueue.isEnabled(this)) KeepAliveService.start(this)
    }

    override fun onListenerDisconnected() {
        connected = false
        super.onListenerDisconnected()
        // Minta disambung lagi secepatnya.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try { NotificationListenerService.requestRebind(component(this)) } catch (_: Exception) {}
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        try {
            handle(sbn)
        } catch (_: Exception) {
            // jangan sampai layanan crash karena satu notifikasi aneh
        }
    }

    private fun handle(sbn: StatusBarNotification) {
        if (!NotifQueue.isEnabled(this)) return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName || pkg == "android") return

        val n = sbn.notification ?: return
        // ringkasan grup berisi teks gabungan -> sumber duplikat
        if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return

        val ex = n.extras ?: return
        val title = NotifQueue.normalize(
            (ex.getCharSequence(Notification.EXTRA_TITLE_BIG)
                ?: ex.getCharSequence(Notification.EXTRA_TITLE))?.toString() ?: "")
        val text = NotifQueue.normalize(collectText(ex))
        if (title.isBlank() && text.isBlank()) return

        // Aplikasi terdaftar: teruskan SEMUA notifikasinya, biar Dart yang
        // memutuskan transaksi atau bukan (dan mencatat yang tak terbaca).
        // Aplikasi lain: hanya yang memuat nominal.
        val registered = NotifQueue.sources(this).contains(pkg)
        if (!registered && !NotifQueue.hasAmount("$title $text")) return

        NotifQueue.add(this, pkg, title, text, sbn.postTime)
        KeepAliveService.updateLast(this, pkg)

        val cb = onNewItem
        if (cb != null) main.post { try { cb() } catch (_: Exception) {} }
    }

    /**
     * Gabungkan semua bagian teks notifikasi. Nominal kadang tidak ada di
     * teks utama, tapi di teks panjang, baris daftar (InboxStyle), sub-teks,
     * atau pesan (MessagingStyle).
     */
    private fun collectText(ex: android.os.Bundle): String {
        val parts = LinkedHashSet<String>()
        fun add(cs: CharSequence?) {
            val s = cs?.toString()?.trim()
            if (!s.isNullOrEmpty()) parts.add(s)
        }
        val shortText = ex.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        val bigText = ex.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString() ?: ""
        // teks panjang biasanya memuat teks pendek; pakai yang lebih lengkap dulu
        if (bigText.length >= shortText.length) {
            add(bigText)
            if (!bigText.contains(shortText)) add(shortText)
        } else {
            add(shortText)
            if (!shortText.contains(bigText)) add(bigText)
        }
        ex.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach { add(it) }
        add(ex.getCharSequence(Notification.EXTRA_SUB_TEXT))
        add(ex.getCharSequence(Notification.EXTRA_SUMMARY_TEXT))
        add(ex.getCharSequence(Notification.EXTRA_INFO_TEXT))
        // MessagingStyle: tiap pesan berupa Bundle dengan kunci "text"
        try {
            @Suppress("DEPRECATION")
            val msgs = ex.getParcelableArray(Notification.EXTRA_MESSAGES)
            msgs?.forEach { m -> if (m is android.os.Bundle) add(m.getCharSequence("text")) }
        } catch (_: Exception) {}
        return parts.joinToString("\n")
    }
}
