package com.example.lifeos_mobile.reels

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Shows the pause when Reels or Shorts is on screen in the apps listed in
 * [PauseRules]. Opt-in (turned on from You, then in Android's accessibility
 * settings). It looks only for those views; nothing on screen is read, kept
 * or sent. "Open" always works in one tap.
 */
class ReelsPauseService : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())
    private var overlay: View? = null
    private var focus: AudioFocusRequest? = null
    private var watching = false

    private val prefs: SharedPreferences get() = getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    // While short videos or the pause are on screen: counts time, and takes
    // the pause away when they leave the app or the screen goes off.
    private val tick = object : Runnable {
        override fun run() {
            val inShorts = shortsOnScreen()
            val on = (getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive
            if (inShorts && on) {
                if (overlay == null) count()
                look(inShorts)
            } else if (!stillInApp() || !on) {
                hide()
            }
            if (overlay != null || (inShorts && on)) handler.postDelayed(this, 1000) else watching = false
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (!prefs.getBoolean(ENABLED, false)) return
        val inShorts = shortsOnScreen()
        if (!inShorts) return
        look(true)
        if (!watching) {
            watching = true
            handler.postDelayed(tick, 1000)
        }
    }

    override fun onInterrupt() = hide()

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        hide()
        super.onDestroy()
    }

    private fun stillInApp(): Boolean = rootInActiveWindow?.packageName?.toString() in PauseRules.shortViews.keys

    private fun shortsOnScreen(): Boolean {
        val root = rootInActiveWindow ?: return false
        val app = root.packageName?.toString() ?: return false
        val ids = PauseRules.shortViews[app] ?: return false
        return ids.any { id -> root.findAccessibilityNodeInfosByViewId("$app:id/$id").any { it.isVisibleToUser } }
    }

    private fun look(inShorts: Boolean) {
        if (PauseRules.shouldShow(prefs.getBoolean(ENABLED, false), inShorts, System.currentTimeMillis(), prefs.getLong(ALLOWED, 0), overlay != null)) show()
    }

    private fun count() {
        val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val now = PauseRules.watched(
            PauseRules.Watched(prefs.getString(DAY, "") ?: "", prefs.getLong(MILLIS, 0), prefs.getLong(SEEN, 0)),
            day,
            System.currentTimeMillis(),
        )
        prefs.edit().putString(DAY, now.day).putLong(MILLIS, now.millis).putLong(SEEN, now.lastSeen).apply()
    }

    private fun allow(millis: Long) {
        prefs.edit().putLong(ALLOWED, System.currentTimeMillis() + millis).apply()
        hide()
    }

    private fun show() {
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val minutes = if (prefs.getString(DAY, "") == today) prefs.getLong(MILLIS, 0) / 60_000 else 0

        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.BOTTOM
            setBackgroundColor(Color.parseColor("#F20E0F12"))
            setPadding(dp(24), dp(24), dp(24), dp(48))
            // Taps do not reach the video underneath.
            isClickable = true
        }
        box.addView(text(PauseRules.title(minutes), 26f, "#F5F5F2", bold = true))
        box.addView(text(PauseRules.body(prefs.getString(LIGHTS_OUT, "") ?: ""), 16f, "#A9AAA6"))
        box.addView(button("Open for 10 min", filled = true) { allow(PauseRules.TEN_MILLIS) })
        box.addView(button("Something else for 2 minutes", filled = false) {
            hide()
            packageManager.getLaunchIntentForPackage(packageName)?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        })
        box.addView(button("Open", filled = false) { allow(PauseRules.OPEN_MILLIS) })

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        )
        (getSystemService(Context.WINDOW_SERVICE) as WindowManager).addView(box, params)
        overlay = box
        pauseSound()
    }

    private fun hide() {
        overlay?.let { (getSystemService(Context.WINDOW_SERVICE) as WindowManager).removeView(it) }
        overlay = null
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) focus?.let { audio.abandonAudioFocusRequest(it) }
        focus = null
    }

    // Asking for the sound makes the video underneath pause.
    private fun pauseSound() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
            .build()
        (getSystemService(Context.AUDIO_SERVICE) as AudioManager).requestAudioFocus(request)
        focus = request
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun text(value: String, size: Float, color: String, bold: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        setTextColor(Color.parseColor(color))
        if (bold) typeface = Typeface.DEFAULT_BOLD
        setPadding(0, 0, 0, dp(8))
    }

    private fun button(label: String, filled: Boolean, onTap: () -> Unit) = Button(this).apply {
        text = label
        isAllCaps = false
        textSize = 16f
        stateListAnimator = null
        setTextColor(Color.parseColor(if (filled) "#0E0F12" else "#F5F5F2"))
        background = GradientDrawable().apply {
            cornerRadius = dp(16).toFloat()
            if (filled) setColor(Color.parseColor("#F5F5F2")) else setStroke(dp(1), Color.parseColor("#3A3B40"))
        }
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(56)).apply { topMargin = dp(12) }
        setOnClickListener { onTap() }
    }

    companion object {
        const val PREFS = "ally_reels"
        const val ENABLED = "enabled"
        const val LIGHTS_OUT = "lightsOut"
        const val ALLOWED = "allowedUntil"
        const val DAY = "day"
        const val MILLIS = "millis"
        const val SEEN = "seen"
    }
}
