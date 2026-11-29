package com.example.lifeos_mobile

import android.Manifest
import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaRecorder
import android.os.Build
import android.os.Process
import android.provider.AlarmClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Three small native helpers for Ally's life features. None of them sends
 * anything anywhere; everything stays on the phone.
 *
 * - "ally/alarm": opens the phone's own clock with an alarm filled in. The
 *   person saves it there; Ally never sets an alarm by itself.
 * - "ally/record": private voice recordings into the app's own folder.
 * - "ally/usage": when the screen went on and off, to learn the real shape of
 *   the day (wake, sleep). Needs "usage access", which the person grants in
 *   Android's settings; nothing about which apps they use is read here.
 */
class LifeChannels(private val activity: Activity) {
    private var recorder: MediaRecorder? = null
    private var recording: File? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "ally/alarm").setMethodCallHandler { call, result ->
            if (call.method != "set") return@setMethodCallHandler result.notImplemented()
            val intent = Intent(AlarmClock.ACTION_SET_ALARM)
                .putExtra(AlarmClock.EXTRA_HOUR, call.argument<Int>("hour") ?: 7)
                .putExtra(AlarmClock.EXTRA_MINUTES, call.argument<Int>("minute") ?: 0)
                .putExtra(AlarmClock.EXTRA_MESSAGE, call.argument<String>("label") ?: "Ally")
                .putExtra(AlarmClock.EXTRA_SKIP_UI, false)
            result.success(tryStart(intent))
        }

        // "ally/calendar": read-only calendar access (OF7, OF12, LN8). The events
        // themselves are read in the ally_device plugin, also in the background.
        MethodChannel(messenger, "ally/calendar").setMethodCallHandler { call, result ->
            val granted = activity.checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED
            when (call.method) {
                "status" -> result.success(granted)
                "ask" -> {
                    if (!granted) activity.requestPermissions(arrayOf(Manifest.permission.READ_CALENDAR), ASK_CALENDAR)
                    result.success(granted)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "ally/record").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), ASK_MIC)
                        return@setMethodCallHandler result.success("needsPermission")
                    }
                    try {
                        stop()
                        val file = File(call.argument<String>("path")!!)
                        file.parentFile?.mkdirs()
                        @Suppress("DEPRECATION")
                        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(activity) else MediaRecorder()
                        r.setAudioSource(MediaRecorder.AudioSource.MIC)
                        r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                        r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                        r.setAudioEncodingBitRate(64_000)
                        r.setAudioSamplingRate(44_100)
                        r.setOutputFile(file.absolutePath)
                        r.prepare()
                        r.start()
                        recorder = r
                        recording = file
                        result.success("recording")
                    } catch (e: Exception) {
                        stop()
                        result.error("record", "Couldn't start recording", null)
                    }
                }
                "stop" -> result.success(stop()?.absolutePath)
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "ally/usage").setMethodCallHandler { call, result ->
            when (call.method) {
                "hasAccess" -> result.success(hasUsageAccess())
                "openSettings" -> result.success(tryStart(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)))
                "screenEvents" -> {
                    if (!hasUsageAccess()) return@setMethodCallHandler result.success(null)
                    val days = (call.argument<Int>("days") ?: 14).coerceIn(1, 28)
                    val end = System.currentTimeMillis()
                    val usm = activity.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
                    val events = usm.queryEvents(end - days * 86_400_000L, end)
                    val out = ArrayList<List<Any>>()
                    val e = UsageEvents.Event()
                    while (events.hasNextEvent()) {
                        events.getNextEvent(e)
                        // 15 = screen on, 16 = screen off (Android 9+). App names are never read.
                        if (e.eventType == 15 || e.eventType == 16) out.add(listOf(e.timeStamp, e.eventType == 15))
                    }
                    result.success(out)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun stop(): File? {
        val r = recorder ?: return null
        recorder = null
        return try {
            r.stop()
            r.release()
            recording
        } catch (e: Exception) {
            r.release()
            recording?.delete()
            null
        } finally {
            recording = null
        }
    }

    private fun hasUsageAccess(): Boolean {
        val ops = activity.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        @Suppress("DEPRECATION")
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), activity.packageName)
        } else {
            ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), activity.packageName)
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun tryStart(intent: Intent): Boolean = try {
        activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    companion object {
        private const val ASK_MIC = 4712
        private const val ASK_CALENDAR = 4713
    }
}
