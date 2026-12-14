package es.pastelia.app.rotation

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.HardwareRenderer
import android.graphics.ImageDecoder
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Point
import android.graphics.RectF
import android.graphics.RenderNode
import android.graphics.Shader
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Debug
import android.os.FileObserver
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.service.wallpaper.WallpaperService
import android.util.Log
import android.util.Size
import android.view.Choreographer
import android.view.Display
import android.view.SurfaceHolder
import android.view.WindowManager
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.util.UUID
import kotlin.math.roundToInt

/** Shares the displayed frame across the system's home and lock surfaces. */
class RotationWallpaperService : WallpaperService() {
    private val handler = Handler(Looper.getMainLooper())
    private val displays by lazy { getSystemService(DisplayManager::class.java) }
    private val power by lazy { getSystemService(PowerManager::class.java) }
    private val keyguard by lazy { getSystemService(KeyguardManager::class.java) }
    private val files by lazy { RotationFiles(filesDir) }
    private val debuggable by lazy { (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0 }
    private val surfaces = mutableSetOf<RotationSurface>()
    private val memory by lazy { Debug.MemoryInfo() }
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val bounds = RectF()
    private val fallbackPaint = Paint(Paint.DITHER_FLAG)
    private var fallbackWidth = 0
    private var fallbackHeight = 0
    private var destroying = false
    private var screenOffBroadcast = false
    private var awake: Boolean? = null
    private var unlockCycle = UnlockCycle()
    private var cycleBeforeScreenOff: UnlockCycle? = null
    private var lastKeyguardLocked: Boolean? = null
    private var confirmedCycle: Long? = null
    private var lastMode: String? = null
    private lateinit var state: RotationState
    private var persistedState: RotationState? = null
    private var preview: PreviewChange? = null
    private var queueObserver: FileObserver? = null
    private val pendingUnlocks = ArrayDeque<Trigger>()
    private val deferredEvents = ArrayDeque<JSONObject>()
    private var active: Change? = null
    private var idleSample: Runnable? = null
    private val retrySave = Runnable { update() }
    private var retrySaveAt = 0L
    private var saveRetryDelay = FIRST_SAVE_RETRY_MS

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
        var previous: SavedFrame?,
        val instant: Boolean,
    ) {
        var images: Images? = null
        var fadeStartedAt: Long? = null
        // A paused fade uses the elapsed time of its last posted frame.
        var fadeClockAt: Long? = null
        var visibleFadeMs = 0L
        var failedPosts = 0
        var duration: Long? = null
        var peakPssKiB = 0

        fun elapsedFade() = fadeClockAt?.let { SystemClock.elapsedRealtime() - it } ?: visibleFadeMs
    }

    private class PreviewChange(val images: Images, val image: Bitmap, val startedAt: Long)

    // One batch serves every drawable engine. Only successful decodes are reused, so a
    // broken saved slot can still be recovered from a copy of the PNG in the queue.
    private inner class Images(private val size: Size) {
        private val decoded = mutableMapOf<String, Bitmap>()
        private val failed = mutableSetOf<Pair<String, File>>()

        fun covers(target: Size) = size.width >= target.width && size.height >= target.height

        fun get(frame: SavedFrame?) = frame?.let { decoded[it.file] ?: get(it.file, files.savedPng(it.slot)) }

        fun get(name: String, file: File): Bitmap? {
            decoded[name]?.let { return it }
            val source = name to file
            if (source in failed) return null
            val bitmap = decode(file, size)
            if (bitmap == null) failed.add(source) else decoded[name] = bitmap
            return bitmap
        }

        fun keep(current: String?, next: String) {
            val discard = decoded.keys.filter { it != current && it != next }
            if (discard.isEmpty()) return
            surfaces.forEach { it.clearDrawing(this) }
            discard.forEach { decoded.remove(it)?.recycle() }
        }

        fun release() {
            surfaces.forEach { it.clearDrawing(this) }
            decoded.values.forEach(Bitmap::recycle)
            decoded.clear()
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
                    if (debuggable) Log.d(TAG, "Received ACTION_USER_PRESENT")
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
            val on = screenOn()
            if (displayId == Display.DEFAULT_DISPLAY && awake != on) update()
            if (on) surfaces.forEach { it.configureSurface() }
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
        if (debuggable) Log.d(TAG, "Registered USER_PRESENT and screen receiver")
        displays.registerDisplayListener(displayListener, handler)
        update()
    }

    override fun onCreateEngine(): Engine = RotationSurface()

    override fun onDestroy() {
        destroying = true
        stopWatchingQueue()
        stopPreviewFade()
        unregisterReceiver(receiver)
        displays.unregisterDisplayListener(displayListener)
        if (::state.isInitialized && screenOn()) {
            val finished = active?.takeIf { it.duration != null }
            if (finished == null) saveState()
            else if (validateChange(finished, files.readQueue())) finishChange(finished)
        }
        active?.let { complete(it, "service_destroyed") }
        handler.removeCallbacksAndMessages(null)
        surfaces.forEach { it.releaseRenderer() }
        super.onDestroy()
    }

    private inner class RotationSurface : Engine() {
        private var visible = false
        var size = Size(0, 0)
            private set
        private var requestedSize: Size? = null
        private var fixedSizeUnavailable = false
        private val node = RenderNode("Pastelia wallpaper")
        private var renderer: HardwareRenderer? = null
        private var bindSurface = true
        private var drawingImages: Images? = null
        private val resizeRedraw = Runnable { if (!presented) update(this) }
        private var redrawRetries = 0
        private var redrawRetry: Choreographer.FrameCallback? = null
        var presented = false
        var showedFallback = false
            private set
        val drawable get() = visible && size.width > 0 && size.height > 0 && surfaceHolder.surface.isValid
        val liveDrawable get() = !isPreview && drawable

        override fun onCreate(surfaceHolder: SurfaceHolder) {
            super.onCreate(surfaceHolder)
            surfaces.add(this)
            if (screenOn()) configureSurface()
            if (!isPreview) update()
            if (debuggable) Log.d(TAG, "Engine attached: preview=$isPreview, engines=${surfaces.size}")
        }

        override fun onVisibilityChanged(visible: Boolean) {
            if (this.visible == visible) return
            this.visible = visible
            presented = false
            resetRedrawRetries()
            if (visible && screenOn()) configureSurface()
            if (!visible && isPreview) releaseRenderer()
            update()
        }

        override fun onSurfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            super.onSurfaceChanged(holder, format, width, height)
            size = Size(width, height)
            presented = false
            bindSurface = true
            // Android normally requests a synchronous redraw immediately after this callback.
            handler.removeCallbacks(resizeRedraw)
            resetRedrawRetries()
            if (drawable && screenOn()) handler.post(resizeRedraw)
            if (debuggable) Log.d(TAG, "Surface size: preview=$isPreview, buffer=$size, requested=$requestedSize")
        }

        override fun onSurfaceRedrawNeeded(holder: SurfaceHolder) {
            handler.removeCallbacks(resizeRedraw)
            resetRedrawRetries()
            update(this)
        }

        override fun onSurfaceDestroyed(holder: SurfaceHolder) {
            handler.removeCallbacks(resizeRedraw)
            size = Size(0, 0)
            presented = false
            releaseRenderer()
            update()
            super.onSurfaceDestroyed(holder)
        }

        override fun onDestroy() {
            handler.removeCallbacks(resizeRedraw)
            releaseRenderer()
            surfaces.remove(this)
            if (debuggable) Log.d(TAG, "Engine destroyed: preview=$isPreview, engines=${surfaces.size}")
            update()
            super.onDestroy()
        }

        @Suppress("DEPRECATION")
        fun configureSurface() {
            if (fixedSizeUnavailable) return
            try {
                val context = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) displayContext else null
                val config = context?.resources?.configuration ?: resources.configuration
                val deviceScale = if (config.smallestScreenWidthDp >= TABLET_MIN_WIDTH_DP) TABLET_SURFACE_SCALE else 1f
                val scaleOverride = if (debuggable) files.surfaceScaleOverride() else null
                val surfaceScale = scaleOverride ?: deviceScale
                val real = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val window = context?.getSystemService(WindowManager::class.java) ?: return
                    window.maximumWindowMetrics.bounds.let { Size(it.width(), it.height()) }
                } else {
                    val display = displays.getDisplay(Display.DEFAULT_DISPLAY) ?: return
                    Point().also(display::getRealSize).let { Size(it.x, it.y) }
                }
                val scaled = Size(
                    (real.width * surfaceScale).roundToInt().coerceAtLeast(1),
                    (real.height * surfaceScale).roundToInt().coerceAtLeast(1),
                )
                if (scaled == requestedSize) return
                if (surfaceScale == 1f && requestedSize == null) return
                if (!isPreview && requestedSize == null) {
                    // AOSP guards fixed sizes for applied wallpapers behind this non-SDK
                    // method. Enable it for scaled surfaces and tolerate OEM denial.
                    Engine::class.java.getMethod("setFixedSizeAllowed", java.lang.Boolean.TYPE)
                        .invoke(this, true)
                }
                surfaceHolder.setFixedSize(scaled.width, scaled.height)
                requestedSize = scaled
                if (debuggable) Log.d(TAG, "Requested surface scale $surfaceScale: preview=$isPreview, $real -> $scaled")
            } catch (error: Exception) {
                fixedSizeUnavailable = true
                Log.w(TAG, "Wallpaper fixed size unavailable; using the system surface", error)
            }
        }

        fun clearDrawing(images: Images) {
            if (drawingImages !== images) return
            // HWUI retains the last display list even after handing the buffer to Android.
            // Drop its bitmap references while keeping the posted surface buffer intact.
            renderer?.clearContent()
            drawingImages = null
        }

        fun resetRedrawRetries() {
            redrawRetry?.let { Choreographer.getInstance().removeFrameCallback(it) }
            redrawRetry = null
            redrawRetries = 0
        }

        private fun retryDroppedRedraw() {
            if (redrawRetry != null || redrawRetries >= MAX_REDRAW_RETRIES || !drawable || !screenOn()) return
            redrawRetry = object : Choreographer.FrameCallback {
                override fun doFrame(frameTimeNanos: Long) {
                    if (redrawRetry !== this) return
                    redrawRetry = null
                    if (!drawable || !screenOn()) return
                    redrawRetries++
                    update(this@RotationSurface)
                }
            }.also { Choreographer.getInstance().postFrameCallback(it) }
        }

        fun releaseRenderer() {
            resetRedrawRetries()
            renderer?.destroy()
            renderer = null
            drawingImages = null
            bindSurface = true
        }

        fun draw(
            images: Images,
            current: Bitmap?,
            next: Bitmap? = null,
            alpha: Int = 0,
            wait: Boolean = true,
            retryDroppedFrame: Boolean = false,
        ): Boolean {
            if (!drawable || !screenOn()) return false
            return try {
                val engineRenderer = renderer ?: HardwareRenderer().also {
                    it.setName("Pastelia wallpaper")
                    it.isOpaque = true
                    renderer = it
                }
                if (bindSurface) {
                    engineRenderer.setSurface(surfaceHolder.surface)
                    bindSurface = false
                }
                if (drawingImages == null) engineRenderer.setContentRoot(node)
                val width = size.width
                val height = size.height
                node.setPosition(0, 0, width, height)
                val canvas = node.beginRecording(width, height)
                drawingImages = images
                try {
                    if (alpha < 255) {
                        if (current == null) {
                            if (fallbackWidth != canvas.width || fallbackHeight != canvas.height) {
                                fallbackWidth = canvas.width
                                fallbackHeight = canvas.height
                                fallbackPaint.shader = LinearGradient(
                                    0f, 0f, fallbackWidth.toFloat(), fallbackHeight.toFloat(),
                                    intArrayOf(
                                        Color.rgb(247, 215, 227),
                                        Color.rgb(224, 217, 250),
                                        Color.rgb(210, 235, 231),
                                    ),
                                    null, Shader.TileMode.CLAMP,
                                )
                            }
                            canvas.drawPaint(fallbackPaint)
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
                    node.endRecording()
                }
                val result = engineRenderer.createRenderRequest().setVsyncTime(System.nanoTime())
                    .setWaitForPresent(wait).syncAndDraw()
                if (result and HardwareRenderer.SYNC_LOST_SURFACE_REWARD_IF_FOUND != 0) bindSurface = true
                if (result != HardwareRenderer.SYNC_OK) {
                    if (retryDroppedFrame && result and HardwareRenderer.SYNC_FRAME_DROPPED != 0) retryDroppedRedraw()
                    return false
                }
                resetRedrawRetries()
                presented = true
                showedFallback = current == null && next == null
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
        record { event("screen").put("on", on) }
        if (!on) {
            surfaces.forEach {
                it.presented = false
                it.resetRedrawRetries()
            }
            cancelIdleSample()
            handler.removeCallbacks(retrySave)
            stopWatchingQueue()
            stopPreviewFade()
            active?.let { interrupt(it, "screen_off") }
        }
        return on
    }

    private fun deferUnlock(trigger: Trigger) {
        if (trigger.deferred) return
        trigger.deferred = true
        record { event("unlock_deferred", trigger) }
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
            record { event("unlock", trigger).put("screenOn", on) }
        } else {
            record { event("unlock_ignored").put("reason", "pending_limit").put("screenOn", on) }
        }
        return cycle.copy(phase = UnlockPhase.PRESENT)
    }

    private fun saveState(change: Change? = null): Boolean {
        val next = state.copy(
            frame = change?.next ?: state.frame,
            pendingUnlockIds = pendingUnlocks.filter { it !== change?.trigger }.map { it.id },
        )
        if (persistedState == next) {
            handler.removeCallbacks(retrySave)
            return true
        }
        if (!screenOn()) return false
        val remaining = retrySaveAt - SystemClock.elapsedRealtime()
        if (remaining > 0) {
            scheduleSaveRetry(remaining)
            return false
        }
        return try {
            files.publish(next)
            persistedState = next
            state = next
            retrySaveAt = 0L
            saveRetryDelay = FIRST_SAVE_RETRY_MS
            handler.removeCallbacks(retrySave)
            true
        } catch (error: IOException) {
            if (retrySaveAt == 0L) Log.w(TAG, "Cannot publish wallpaper state", error)
            retrySaveAt = SystemClock.elapsedRealtime() + saveRetryDelay
            scheduleSaveRetry(saveRetryDelay)
            saveRetryDelay = (saveRetryDelay * 2).coerceAtMost(MAX_SAVE_RETRY_MS)
            false
        }
    }

    private fun scheduleSaveRetry(delay: Long) {
        if (destroying || !screenOn()) return
        handler.removeCallbacks(retrySave)
        handler.postDelayed(retrySave, delay)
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
        val showing = surfaces.filter { it.drawable }
        // Subscribe before reading the manifest so a concurrent publication triggers another update.
        if (showing.isEmpty()) stopWatchingQueue() else watchQueue()
        val queue by lazy { files.readQueue() }
        active?.let { validateChange(it, queue) }
        val finished = active?.takeIf { it.duration != null }
        val saved = if (finished == null) saveState() else finishChange(finished)

        val live = showing.filterNot { it.isPreview }
        if (live.isEmpty()) {
            active?.let { interrupt(it, "hidden") }
        } else {
            pendingUnlocks.firstOrNull()?.markReady(readyAt)
        }
        val previews = showing.filter { it.isPreview }
        val targetSize = decodeSize()
        if (previews.isEmpty() || live.isNotEmpty() || preview?.images?.covers(targetSize) == false) {
            stopPreviewFade()
        }
        if (showing.isEmpty()) return skipUpdate("no_drawable_surface")

        val change = active.takeIf { live.isNotEmpty() }
        val fading = change?.takeIf { it.duration == null }
        val savedFrame = change?.takeIf { it.duration != null }?.next ?: state.frame
        val frameStatus = if (mode == "never") SavedFrameStatus.CURRENT else queue.savedFrameStatus(savedFrame)
        val savedInvalid = savedFrame != null && frameStatus != SavedFrameStatus.CURRENT
        val awaitingReplacement = frameStatus == SavedFrameStatus.AWAITING_REPLACEMENT
        val replacementReady = frameStatus == SavedFrameStatus.REPLACEMENT_READY
        val replacingFavorite = awaitingReplacement || replacementReady
        val holdSaved = awaitingReplacement || (replacementReady && live.isNotEmpty())
        val targets = showing.filter {
            !it.presented || it === redraw ||
                (savedInvalid && change == null && !holdSaved && !it.showedFallback)
        }
        val waitingPreview = live.isEmpty() && previews.any { it.showedFallback }
        val images = fading?.let { fadeImages(it, targetSize) } ?: preview?.images ?: Images(targetSize)
        try {
            if (change == null && replacementReady && live.isNotEmpty()) {
                val trigger = pendingUnlocks.firstOrNull()?.takeIf { mode == "onUnlock" && saved }
                    ?: Trigger("bootstrap", readyAt)
                // The replacement is ready. Post it directly instead of fading from a removed frame.
                begin(trigger, LocalDate.now().toString(), images, false, queue, null, instant = true)
                if (active != null) return
            }
            // Until a replacement can be drawn, only the saved frame can be held on screen.
            val current = if ((!savedInvalid || holdSaved) && (targets.isNotEmpty() || waitingPreview)) {
                images.get(savedFrame)
            } else null
            val next = if (targets.isNotEmpty()) images.get(fading?.next) else null
            val previewPng = if (current == null && change == null && screenOn() &&
                (waitingPreview || targets.any { it.isPreview })
            ) {
                preview?.image ?: queue.entries.firstOrNull()?.let { images.get(it.file, files.queuedPng(it)) }
            } else null
            if (waitingPreview && previewPng != null && preview == null) {
                preview = PreviewChange(images, previewPng, SystemClock.elapsedRealtime())
                Choreographer.getInstance().postFrameCallback(previewFade)
            }

            val elapsed = fading?.elapsedFade() ?: 0L
            var arrived = false
            for (surface in targets) {
                val first = !surface.presented
                val previewChange = preview
                val posted = when {
                    surface.isPreview && previewChange != null -> drawPreview(surface, previewChange)
                    surface.isPreview -> surface.draw(images, current ?: next ?: previewPng, retryDroppedFrame = true)
                    next != null -> surface.draw(images, current, next, if (fading?.instant == true) 255 else fadeAlpha(elapsed))
                    else -> surface.draw(images, current, retryDroppedFrame = fading == null)
                }
                if (!posted || surface.isPreview) continue
                if (fading != null && next != null) markFramePosted(fading, elapsed)
                if (change == null && current != null && savedFrame != null) {
                    files.recordPresented(savedFrame, onlyIfNeeded = true)
                }
                if (first) {
                    arrived = true
                    record {
                        event("visible")
                            .put("savedFrameMs", SystemClock.elapsedRealtime() - readyAt)
                            .put("hasPng", !surface.showedFallback)
                            .put("screenOn", screenOn())
                    }
                }
            }
            if (!refreshScreenState()) return skipUpdate("screen_off_after_draw")
            val hasPng = live.any { it.presented && !it.showedFallback }
            if (change != null) {
                if (fading != null) scheduleFade()
                return skipUpdate("fade_already_active")
            }
            if (live.isEmpty()) return skipUpdate("preview_only")
            if (live.none { it.presented }) return skipUpdate("no_live_frame_posted")
            if (replacingFavorite) return skipUpdate("waiting_for_replacement")

            val date = LocalDate.now().toString()
            val trigger = when {
                mode == "onUnlock" && saved && pendingUnlocks.isNotEmpty() -> pendingUnlocks.first()
                !hasPng -> Trigger("bootstrap", readyAt)
                arrived && mode == "daily" && files.readState().frame?.dailyDate != date ->
                    Trigger("day", readyAt)
                else -> null
            } ?: return skipUpdate("no_change_due: mode=$mode")
            begin(trigger, date, images, hasPng, queue, savedFrame?.takeUnless { savedInvalid })
        } finally {
            if (active?.images !== images && preview?.images !== images) images.release()
        }
    }

    private fun skipUpdate(reason: String) {
        if (debuggable) Log.d(TAG, "update skipped: $reason, engines=${surfaces.size}, pendingUnlocks=${pendingUnlocks.size}")
    }

    private fun watchQueue() {
        if (queueObserver != null || !screenOn()) return
        val directory = files.queue
        if (!directory.isDirectory && !directory.mkdirs() && !directory.isDirectory) return
        val observer = object : FileObserver(directory, FileObserver.MOVED_TO) {
            override fun onEvent(event: Int, path: String?) {
                if (path == "manifest.json") {
                    handler.post { if (queueObserver === this) update() }
                }
            }
        }
        queueObserver = observer
        observer.startWatching()
    }

    private fun stopWatchingQueue() {
        queueObserver?.stopWatching()
        queueObserver = null
    }

    private fun begin(
        trigger: Trigger, date: String, images: Images, hasPng: Boolean,
        queue: QueueManifest, previous: SavedFrame?, instant: Boolean = false,
    ) {
        if (!screenOn()) return skipUpdate("screen_off_before_change")
        val entries = queue.entries
        if (entries.isEmpty()) return skipUpdate("empty_queue")
        val previousPosition = queue.positionOf(previous)
        val slot = if (state.frame?.slot == 0) 1 else 0
        for (offset in 1..entries.size) {
            if (!screenOn()) return
            val position = (previousPosition + offset) % entries.size
            val entry = entries[position]
            if (hasPng && entry.matches(previous)) continue
            val staged = try {
                files.stage(entry, slot)
            } catch (error: IOException) {
                Log.w(TAG, "Cannot stage rotation frame", error)
                continue
            }
            images.keep(previous?.file, entry.file)
            images.get(previous)
            if (images.get(entry.file, staged) == null) continue
            if (!screenOn()) return
            cancelIdleSample()
            val next = SavedFrame(slot, position, entry.file, date, queue.revision, entry.recipe)
            active = Change(trigger, next, entry, previous, instant).also { it.images = images }
            scheduleFade()
            return
        }
        skipUpdate("no_next_png")
    }

    private fun decodeSize(): Size {
        var width = 1
        var height = 1
        for (surface in surfaces) {
            // Include the other live engine during the handoff from Lock to Home.
            if (surface.isPreview && !surface.drawable) continue
            width = maxOf(width, surface.size.width)
            height = maxOf(height, surface.size.height)
        }
        return Size(width, height)
    }

    private fun fadeImages(change: Change, target: Size): Images {
        val images = change.images
        if (images != null && images.covers(target)) return images
        images?.release()
        return Images(target).also { change.images = it }
    }

    private fun decode(file: File, target: Size): Bitmap? {
        if (!screenOn() || !file.isFile) return null
        val source = ImageDecoder.createSource(file)
        fun decodeWith(allocator: Int) = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            decoder.allocator = allocator
            val original = info.size
            // Match the cover crop in draw() and preserve the PNG's aspect ratio.
            val scale = maxOf(target.width.toDouble() / original.width, target.height.toDouble() / original.height)
            if (scale < 1.0) {
                decoder.setTargetSize(
                    (original.width * scale).roundToInt().coerceAtLeast(1),
                    (original.height * scale).roundToInt().coerceAtLeast(1),
                )
            }
        }
        try {
            // HARDWARE keeps one GPU-readable copy during the fade. A software ARGB_8888
            // bitmap can also need an uploaded texture; RGB_565 can band pastel gradients.
            return decodeWith(ImageDecoder.ALLOCATOR_HARDWARE)
        } catch (_: IOException) {
            // Retry through the software decoder.
        } catch (_: RuntimeException) {
        } catch (_: OutOfMemoryError) {
        }
        if (!screenOn()) return null
        return try {
            decodeWith(ImageDecoder.ALLOCATOR_SOFTWARE)
        } catch (error: Exception) {
            Log.w(TAG, "Cannot decode rotation PNG", error)
            null
        } catch (error: OutOfMemoryError) {
            Log.w(TAG, "Cannot allocate rotation bitmap", error)
            null
        }
    }

    private val fade = Choreographer.FrameCallback { drawTransition() }
    private val previewFade = Choreographer.FrameCallback { drawPreviewTransition() }

    private fun fadeAlpha(elapsed: Long) =
        (elapsed.coerceAtMost(FADE_MS) * 255 / FADE_MS).toInt().coerceAtLeast(1)

    private fun drawPreviewTransition() {
        val change = preview ?: return
        if (!refreshScreenState()) return
        val finished = SystemClock.elapsedRealtime() - change.startedAt >= FADE_MS
        surfaces.filter { it.isPreview && it.drawable }.forEach { drawPreview(it, change) }
        if (finished) stopPreviewFade() else Choreographer.getInstance().postFrameCallback(previewFade)
    }

    private fun drawPreview(surface: RotationSurface, change: PreviewChange): Boolean =
        surface.draw(change.images, null, change.image, fadeAlpha(SystemClock.elapsedRealtime() - change.startedAt))

    private fun stopPreviewFade() {
        Choreographer.getInstance().removeFrameCallback(previewFade)
        preview?.images?.release()
        preview = null
    }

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
            releaseImages(change)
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
        if (debuggable && !handler.hasCallbacks(samplePeak)) samplePeak.run()
    }

    private fun validateChange(change: Change, queue: QueueManifest): Boolean {
        if (lastMode == "never") return true
        change.previous = change.previous?.takeUnless(queue::invalidates)
        if (!queue.invalidates(change.next)) return true
        complete(change, "queue_pruned", redrawPrevious = !change.instant && !queue.lastFavoriteRemoval)
        surfaces.forEach { it.presented = false }
        return false
    }

    private fun drawTransition() {
        val change = active ?: return
        if (!refreshScreenState()) return
        val live = surfaces.filter { it.liveDrawable }
        if (live.isEmpty()) return interrupt(change, "surface_unavailable")
        val images = fadeImages(change, decodeSize())
        val next = images.get(change.next)
        if (!refreshScreenState()) return
        if (next == null) return complete(change, "png_unavailable")
        val elapsed = change.elapsedFade()
        val alpha = if (change.instant) 255 else fadeAlpha(elapsed)
        // The last frame can run before the queued FileObserver callback.
        if (alpha == 255 && !validateChange(change, files.readQueue())) return update()
        val current = images.get(change.previous)
        var posted = false
        for (surface in live) {
            if (surface.draw(images, current, next, alpha, wait = alpha == 255)) {
                posted = true
            } else if (alpha == 255) {
                surface.presented = false
            }
        }
        if (posted && alpha == 255) {
            // The staged slot also serves redraws if publication has to wait for a retry.
            change.duration = elapsed
            releaseImages(change)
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

        // Drawing can block while Dart publishes a prune in the other process.
        if (!validateChange(change, files.readQueue())) return update()
        if (finishChange(change) && (pendingUnlocks.isNotEmpty() || live.any { !it.presented })) update()
    }

    private fun finishChange(change: Change): Boolean {
        // Keep the staged frame and its trigger until the frame and the remaining IDs commit together.
        stopFadeCallbacks()
        if (!saveState(change)) return false
        files.recordPresented(change.next)
        if (pendingUnlocks.firstOrNull() === change.trigger) pendingUnlocks.removeFirst()
        complete(change, "ok")
        return true
    }

    private fun releaseImages(change: Change) {
        change.images?.release()
        change.images = null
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

    private fun complete(change: Change, status: String, redrawPrevious: Boolean = !change.instant) {
        active = null
        stopFadeCallbacks()
        releaseImages(change)
        val on = screenOn()
        record {
            if (on) change.peakPssKiB = maxOf(change.peakPssKiB, pssKiB())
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
                .put("peakPssKiB", change.peakPssKiB)
        }
        if (status != "ok") {
            if (redrawPrevious && change.fadeStartedAt != null && on && !destroying) {
                val showing = surfaces.filter { it.liveDrawable }
                if (showing.isNotEmpty()) {
                    val images = Images(decodeSize())
                    try {
                        val current = images.get(change.previous)
                        showing.forEach { it.draw(images, current, retryDroppedFrame = true) }
                    } finally {
                        images.release()
                    }
                }
            }
            return
        }
        if (!debuggable) return
        val sample = Runnable {
            idleSample = null
            if (screenOn() && active == null) {
                record { event("idle", change.trigger).put("idlePssKiB", pssKiB()).put("screenOn", true) }
            }
        }
        idleSample = sample
        handler.postDelayed(sample, 1_000)
    }

    private fun cancelIdleSample() {
        idleSample?.let(handler::removeCallbacks)
        idleSample = null
    }

    private inline fun record(event: () -> JSONObject) {
        if (!debuggable) return
        if (deferredEvents.size == MAX_DEFERRED_EVENTS) deferredEvents.removeFirst()
        deferredEvents.addLast(event())
        flushEvents()
    }

    private fun flushEvents() {
        while (deferredEvents.isNotEmpty() && screenOn()) {
            files.record(deferredEvents.removeFirst())
        }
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
        // Tablets (smallest width >= 600 dp) use a 0.75 surface; phones use full size.
        const val TABLET_MIN_WIDTH_DP = 600
        const val TABLET_SURFACE_SCALE = 0.75f
        const val FADE_MS = 1_000L
        const val FIRST_SAVE_RETRY_MS = 1_000L
        const val MAX_SAVE_RETRY_MS = 60_000L
        const val MAX_FRAME_RETRIES = 3
        const val MAX_REDRAW_RETRIES = 5
        const val MAX_DEFERRED_EVENTS = 32
    }
}
