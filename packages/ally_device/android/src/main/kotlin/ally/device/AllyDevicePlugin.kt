package ally.device

import android.Manifest
import android.app.AlarmManager
import android.content.ContentUris
import android.content.pm.PackageManager
import android.provider.CalendarContract
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.os.Process
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

/**
 * Readings Ally needs in the hourly background job as well as in the app,
 * so they live in a plugin (registered in every Flutter engine) rather than
 * in MainActivity. Nothing is sent anywhere; app names are never read.
 *
 * - screenEvents(hours): when the screen went on and off ([time, on?]),
 *   needs "usage access", null without it.
 * - battery(): level 0-100, charging, and whether battery saver is on.
 * - nextAlarm(): when the next alarm clock rings (ms), or null. Read only;
 *   Ally never sets or changes an alarm itself.
 */
class AllyDevicePlugin : FlutterPlugin {
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "ally/device").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "screenEvents" -> {
                        if (!hasUsageAccess(context)) return@setMethodCallHandler result.success(null)
                        val hours = (call.argument<Int>("hours") ?: 24).coerceIn(1, 24 * 28)
                        val end = System.currentTimeMillis()
                        val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
                        val events = usm.queryEvents(end - hours * 3_600_000L, end)
                        val out = ArrayList<List<Any>>()
                        val e = UsageEvents.Event()
                        while (events.hasNextEvent()) {
                            events.getNextEvent(e)
                            // 15 = screen on, 16 = screen off (Android 9+).
                            if (e.eventType == 15 || e.eventType == 16) out.add(listOf(e.timeStamp, e.eventType == 15))
                        }
                        result.success(out)
                    }
                    "battery" -> {
                        val bm = context.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                        val level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                        val status = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                            ?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
                        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL
                        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(mapOf("level" to level, "charging" to charging, "saver" to pm.isPowerSaveMode))
                    }
                    "maker" -> result.success(Build.MANUFACTURER?.lowercase())
                    // Calendar events between two times, read only ([title, begin, end, allDay, busy]).
                    // Null without the calendar permission. Nothing is changed or sent from here.
                    "calendarEvents" -> {
                        if (context.checkSelfPermission(Manifest.permission.READ_CALENDAR) != PackageManager.PERMISSION_GRANTED) {
                            return@setMethodCallHandler result.success(null)
                        }
                        val from = (call.argument<Number>("from") ?: 0).toLong()
                        val to = (call.argument<Number>("to") ?: 0).toLong()
                        val out = ArrayList<List<Any?>>()
                        try {
                            val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
                                ContentUris.appendId(it, from)
                                ContentUris.appendId(it, to)
                            }.build()
                            val cols = arrayOf(
                                CalendarContract.Instances.TITLE,
                                CalendarContract.Instances.BEGIN,
                                CalendarContract.Instances.END,
                                CalendarContract.Instances.ALL_DAY,
                                CalendarContract.Instances.AVAILABILITY,
                            )
                            context.contentResolver.query(uri, cols, null, null, "${CalendarContract.Instances.BEGIN} ASC")?.use { c ->
                                while (c.moveToNext() && out.size < 60) {
                                    out.add(listOf(c.getString(0) ?: "", c.getLong(1), c.getLong(2), c.getInt(3) == 1, c.getInt(4) != CalendarContract.Instances.AVAILABILITY_FREE))
                                }
                            }
                            result.success(out)
                        } catch (e: Exception) {
                            result.success(null)
                        }
                    }
                    "nextAlarm" -> {
                        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                        result.success(am.nextAlarmClock?.triggerTime)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    private fun hasUsageAccess(context: Context): Boolean {
        val ops = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        @Suppress("DEPRECATION")
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        } else {
            ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }
}
