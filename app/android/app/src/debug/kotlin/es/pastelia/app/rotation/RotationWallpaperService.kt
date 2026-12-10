package es.pastelia.app.rotation

import android.app.KeyguardManager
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
import android.provider.Settings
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
    private val keyguard by lazy { getSystemService(KeyguardManager::class.java) }
    private val files by lazy { RotationFiles(filesDir) }
    private val surfaces = mutableSetOf<RotationSurface>()
    private val memory = Debug.MemoryInfo()
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val bounds = RectF()
    private var destroying = false
    private var screenOffBroadcast = false
    private var awake: Boolean? = null
    private var unlockCycle = UnlockCycle()
    private var cycleBeforeScreenOff: UnlockCycle? = null
    private var lastKeyguardLocked: Boolean? = null
    private var confirmedCycle: Long? = null
    private var lastMode: String? = null
    private var restoredBitmap = false
    private lateinit var state: RotationState
    private var persistedState: RotationState? = null
    private var bitmap: Bitmap? = null
    private var preview: Bitmap? = null
    private val pendingUnlocks = ArrayDeque<Trigger>()
    private val deferredEvents = ArrayDeque<JSONObject>()
    private var active: Change? = null
    private var idleSample: Runnable? = null
    private val retrySave = Runnable { update() }

    private class Trigger(
        val reason: String,
        var readyAt: Long? = null,
        val id: String = UUID.randomUUID().toString(),
    ) {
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
                    // The service can receive this before a real engine attaches or the display wakes.
                    update(userPresent = true)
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
        if (::state.isInitialized && screenOn()) {
            val finished = active?.takeIf { it.duration != null }
            if (finished == null) saveState() else finishChange(finished)
        }
        active?.let { complete(it, "service_destroyed") }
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
            if (!isPreview) update()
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
        val off = screenOffBroadcast || !power.isInteractive
        if (off && cycleBeforeScreenOff == null) {
            cycleBeforeScreenOff = unlockCycle
            unlockCycle = unlockCycle.next(UnlockPhase.WAITING)
            lastKeyguardLocked = null
        } else if (!off) {
            cycleBeforeScreenOff = null
        }
        if (awake == on) return on
        if (!on && awake == true) {
            pendingUnlocks.forEach(::deferUnlock)
        }
        awake = on
        record(event("screen").put("on", on))
        if (!on) {
            surfaces.forEach { it.presented = false }
            cancelIdleSample()
            handler.removeCallbacks(retrySave)
            active?.let { interrupt(it, "screen_off") }
        }
        return on
    }

    private fun deferUnlock(trigger: Trigger) {
        if (trigger.deferred) return
        trigger.deferred = true
        record(event("unlock_deferred", trigger))
    }

    private fun restoreState() {
        if (!screenOn()) return
        val boot = Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT, -1)
        if (!screenOn()) return
        val restored = files.readState()
        state = if (boot >= 0 && restored.unlockBoot == boot) {
            restored
        } else {
            RotationState(frame = restored.frame, unlockBoot = boot)
        }
        persistedState = state
        // Screen-off observations before the first read use IDs relative to the stored cycle.
        val restoredCycle = state.unlockCycle
        unlockCycle = if (unlockCycle.id == 0L) restoredCycle else
            unlockCycle.copy(id = restoredCycle.id + unlockCycle.id)
        confirmedCycle = confirmedCycle?.plus(restoredCycle.id)
        state.pendingUnlockIds.forEach { pendingUnlocks.addLast(Trigger("unlock", id = it)) }
    }

    private fun observeKeyguard(): Boolean {
        val locked = keyguard.isKeyguardLocked
        if (locked && lastKeyguardLocked != true) {
            unlockCycle = when {
                unlockCycle.phase == UnlockPhase.WAITING -> unlockCycle.copy(phase = UnlockPhase.LOCKED)
                // A restored LOCKED cycle already includes the first keyguard observation.
                unlockCycle.phase == UnlockPhase.LOCKED && lastKeyguardLocked == null -> unlockCycle
                else -> unlockCycle.next(UnlockPhase.LOCKED)
            }
        }
        lastKeyguardLocked = locked
        return locked
    }

    private fun observeUnlock(mode: String?, userPresent: Boolean) {
        if (mode != null && mode != "onUnlock") {
            confirmedCycle = null
            lastKeyguardLocked = null
            pendingUnlocks.clear()
            unlockCycle = unlockCycle.copy(phase = unlockCycle.phase.takeIf { it == UnlockPhase.PRESENT })
            state = state.copy(unlockCycle = state.unlockCycle.copy(
                phase = state.unlockCycle.phase.takeIf { it == UnlockPhase.PRESENT },
            ))
            active?.takeIf { it.trigger.reason == "unlock" && it.duration == null }
                ?.let { complete(it, "mode_changed") }
            return
        }
        // Even before attachment, a new lock invalidates any retained signal from an older cycle.
        val locked = observeKeyguard()
        if (userPresent) confirmedCycle = unlockCycle.id
        if (mode == null) return
        // An already unlocked phone after recreation supplies no evidence of a new cycle.
        val inferred = !locked && (unlockCycle.phase == UnlockPhase.LOCKED ||
            (unlockCycle.phase == UnlockPhase.WAITING && !keyguard.isKeyguardSecure))
        if (confirmedCycle == unlockCycle.id || inferred) {
            unlockCycle = countUnlock(unlockCycle, on = true)
        }
        confirmedCycle = null
        state = state.copy(unlockCycle = unlockCycle)
    }

    private fun countUnlock(cycle: UnlockCycle, on: Boolean): UnlockCycle {
        if (cycle.phase == UnlockPhase.PRESENT) return cycle
        // Keep the first two advances even across a paused fade. Further cycles
        // while both are outstanding are skipped to avoid an escalating backlog.
        if (pendingUnlocks.size < MAX_PENDING_UNLOCKS) {
            val trigger = Trigger("unlock")
            trigger.deferred = !on
            pendingUnlocks.addLast(trigger)
            record(event("unlock", trigger).put("screenOn", on))
        } else {
            record(event("unlock_ignored").put("reason", "pending_limit").put("screenOn", on))
        }
        return cycle.copy(phase = UnlockPhase.PRESENT)
    }

    private fun saveState(change: Change? = null): Boolean {
        val next = state.copy(
            frame = change?.next ?: state.frame,
            pendingUnlockIds = pendingUnlocks.filter { it !== change?.trigger }.map { it.id },
        )
        if (persistedState == next) return true
        if (!screenOn()) return false
        return try {
            files.publish(next)
            persistedState = next
            state = next
            handler.removeCallbacks(retrySave)
            true
        } catch (error: IOException) {
            Log.w(TAG, "Cannot publish wallpaper state", error)
            if (!destroying && screenOn() && !handler.hasCallbacks(retrySave)) {
                handler.postDelayed(retrySave, SAVE_RETRY_MS)
            }
            false
        }
    }

    private fun update(redraw: RotationSurface? = null, userPresent: Boolean = false) {
        if (destroying) return skipUpdate("service_destroyed")
        val readyAt = SystemClock.elapsedRealtime()
        val on = refreshScreenState()
        val attached = surfaces.any { !it.isPreview }
        if (!on) {
            if (userPresent) {
                // A delivery during sleep belongs to the cycle that just ended.
                val beforeOff = cycleBeforeScreenOff
                val cycle = beforeOff ?: unlockCycle
                if (attached && lastMode == "onUnlock") {
                    val counted = countUnlock(cycle, on = false)
                    if (beforeOff == null) unlockCycle = counted else cycleBeforeScreenOff = counted
                    confirmedCycle = null
                } else {
                    confirmedCycle = cycle.id
                }
            }
            val displayState = displays.getDisplay(Display.DEFAULT_DISPLAY)?.state
            return skipUpdate(
                "screen_not_ready: offBroadcast=$screenOffBroadcast, " +
                    "interactive=${power.isInteractive}, displayState=$displayState",
            )
        }
        flushEvents()
        if (!screenOn()) return skipUpdate("screen_off_before_state")
        if (!::state.isInitialized) restoreState()
        if (!::state.isInitialized || !screenOn()) return skipUpdate("screen_off_after_state")
        val mode = if (attached) files.mode() else null
        lastMode = mode
        observeUnlock(mode, userPresent)
        val finished = active?.takeIf { it.duration != null }
        val saved = if (finished == null) saveState() else finishChange(finished)

        val showing = surfaces.filter { it.drawable }
        val live = showing.filterNot { it.isPreview }
        if (live.isEmpty()) {
            active?.let { interrupt(it, "hidden") }
        } else {
            pendingUnlocks.firstOrNull()?.markReady(readyAt)
        }
        if (showing.isEmpty()) return skipUpdate("no_drawable_surface")

        if (!screenOn()) return skipUpdate("screen_off_before_restore")
        if (!restoredBitmap) {
            bitmap = state.frame?.let { decode(files.savedPng(it.slot)) }
            restoredBitmap = bitmap != null || screenOn()
        }
        if (!refreshScreenState()) return skipUpdate("screen_off_after_restore")
        if (live.isNotEmpty()) {
            releasePreview()
        } else if (bitmap == null && preview == null) {
            preview = files.entries().firstOrNull()?.let { decode(files.queuedPng(it)) }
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
                if (!surface.isPreview && change != null && change.duration == null) {
                    markFramePosted(change, elapsed)
                    if (alpha == 255) change.duration = elapsed
                }
                if (first && !surface.isPreview) {
                    arrived = true
                    record(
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
            if (change.duration == null) {
                scheduleFade()
            } else if (finished == null && finishChange(change) && pendingUnlocks.isNotEmpty()) {
                update()
            }
            return skipUpdate("fade_already_active")
        }
        if (live.isEmpty()) return skipUpdate("preview_only")
        if (live.none { it.presented }) return skipUpdate("no_live_frame_posted")

        val date = LocalDate.now().toString()
        val trigger = when {
            mode != "daily" && mode != "onUnlock" -> null
            mode == "onUnlock" && !saved -> null
            mode == "onUnlock" && pendingUnlocks.isNotEmpty() -> pendingUnlocks.first()
            arrived && bitmap == null -> Trigger("bootstrap", readyAt)
            arrived && mode == "daily" && files.readState().frame?.dailyDate != date ->
                Trigger("day", readyAt)
            else -> null
        } ?: return skipUpdate("no_change_due: mode=$mode")
        begin(trigger, date)
    }

    private fun skipUpdate(reason: String) {
        Log.d(TAG, "update skipped: $reason, engines=${surfaces.size}, pendingUnlocks=${pendingUnlocks.size}")
    }

    private fun begin(trigger: Trigger, date: String) {
        if (!screenOn()) return skipUpdate("screen_off_before_change")
        val entries = files.entries()
        if (entries.isEmpty()) return skipUpdate("empty_queue")
        val previous = state.frame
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
            scheduleFade()
            return
        }
        skipUpdate("no_next_png")
    }

    private fun decode(file: File): Bitmap? {
        if (!screenOn() || !file.isFile) return null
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
        if (change.trigger.reason == "unlock" || change.duration != null) {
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
        if (posted && alpha == 255) change.duration = elapsed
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

        if (finishChange(change) && pendingUnlocks.isNotEmpty()) update()
    }

    private fun finishChange(change: Change): Boolean {
        // Keep the posted image and its trigger until the frame and the remaining IDs commit together.
        stopFadeCallbacks()
        if (!saveState(change)) return false
        if (pendingUnlocks.firstOrNull() === change.trigger) pendingUnlocks.removeFirst()
        bitmap?.recycle()
        bitmap = change.image
        complete(change, "ok")
        return true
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
        record(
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
                    record(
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

    private fun record(event: JSONObject) {
        if (deferredEvents.size == MAX_DEFERRED_EVENTS) deferredEvents.removeFirst()
        deferredEvents.addLast(event)
        flushEvents()
    }

    private fun flushEvents() {
        while (deferredEvents.isNotEmpty() && screenOn()) {
            files.record(deferredEvents.removeFirst())
        }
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
        const val SAVE_RETRY_MS = 1_000L
        const val MAX_FRAME_RETRIES = 3
        const val MAX_DEFERRED_EVENTS = 32
    }
}
