package com.example.duitku

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val methodName = "duitku/notif"
    private val eventName = "duitku/notif_events"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // "Colekan" ke Dart tiap ada notifikasi baru masuk antrean.
        EventChannel(messenger, eventName).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink) {
                DuitkuNotifListener.onNewItem = { sink.success(1) }
            }
            override fun onCancel(args: Any?) {
                DuitkuNotifListener.onNewItem = null
            }
        })

        MethodChannel(messenger, methodName).setMethodCallHandler { call, result ->
            val ctx = applicationContext
            try {
                when (call.method) {
                    "hasPermission" -> result.success(DuitkuNotifListener.isPermissionGranted(ctx))
                    "requestPermission" -> {
                        openNotifAccess()
                        result.success(true)
                    }
                    "setEnabled" -> {
                        val on = call.argument<Boolean>("on") == true
                        NotifQueue.setEnabled(ctx, on)
                        if (on) {
                            KeepAliveService.start(ctx)
                            if (!DuitkuNotifListener.connected) DuitkuNotifListener.forceRebind(ctx)
                        } else {
                            KeepAliveService.stop(ctx)
                        }
                        result.success(true)
                    }
                    "setReminder" -> {
                        DailyReminder.set(
                            ctx,
                            call.argument<Boolean>("on") == true,
                            call.argument<Int>("minutes") ?: (21 * 60),
                        )
                        result.success(true)
                    }
                                        "setLang" -> {
                        val lang = call.argument<String>("lang") ?: "id"
                        if (NotifQueue.prefs(ctx).getString("lang", "id") != lang) {
                            NotifQueue.prefs(ctx).edit().putString("lang", lang).apply()
                            KeepAliveService.updateLast(ctx, "")
                        }
                        result.success(true)
                    }
                                        "setSources" -> {
                        val list = call.argument<List<String>>("pkgs") ?: emptyList()
                        NotifQueue.setSources(ctx, list)
                        result.success(true)
                    }
                    "readQueue" -> result.success(NotifQueue.readAll(ctx))
                    "ackQueue" -> {
                        NotifQueue.ack(ctx, call.argument<Int>("n") ?: 0)
                        KeepAliveService.updateLast(ctx, "")
                        result.success(true)
                    }
                    "rebind" -> {
                        DuitkuNotifListener.forceRebind(ctx)
                        result.success(true)
                    }
                    "status" -> {
                        val p = NotifQueue.prefs(ctx)
                        result.success(mapOf(
                            "permission" to DuitkuNotifListener.isPermissionGranted(ctx),
                            "connected" to DuitkuNotifListener.connected,
                            "service" to KeepAliveService.running,
                            "battery" to isIgnoringBattery(),
                            "postNotif" to hasPostNotif(),
                            "queue" to NotifQueue.size(ctx),
                            "total" to p.getInt("total", 0),
                            "lastTime" to p.getLong("lastTime", 0L),
                            "lastPkg" to (p.getString("lastPkg", "") ?: ""),
                            "isXiaomi" to isXiaomi(),
                        ))
                    }
                    "requestPostNotif" -> {
                        if (Build.VERSION.SDK_INT >= 33 && !hasPostNotif()) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 41)
                        }
                        result.success(true)
                    }
                    "openBattery" -> {
                        openBattery()
                        result.success(true)
                    }
                    "openAutostart" -> {
                        openAutostart()
                        result.success(true)
                    }
                    "openAppInfo" -> {
                        openAppInfo()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("ERR", e.message, null)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // App dibuka: pastikan layanan & pendengar hidup.
        if (NotifQueue.isEnabled(this)) {
            KeepAliveService.start(this)
            if (!DuitkuNotifListener.connected) DuitkuNotifListener.forceRebind(this)
        }
    }

    override fun onDestroy() {
        DuitkuNotifListener.onNewItem = null
        super.onDestroy()
    }

    // ── helper ────────────────────────────────────────────────

    private fun hasPostNotif(): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun isIgnoringBattery(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private val miuiAutostart = ComponentName(
        "com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity")
    private val miuiBattery = ComponentName(
        "com.miui.powerkeeper", "com.miui.powerkeeper.ui.HiddenAppsConfigActivity")

    private fun exists(cn: ComponentName): Boolean = try {
        packageManager.getActivityInfo(cn, 0)
        true
    } catch (_: Exception) {
        false
    }

    /**
     * true hanya kalau HP benar-benar memakai MIUI/HyperOS (ada menu Autostart).
     * Redmi A3 memakai Android Go, jadi menu ini tidak ada.
     */
    private fun isXiaomi(): Boolean = exists(miuiAutostart)

    private fun tryStart(vararg intents: Intent): Boolean {
        for (i in intents) {
            try {
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(i)
                return true
            } catch (_: Exception) {}
        }
        return false
    }

    private fun appInfoIntent() =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))

    private fun openAppInfo() { tryStart(appInfoIntent()) }

    private fun openNotifAccess() {
        val list = mutableListOf<Intent>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            list.add(Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                DuitkuNotifListener.component(this).flattenToString()))
        }
        list.add(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        tryStart(*list.toTypedArray())
    }

    private fun openBattery() {
        val list = mutableListOf<Intent>()
        if (exists(miuiBattery)) {
            // MIUI / HyperOS: "Penghemat baterai" per app -> pilih "Tanpa batasan"
            list.add(Intent().setComponent(miuiBattery)
                .putExtra("package_name", packageName)
                .putExtra("package_label", "DuitKu"))
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !isIgnoringBattery()) {
            @Suppress("BatteryLife")
            list.add(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:$packageName")))
            list.add(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
        list.add(appInfoIntent())
        tryStart(*list.toTypedArray())
    }

    private fun openAutostart() {
        tryStart(
            Intent().setComponent(miuiAutostart),
            Intent("miui.intent.action.OP_AUTO_START").addCategory(Intent.CATEGORY_DEFAULT),
            appInfoIntent(),
        )
    }
}
