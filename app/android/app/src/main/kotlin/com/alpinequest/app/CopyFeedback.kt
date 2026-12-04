package com.alpinequest.app

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.widget.TextView
import android.widget.Toast
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Foreground custom toast: native positioning without resizing the map/dialog. */
class CopyFeedback(private val activity: Activity) {
    private var toast: Toast? = null

    @Suppress("DEPRECATION") // Custom toasts remain supported while the app is foreground.
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "sabyrmap/copy_feedback").setMethodCallHandler { call, result ->
            if (call.method != "show") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val message = call.arguments as? String
            if (message.isNullOrBlank()) {
                result.error("invalid_message", "A message is required", null)
                return@setMethodCallHandler
            }
            val density = activity.resources.displayMetrics.density
            fun dp(value: Int) = (value * density + .5f).toInt()
            val label = TextView(activity).apply {
                text = message
                textSize = 16f
                typeface = Typeface.create("sans-serif", Typeface.NORMAL)
                setTextColor(Color.WHITE)
                setPadding(dp(16), dp(8), dp(16), dp(8))
                background = GradientDrawable().apply {
                    setColor(Color.rgb(66, 66, 66))
                    cornerRadius = dp(4).toFloat()
                }
            }
            toast?.cancel()
            toast = Toast(activity).apply {
                duration = Toast.LENGTH_SHORT
                view = label
                // The reference keeps this offset in portrait and landscape;
                // Android's default drops to 60dp in landscape on the tablet.
                setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL, 0, dp(112))
                show()
            }
            result.success(null)
        }
    }

    fun dispose() {
        toast?.cancel()
        toast = null
    }
}
