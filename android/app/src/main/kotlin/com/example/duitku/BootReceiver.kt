package com.example.duitku

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Nyalakan lagi layanan & pengingat harian setelah HP restart atau app di-update. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent?) {
        DailyReminder.reschedule(ctx)
        if (!NotifQueue.isEnabled(ctx)) return
        KeepAliveService.start(ctx)
        DuitkuNotifListener.forceRebind(ctx)
    }
}
