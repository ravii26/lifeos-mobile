package com.example.lifeos_mobile

import android.app.Activity
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.OpenableColumns
import android.provider.Settings
import com.example.lifeos_mobile.reels.ReelsPauseService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : FlutterActivity() {
    // The PDF chooser's answer goes back here.
    private var pdfResult: MethodChannel.Result? = null
    // The app lock's answer goes back here.
    private var lockResult: MethodChannel.Result? = null
    private var health: HealthChannel? = null

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (health?.onResult(requestCode, resultCode, data) == true) return
        if (requestCode == CONFIRM_LOCK) {
            lockResult?.success(resultCode == Activity.RESULT_OK)
            lockResult = null
            return
        }
        if (requestCode != PICK_PDF) return super.onActivityResult(requestCode, resultCode, data)
        val result = pdfResult ?: return
        pdfResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return result.success(null)
        try {
            val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            } ?: "document.pdf"
            // A private copy: one file, replaced each time.
            val copy = File(cacheDir, "given.pdf")
            contentResolver.openInputStream(uri)!!.use { input -> copy.outputStream().use { input.copyTo(it) } }
            result.success(mapOf("path" to copy.absolutePath, "name" to name))
        } catch (e: Exception) {
            result.error("read", "Could not open that file", null)
        }
    }

    // "ally/system": the battery checks the reminders screen needs. Samsung's
    // battery saver holds back reminders unless Ally is left out of it.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Alarm help, private recordings, and screen on/off times (LifeChannels.kt).
        LifeChannels(this).register(flutterEngine.dartExecutor.binaryMessenger)
        health = HealthChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ally/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "isBatteryUnrestricted" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.M || pm.isIgnoringBatteryOptimizations(packageName))
                }
                "requestBatteryUnrestricted" -> {
                    // The system's own "Allow Ally to always run in the background?" dialog;
                    // falls back to the app's settings page if a phone doesn't offer it.
                    val ok = tryStart(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
                    result.success(ok || tryStart(appDetails()))
                }
                "openAppSettings" -> result.success(tryStart(appDetails()))
                // App lock: the phone's own lock screen (PIN, pattern, fingerprint).
                "lockAvailable" -> result.success((getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isDeviceSecure)
                "confirmLock" -> {
                    val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                    @Suppress("DEPRECATION")
                    val intent = if (km.isDeviceSecure) km.createConfirmDeviceCredentialIntent("Ally", "Unlock to open Ally") else null
                    if (intent == null) return@setMethodCallHandler result.success(true)
                    lockResult?.success(false)
                    lockResult = result
                    try {
                        startActivityForResult(intent, CONFIRM_LOCK)
                    } catch (e: Exception) {
                        lockResult = null
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }
        // "ally/files": Android's own chooser, for a PDF given to Ally.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ally/files").setMethodCallHandler { call, result ->
            if (call.method != "pickPdf") return@setMethodCallHandler result.notImplemented()
            pdfResult?.success(null)
            pdfResult = result
            try {
                startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/pdf"), PICK_PDF)
            } catch (e: Exception) {
                pdfResult = null
                result.error("none", "No file chooser", null)
            }
        }
        // "ally/reels": the pause before Reels and Shorts (You → Pause before Reels).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ally/reels").setMethodCallHandler { call, result ->
            val prefs = getSharedPreferences(ReelsPauseService.PREFS, Context.MODE_PRIVATE)
            when (call.method) {
                "status" -> {
                    val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                    val minutes = if (prefs.getString(ReelsPauseService.DAY, "") == today) prefs.getLong(ReelsPauseService.MILLIS, 0) / 60_000 else 0
                    result.success(mapOf("enabled" to prefs.getBoolean(ReelsPauseService.ENABLED, false), "serviceOn" to reelsServiceOn(), "minutes" to minutes.toInt()))
                }
                "set" -> {
                    prefs.edit()
                        .putBoolean(ReelsPauseService.ENABLED, call.argument<Boolean>("enabled") == true)
                        .putString(ReelsPauseService.LIGHTS_OUT, call.argument<String>("lightsOut") ?: "")
                        .putLong(ReelsPauseService.ALLOWED, 0)
                        .apply()
                    result.success(true)
                }
                "openAccessibilitySettings" -> result.success(tryStart(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)))
                else -> result.notImplemented()
            }
        }
    }

    private fun reelsServiceOn(): Boolean {
        val wanted = ComponentName(this, ReelsPauseService::class.java)
        val on = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        return on.split(':').any { ComponentName.unflattenFromString(it) == wanted }
    }

    companion object {
        private const val PICK_PDF = 4711
        private const val CONFIRM_LOCK = 4733
    }

    private fun appDetails() = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))

    private fun tryStart(intent: Intent): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }
}
