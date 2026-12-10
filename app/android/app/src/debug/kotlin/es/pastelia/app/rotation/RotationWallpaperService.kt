package es.pastelia.app.rotation

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.RectF
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.service.wallpaper.WallpaperService
import android.util.Log
import android.view.Choreographer
import android.view.Display
import android.view.SurfaceHolder
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.util.UUID

/** Shares the displayed frame across the system's home and lock surfaces. */
class RotationWallpaperService : WallpaperService() {
    private val handler = Handler(Looper.getMainLooper())
    private val displays by lazy { getSystemService(DisplayManager::class.java) }
    private val power by lazy { getSystemService(PowerManager::class.java) }
    private val files by lazy { RotationFiles(filesDir) }
    private val surfaces = mutableSetOf<RotationSurface>()
    private val memory = Debug.MemoryInfo()
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val bounds = RectF()
    private var destroying = false
    private var screenOffBroadcast = false
    private var awake: Boolean? = null
    private var restored = false
    private var saved: SavedFrame? = null
    private var bitmap: Bitmap? = null
    private var preview: Bitmap? = null
    private var hadLiveEngine = false
    private var pendingUnlock: Trigger? = null
    private var active: Change? = null
    private var idleSample: Runnable? = null

    private class Trigger(
        val reason: String,
        var readyAt: Long? = null,
    ) {
        val id = UUID.randomUUID().toString()
        var deferred = false

        fun markReady(at: Long) {
            if (readyAt == null) readyAt = at
        }
    }

    private class Change(
        val trigger: Trigger,
        val next: SavedFrame,
        val entry: QueueEntry,
        val image: Bitmap,
    ) {
        var fadeStartedAt: Long? = null
        // A paused fade uses the elapsed time of its last posted frame.
        var fadeClockAt: Long? = null
        var visibleFadeMs = 0L
        var failedPosts = 0
        var duration: Long? = null
        var peakPssKiB = 0

        fun elapsedFade() = fadeClockAt?.let { SystemClock.elapsedRealtime() - it } ?: visibleFadeMs

        fun alpha(elapsed: Long): Int {
            if (trigger.reason == "bootstrap") return 255
            return (elapsed.coerceAtMost(FADE_MS) * 255 / FADE_MS).toInt().coerceAtLeast(1)
        }
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    screenOffBroadcast = true
                    update()
                }
                Intent.ACTION_SCREEN_ON -> {
                    screenOffBroadcast = false
                    update()
                }
                Intent.ACTION_USER_PRESENT -> {
                    Log.d(TAG, "Received ACTION_USER_PRESENT")
                    receiveUnlock()
                }
            }
        }
    }

    private val displayListener = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) = Unit
        override fun onDisplayRemoved(displayId: Int) = Unit
        override fun onDisplayChanged(displayId: Int) {
            if (displayId == Display.DEFAULT_DISPLAY && awake != screenOn()) update()
        }
    }

    override fun onCreate() {
        super.onCreate()
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_USER_PRESENT)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // All three actions are protected. Keyguard can send USER_PRESENT from
            // a privileged system package outside the system UID.
            registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(receiver, filter)
        }
        Log.d(TAG, "Registered USER_PRESENT and screen receiver")
        displays.registerDisplayListener(displayListener, handler)
        update()
    }

    override fun onCreateEngine(): Engine = RotationSurface()

    override fun onDestroy() {
        destroying = true
        unregisterReceiver(receiver)
        displays.unregisterDisplayListener(displayListener)
        active?.let { complete(it, "service_destroyed") }
        pendingUnlock = null
        handler.removeCallbacksAndMessages(null)
        bitmap?.recycle()
        preview?.recycle()
        super.onDestroy()
    }

    private inner class RotationSurface : Engine() {
        private var visible = false
        private var surfaceReady = false
        var presented = false
        val drawable get() = visible && surfaceReady && surfaceHolder.surface.isValid
        val liveDrawable get() = !isPreview && drawable

        override fun onCreate(surfaceHolder: SurfaceHolder) {
            super.onCreate(surfaceHolder)
            surfaces.add(this)
            if (!isPreview) hadLiveEngine = true
            Log.d(TAG, "Engine attached: preview=$isPreview, engines=${surfaces.size}")
        }

        override fun onVisibilityChanged(visible: Boolean) {
            if (this.visible == visible) return
            this.visible = visible
            presented = false
            update()
        }

        override fun onSurfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            super.onSurfaceChanged(holder, format, width, height)
            surfaceReady = width > 0 && height > 0
            update(this)
        }

        override fun onSurfaceRedrawNeeded(holder: SurfaceHolder) = update(this)

        override fun onSurfaceDestroyed(holder: SurfaceHolder) {
            surfaceReady = false
            presented = false
            update()
            super.onSurfaceDestroyed(holder)
        }

        override fun onDestroy() {
            surfaces.remove(this)
            Log.d(TAG, "Engine destroyed: preview=$isPreview, engines=${surfaces.size}")
            if (isPreview && surfaces.none { it.isPreview }) releasePreview()
            update()
            super.onDestroy()
        }

        fun draw(next: Bitmap? = null, alpha: Int = 0): Boolean {
            if (!drawable || !screenOn()) return false
            return try {
                val holder = surfaceHolder
                val canvas = holder.lockHardwareCanvas()
                try {
                    val current = bitmap ?: preview.takeIf { isPreview }
                    if (alpha < 255) {
                        if (current == null) {
                            canvas.drawColor(Color.rgb(245, 239, 247))
                        } else {
                            paint.alpha = 255
                            cover(current, canvas.width, canvas.height)
                            canvas.drawBitmap(current, null, bounds, paint)
                        }
                    }
                    if (next != null) {
                        paint.alpha = alpha
                        cover(next, canvas.width, canvas.height)
                        canvas.drawBitmap(next, null, bounds, paint)
                    }
                } finally {
                    holder.unlockCanvasAndPost(canvas)
                }
                true
            } catch (error: RuntimeException) {
                Log.w(TAG, "Cannot post wallpaper frame", error)
                false
            }
        }
    }

    private fun screenOn() = !screenOffBroadcast && power.isInteractive &&
        displays.getDisplay(Display.DEFAULT_DISPLAY)?.state == Display.STATE_ON

    private fun refreshScreenState(): Boolean {
        val on = screenOn()
        if (awake == on) return on
        if (!on && awake == true) {
            deferUnlock(active?.trigger)
            deferUnlock(pendingUnlock)
        }
        awake = on
        files.record(event("screen").put("on", on))
        if (!on) {
            surfaces.forEach { it.presented = false }
            cancelIdleSample()
            active?.let { interrupt(it, "screen_off") }
        }
        return on
    }

    private fun deferUnlock(trigger: Trigger?) {
        if (trigger == null || trigger.reason != "unlock" || trigger.deferred) return
        trigger.deferred = true
        files.record(event("unlock_deferred", trigger))
    }

    private fun receiveUnlock() {
        val receivedAt = SystemClock.elapsedRealtime()
        val readyAt = receivedAt.takeIf { screenOn() && surfaces.any { it.liveDrawable } }
        val on = refreshScreenState()
        val mode = files.mode()
        val reason = when {
            mode != "onUnlock" -> "mode_disabled"
            !hadLiveEngine -> "no_live_engine"
            else -> null
        }
        if (reason != null) {
            Log.d(TAG, "receiveUnlock skipped: $reason, mode=$mode")
            files.record(
                event("unlock_ignored").put("reason", reason).put("mode", mode).put("screenOn", on),
            )
            return
        }

        // A paused unlock fade can resume on Home after Lock loses its surface.
        val existing = pendingUnlock ?: active?.trigger?.takeIf {
            readyAt == null && it.reason == "unlock"
        }
        if (existing != null) {
            readyAt?.let(existing::markReady)
            files.record(event("unlock_coalesced", existing).put("screenOn", on))
        } else {
            val trigger = Trigger("unlock", readyAt).apply { deferred = !on }
            pendingUnlock = trigger
            files.record(event("unlock", trigger).put("screenOn", on))
        }
        update()
    }

    private fun update(redraw: RotationSurface? = null) {
        if (destroying) return skipUpdate("service_destroyed")
        val readyAt = SystemClock.elapsedRealtime()
        if (!refreshScreenState()) {
            val displayState = displays.getDisplay(Display.DEFAULT_DISPLAY)?.state
            return skipUpdate(
                "screen_not_ready: offBroadcast=$screenOffBroadcast, " +
                    "interactive=${power.isInteractive}, displayState=$displayState",
            )
        }
        val showing = surfaces.filter { it.drawable }
        val live = showing.filterNot { it.isPreview }
        if (live.isEmpty()) {
            active?.let { interrupt(it, "hidden") }
        } else {
            pendingUnlock?.markReady(readyAt)
        }
        if (showing.isEmpty()) return skipUpdate("no_drawable_surface")

        if (!restored) {
            saved = files.savedFrame()
            bitmap = saved?.let { decode(files.savedPng(it.slot)) }
            restored = true
        }
        if (!refreshScreenState()) return skipUpdate("screen_off_after_restore")
        if (live.isNotEmpty()) {
            releasePreview()
        } else if (bitmap == null && preview == null) {
            preview = files.entries().firstOrNull()?.let { decode(files.queuedPng(it)) }
        }
        val mode = if (live.isNotEmpty()) files.mode() else null
        if (mode != null && mode != "onUnlock") {
            pendingUnlock = null
            active?.takeIf { it.trigger.reason == "unlock" }?.let { complete(it, "mode_changed") }
        }
        val change = active.takeIf { live.isNotEmpty() }
        val elapsed = change?.elapsedFade() ?: 0L
        val alpha = change?.alpha(elapsed) ?: 0
        var arrived = false
        for (surface in showing) {
            val first = !surface.presented
            if (!first && surface !== redraw) continue
            val posted = if (surface.isPreview) surface.draw() else surface.draw(change?.image, alpha)
            if (posted) {
                surface.presented = true
                if (!surface.isPreview && change != null) markFramePosted(change, elapsed)
                if (first && !surface.isPreview) {
                    arrived = true
                    files.record(
                        event("visible")
                            .put("savedFrameMs", SystemClock.elapsedRealtime() - readyAt)
                            .put("hasPng", bitmap != null)
                            .put("screenOn", screenOn()),
                    )
                }
            }
        }
        if (!refreshScreenState()) return skipUpdate("screen_off_after_draw")
        if (change != null) {
            scheduleFade()
            return skipUpdate("fade_already_active")
        }
        if (live.isEmpty()) return skipUpdate("preview_only")
        if (live.none { it.presented }) return skipUpdate("no_live_frame_posted")

        val date = LocalDate.now().toString()
        val trigger = when {
            mode != "daily" && mode != "onUnlock" -> null
            mode == "onUnlock" && pendingUnlock != null -> pendingUnlock
            arrived && bitmap == null -> Trigger("bootstrap", readyAt)
            arrived && mode == "daily" && files.savedFrame()?.dailyDate != date ->
                Trigger("day", readyAt)
            else -> null
        } ?: return skipUpdate("no_change_due: mode=$mode")
        begin(trigger, date)
    }

    private fun skipUpdate(reason: String) {
        Log.d(TAG, "update skipped: $reason, engines=${surfaces.size}, pendingUnlock=${pendingUnlock != null}")
    }

    private fun begin(trigger: Trigger, date: String) {
        if (!screenOn()) return skipUpdate("screen_off_before_change")
        val entries = files.entries()
        if (entries.isEmpty()) return skipUpdate("empty_queue")
        val previous = saved
        val savedPosition = previous?.position ?: -1
        val previousPosition = if (previous != null && entries.getOrNull(savedPosition)?.file != previous.file) {
            entries.indexOfFirst { it.file == previous.file }
        } else savedPosition
        val slot = if (previous?.slot == 0) 1 else 0
        for (offset in 1..entries.size) {
            if (!screenOn()) return
            val position = (previousPosition + offset) % entries.size
            val entry = entries[position]
            if (bitmap != null && entry.file == previous?.file) continue
            val image = try {
                decode(files.stage(entry, slot))
            } catch (error: IOException) {
                Log.w(TAG, "Cannot stage rotation frame", error)
                null
            } ?: continue
            if (!screenOn()) {
                image.recycle()
                return
            }
            cancelIdleSample()
            val next = SavedFrame(slot, position, entry.file, date)
            active = Change(trigger, next, entry, image)
            if (pendingUnlock === trigger) pendingUnlock = null
            scheduleFade()
            return
        }
        skipUpdate("no_next_png")
    }

    private fun decode(file: File): Bitmap? {
        if (!file.isFile || !screenOn()) return null
        try {
            return ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)) { decoder, _, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_HARDWARE
            }
        } catch (_: IOException) {
            // Retry through the software decoder.
        } catch (_: RuntimeException) {
        } catch (_: OutOfMemoryError) {
        }
        if (!screenOn()) return null
        return try {
            BitmapFactory.decodeFile(
                file.path,
                BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.ARGB_8888 },
            )
        } catch (error: RuntimeException) {
            Log.w(TAG, "Cannot decode rotation PNG", error)
            null
        } catch (error: OutOfMemoryError) {
            Log.w(TAG, "Cannot allocate rotation bitmap", error)
            null
        }
    }

    private val fade = Choreographer.FrameCallback { drawTransition() }

    private fun scheduleFade() {
        Choreographer.getInstance().apply {
            removeFrameCallback(fade)
            postFrameCallback(fade)
        }
    }

    private fun stopFadeCallbacks() {
        Choreographer.getInstance().removeFrameCallback(fade)
        handler.removeCallbacks(samplePeak)
    }

    private fun interrupt(change: Change, status: String) {
        // Lock and Home can leave a gap with no drawable surface during unlock.
        if (change.trigger.reason == "unlock") {
            change.fadeClockAt = null
            stopFadeCallbacks()
        } else {
            complete(change, status)
        }
    }

    private fun markFramePosted(change: Change, elapsed: Long) {
        val now = SystemClock.elapsedRealtime()
        if (change.fadeStartedAt == null) change.fadeStartedAt = now
        if (change.fadeClockAt == null) change.fadeClockAt = now - elapsed
        change.visibleFadeMs = elapsed
        change.failedPosts = 0
        if (!handler.hasCallbacks(samplePeak)) samplePeak.run()
    }

    private fun drawTransition() {
        val change = active ?: return
        if (!refreshScreenState()) return
        val elapsed = change.elapsedFade()
        val alpha = change.alpha(elapsed)
        var posted = false
        for (surface in surfaces) {
            if (!surface.isPreview && surface.draw(change.image, alpha)) posted = true
        }
        if (!refreshScreenState()) return
        if (!posted) {
            if (surfaces.none { it.liveDrawable }) {
                interrupt(change, "surface_unavailable")
            } else if (++change.failedPosts <= MAX_FRAME_RETRIES) {
                change.fadeClockAt = null
                scheduleFade()
            } else {
                complete(change, "frame_post_failed")
            }
            return
        }
        markFramePosted(change, elapsed)
        if (alpha < 255) {
            scheduleFade()
            return
        }

        change.duration = change.elapsedFade()
        if (!refreshScreenState()) return
        try {
            files.publish(change.next)
            saved = change.next
            bitmap?.recycle()
            bitmap = change.image
            complete(change, "ok")
            if (pendingUnlock != null) update()
        } catch (error: IOException) {
            Log.w(TAG, "Cannot save rotation position", error)
            if (change.trigger.reason == "unlock" && pendingUnlock == null) pendingUnlock = change.trigger
            complete(change, "storage_error")
        }
    }

    private val samplePeak = object : Runnable {
        override fun run() {
            val change = active ?: return
            if (!screenOn()) return
            change.peakPssKiB = maxOf(change.peakPssKiB, pssKiB())
            handler.postDelayed(this, 125)
        }
    }

    private fun pssKiB(): Int {
        Debug.getMemoryInfo(memory)
        return memory.totalPss
    }

    private fun complete(change: Change, status: String) {
        active = null
        stopFadeCallbacks()
        val on = screenOn()
        if (on) change.peakPssKiB = maxOf(change.peakPssKiB, pssKiB())
        files.record(
            event("change", change.trigger)
                .put("status", status)
                .put("position", change.next.position)
                .put("recipe", change.entry.recipe)
                .put("pngSha256", change.entry.sha256)
                .put("screenOnAtStart", true)
                .put("screenOnAtFadeStart", change.fadeStartedAt?.let { true })
                .put("screenOnAtEnd", on)
                .put("fadeStartMs", change.trigger.readyAt?.let { change.fadeStartedAt?.minus(it) })
                .put("fadeDurationMs", change.duration)
                .put("peakPssKiB", change.peakPssKiB),
        )
        if (status == "ok") {
            val sample = Runnable {
                idleSample = null
                if (screenOn() && active == null) {
                    files.record(
                        event("idle", change.trigger).put("idlePssKiB", pssKiB()).put("screenOn", true),
                    )
                }
            }
            idleSample = sample
            handler.postDelayed(sample, 1_000)
        } else {
            change.image.recycle()
            if (change.fadeStartedAt != null && on) {
                surfaces.forEach { it.draw() }
            }
        }
    }

    private fun cancelIdleSample() {
        idleSample?.let(handler::removeCallbacks)
        idleSample = null
    }

    private fun releasePreview() {
        preview?.recycle()
        preview = null
    }

    private fun event(type: String, trigger: Trigger? = null) = JSONObject()
        .put("type", type)
        .put("time", Instant.now().toString())
        .put("id", trigger?.id)
        .put("reason", trigger?.reason)

    private fun cover(bitmap: Bitmap, width: Int, height: Int) {
        val scale = maxOf(width.toFloat() / bitmap.width, height.toFloat() / bitmap.height)
        val side = (width - bitmap.width * scale) / 2
        val top = (height - bitmap.height * scale) / 2
        bounds.set(side, top, width - side, height - top)
    }

    private companion object {
        const val TAG = "PasteliaRotation"
        const val FADE_MS = 1_000L
        const val MAX_FRAME_RETRIES = 3
    }
}
