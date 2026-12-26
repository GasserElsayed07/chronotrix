package com.mangawy.chronotrix

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import kotlin.math.abs

/**
 * A small watch that floats over other apps.
 *
 * Tap it to open the dial. Drag it to move it. Android only allows this
 * after the user turns on "Display over other apps", and the watch is
 * removed if that permission goes away.
 *
 * The ring is drawn at 32x32 and scaled up without smoothing, so the
 * edges stay blocky. The picture in the middle is the same Material
 * icon the dial uses, drawn at the center of the bubble.
 */
object OmnitrixBubble {
    private const val TAG = "Chronotrix"
    private var windowManager: WindowManager? = null
    private var view: View? = null
    private var layout: WindowManager.LayoutParams? = null

    fun sync(context: Context) {
        val app = context.applicationContext
        if (!StatusPrefs.isBubbleEnabled(app) || !Settings.canDrawOverlays(app)) {
            hide(app)
            return
        }
        if (view == null) show(app) else refresh(app)
    }

    /** Redraws the core so the bubble shows the state just saved. */
    fun refresh(context: Context) {
        val bubble = view as? PixelWatchView ?: return
        val snapshot = StatusPrefs.read(context.applicationContext)
        bubble.showState(snapshot.state, snapshot.icon)
    }

    @SuppressLint("ClickableViewAccessibility")
    fun show(context: Context) {
        val app = context.applicationContext
        if (view != null) return
        if (!Settings.canDrawOverlays(app)) return
        val manager = app.getSystemService(WindowManager::class.java)
        val (startX, startY) = StatusPrefs.bubblePosition(app)
        val size = (56 * app.resources.displayMetrics.density).toInt()
        val params =
            WindowManager.LayoutParams(
                size,
                size,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = startX
                y = startY
            }
        val snapshot = StatusPrefs.read(app)
        val bubble =
            PixelWatchView(app, snapshot.state, snapshot.icon).apply {
                setOnTouchListener(DragListener(app, params, manager))
            }
        try {
            manager.addView(bubble, params)
        } catch (error: Exception) {
            Log.w(TAG, "Could not show the bubble", error)
            return
        }
        windowManager = manager
        view = bubble
        layout = params
    }

    fun hide(context: Context) {
        val bubble = view ?: return
        try {
            windowManager?.removeView(bubble)
        } catch (error: Exception) {
            Log.w(TAG, "Could not hide the bubble", error)
        }
        view = null
        layout = null
        windowManager = null
    }

    private class DragListener(
        private val context: Context,
        private val params: WindowManager.LayoutParams,
        private val manager: WindowManager,
    ) : View.OnTouchListener {
        private var downRawX = 0f
        private var downRawY = 0f
        private var downX = 0
        private var downY = 0
        private var moved = false

        override fun onTouch(v: View, event: MotionEvent): Boolean {
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    downRawX = event.rawX
                    downRawY = event.rawY
                    downX = params.x
                    downY = params.y
                    moved = false
                    return true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - downRawX).toInt()
                    val dy = (event.rawY - downRawY).toInt()
                    if (abs(dx) > 8 || abs(dy) > 8) moved = true
                    params.x = downX + dx
                    params.y = downY + dy
                    manager.updateViewLayout(v, params)
                    return true
                }
                MotionEvent.ACTION_UP -> {
                    StatusPrefs.setBubblePosition(context, params.x, params.y)
                    if (!moved) openDial(context)
                    return true
                }
            }
            return false
        }
    }

    private fun openDial(context: Context) {
        // A separate, see-through screen. Opening MainActivity would show
        // the home page for a moment when the dial closes.
        val intent =
            Intent(context, OmnitrixActivity::class.java).apply {
                flags =
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_NO_ANIMATION
            }
        context.startActivity(intent)
    }
}

/**
 * 32x32 purple watch, scaled up with hard edges.
 *
 * The mark in the middle is drawn afterwards, at the real center of the
 * view. Stamping it into this bitmap put an odd-width picture one pixel
 * left of the ring.
 */
private class PixelWatchView(
    context: Context,
    initialSlug: String,
    initialIcon: Int,
) : View(context) {
    private var slug: String = initialSlug
    private var customIcon: Int = initialIcon
    private val bitmap = drawWatch(32)
    private val paint = Paint().apply { isFilterBitmap = false }
    private val iconPaint =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFFE9D5FF.toInt()
            textAlign = Paint.Align.CENTER
            typeface = Typeface.createFromAsset(context.assets, ICON_FONT)
        }
    private val iconBounds = Rect()

    fun showState(next: String, icon: Int) {
        if (next == slug && icon == customIcon) return
        slug = next
        customIcon = icon
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        canvas.drawBitmap(bitmap, null, android.graphics.Rect(0, 0, width, height), paint)
        val mark = if (customIcon != 0) String(Character.toChars(customIcon)) else iconFor(slug)
        iconPaint.textSize = width.coerceAtMost(height) * 0.46f
        iconPaint.getTextBounds(mark, 0, mark.length, iconBounds)
        canvas.drawText(
            mark,
            width / 2f,
            height / 2f - iconBounds.exactCenterY(),
            iconPaint,
        )
    }

    private fun drawWatch(size: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val pixels = IntArray(size * size)
        // Pixel 0 sits on the left edge. The middle of the bitmap is
        // between the two central pixels, not on pixel size/2.
        val center = (size - 1) / 2.0
        val purple = 0xFFA855F7.toInt()
        val deep = 0xFF6D28D9.toInt()
        val black = 0xFF120818.toInt()
        for (y in 0 until size) {
            for (x in 0 until size) {
                val dx = x - center
                val dy = y - center
                val distance = dx * dx + dy * dy
                val color =
                    when {
                        distance > 15 * 15 -> 0x00000000
                        distance > 12 * 12 -> if ((x + y) % 2 == 0) purple else deep
                        distance > 10 * 10 -> black
                        distance > 4 * 4 -> deep
                        else -> black
                    }
                pixels[y * size + x] = color
            }
        }
        bitmap.setPixels(pixels, 0, size, 0, 0, size, size)
        return bitmap
    }
}

/**
 * The same pictures as iconForState in lib/ui/omnitrix_page.dart.
 * The numbers are the Material Icons code points.
 */
private fun iconFor(slug: String): String {
    val code =
        when (slug) {
            "work" -> 0xE6F4
            "personal_projects" -> 0xE369
            "praying" -> 0xF0636
            "eating" -> 0xE532
            "with_friends" -> 0xE2EE
            "mashawer" -> 0xE1E1
            "studying" -> 0xE3DD
            "college" -> 0xE559
            "training" -> 0xE28D
            "sleep" -> 0xE0D7
            "free" -> 0xE178
            "other" -> 0xE402
            else -> 0xE163
        }
    return String(Character.toChars(code))
}

private const val ICON_FONT = "fonts/MaterialIcons-Regular.otf"
