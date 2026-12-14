package es.pastelia.app.rotation

import android.util.AtomicFile
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.nio.file.Files
import java.nio.file.NoSuchFileException
import java.nio.file.StandardCopyOption
import java.nio.file.StandardOpenOption

internal data class QueueEntry(
    val file: String,
    val recipe: String,
    val sha256: String,
    val legacyFile: String?,
) {
    fun matches(frame: SavedFrame?) = frame != null &&
        (file == frame.file || if (frame.recipe != null) recipe == frame.recipe else legacyFile == frame.file)
}

internal data class QueueManifest(
    val entries: List<QueueEntry> = emptyList(),
    val revision: Int = 0,
    val lastFavoriteRemoval: Boolean = false,
) {
    fun positionOf(frame: SavedFrame?) = entries.indexOfFirst { it.matches(frame) }

    // Surprise refills can replace every entry while the current wallpaper is
    // still valid. Only an explicit prune changes the revision.
    fun invalidates(frame: SavedFrame) =
        frame.queueRevision != revision && positionOf(frame) == -1

    fun savedFrameStatus(frame: SavedFrame?): SavedFrameStatus = when {
        frame != null && !invalidates(frame) -> SavedFrameStatus.CURRENT
        lastFavoriteRemoval && entries.isEmpty() -> SavedFrameStatus.AWAITING_REPLACEMENT
        lastFavoriteRemoval -> SavedFrameStatus.REPLACEMENT_READY
        frame != null -> SavedFrameStatus.INVALIDATED
        else -> SavedFrameStatus.CURRENT
    }
}

internal enum class SavedFrameStatus { CURRENT, INVALIDATED, AWAITING_REPLACEMENT, REPLACEMENT_READY }

internal data class SavedFrame(
    val slot: Int,
    val position: Int,
    val file: String,
    val dailyDate: String?,
    val queueRevision: Int,
    val recipe: String?,
)

internal enum class UnlockPhase { WAITING, LOCKED, PRESENT }

internal data class UnlockCycle(val id: Long = 0, val phase: UnlockPhase? = null) {
    fun next(phase: UnlockPhase) = UnlockCycle(id + 1, phase)
}

internal data class RotationState(
    val frame: SavedFrame? = null,
    val unlockBoot: Int = -1,
    val unlockCycle: UnlockCycle = UnlockCycle(),
    val pendingUnlockIds: List<String> = emptyList(),
)

internal const val MAX_PENDING_UNLOCKS = 2

internal data class RecentRotationRecipe(val recipe: String, val file: String?)

internal const val MAX_RECENT_RECIPES = 6

internal fun List<RecentRotationRecipe>.withPresented(frame: RecentRotationRecipe): List<RecentRotationRecipe> {
    val older = if (firstOrNull()?.recipe == frame.recipe) drop(1) else this
    return listOf(frame) + older.take(MAX_RECENT_RECIPES - 1)
}

internal class RecentFrameRecording(private val recipes: File) {
    private var recorded = false

    fun record(onlyIfNeeded: Boolean, write: () -> Boolean) {
        // Disabling rotation detaches the list even if this process misses "never".
        if (!onlyIfNeeded || !recorded || !recipes.isFile) recorded = write()
    }
}

internal class RotationFiles(filesDir: File) {
    private val modeFile = File(filesDir, "rotation-mode")
    private val scaleFile = File(filesDir, "rotation-scale")
    private val directory = File(filesDir, "rotation").apply { mkdirs() }
    val queue = File(directory, "queue")
    private val state = AtomicFile(File(directory, "frame.json"))
    private val journal = File(directory, "events.jsonl")
    private val recentDirectory = File(directory, "recent")
    private val recent = File(recentDirectory, "recipes.json")
    private val recentRecording = RecentFrameRecording(recent)

    fun mode(): String = try {
        modeFile.readText().trim()
    } catch (_: IOException) {
        "never"
    }

    fun surfaceScaleOverride(): Float? = try {
        scaleFile.readText().trim().toFloatOrNull()?.takeIf { it > 0f && it <= 1f }
    } catch (_: IOException) {
        null
    }

    fun readQueue(): QueueManifest = try {
        val json = JSONObject(File(queue, "manifest.json").readText())
        val entries = json.getJSONArray("entries")
        require(entries.length() <= 50)
        QueueManifest(parseEntries(entries), json.optInt("queueRevision"), json.optBoolean("lastFavoriteRemoval"))
    } catch (_: FileNotFoundException) {
        QueueManifest()
    } catch (error: Exception) {
        Log.w(TAG, "Cannot read rotation queue", error)
        QueueManifest()
    }

    private fun parseEntries(entries: JSONArray) = List(entries.length()) { index ->
        val item = entries.getJSONObject(index)
        val file = item.getString("file")
        val recipe = item.getString("recipe")
        val digest = item.getString("sha256")
        require(file.endsWith(".png") && digestPattern.matches(file.removeSuffix(".png")))
        require(recipe.isNotBlank() && digestPattern.matches(digest))
        val legacyFile = item.optString("legacyFile").takeIf {
            it.endsWith(".png") && digestPattern.matches(it.removeSuffix(".png"))
        }
        QueueEntry(file, recipe, digest, legacyFile)
    }

    fun queuedPng(entry: QueueEntry) = File(queue, entry.file)

    fun recentRecipes(): List<Map<String, String>> {
        if (mode() == "never") return emptyList()
        return readRecentRecipes().map { entry ->
            buildMap {
                put("recipe", entry.recipe)
                existingQueueFile(entry.file)?.let { put("pngPath", it.absolutePath) }
            }
        }
    }

    fun recordPresented(frame: SavedFrame, onlyIfNeeded: Boolean = false) {
        recentRecording.record(onlyIfNeeded) { writePresented(frame) }
    }

    private fun writePresented(frame: SavedFrame): Boolean {
        val recipe = frame.recipe?.takeIf { it.isNotBlank() } ?: return false
        if (!recentDirectory.isDirectory || mode() == "never") return false
        return try {
            // Stage in the active directory before reading the previous list.
            // Disabling rotation detaches this directory, including any staged write.
            val staged = File.createTempFile("recipes-", ".pending", recentDirectory)
            try {
                if (mode() == "never") return false
                val previous = readRecentRecipes()
                val next = previous.withPresented(RecentRotationRecipe(recipe, existingQueueFile(frame.file)?.name))
                if (next != previous) {
                    val json = JSONArray()
                    next.forEach { entry ->
                        json.put(JSONObject().put("recipe", entry.recipe).put("file", entry.file))
                    }
                    publishAtomically(staged, recent, json.toString().toByteArray())
                }
                true
            } finally {
                staged.delete()
            }
        } catch (_: NoSuchFileException) {
            false
        } catch (error: IOException) {
            Log.w(TAG, "Cannot write recent rotation recipes", error)
            false
        }
    }

    private fun readRecentRecipes(): List<RecentRotationRecipe> = try {
        val json = JSONArray(recent.readText())
        (0 until minOf(json.length(), MAX_RECENT_RECIPES)).mapNotNull { index ->
            val item = json.optJSONObject(index) ?: return@mapNotNull null
            val recipe = (item.opt("recipe") as? String)?.takeIf { it.isNotBlank() }
                ?: return@mapNotNull null
            RecentRotationRecipe(recipe, item.opt("file") as? String)
        }
    } catch (_: FileNotFoundException) {
        emptyList()
    } catch (error: Exception) {
        Log.w(TAG, "Cannot read recent rotation recipes", error)
        emptyList()
    }

    private fun existingQueueFile(name: String?): File? = name
        ?.takeIf { it.endsWith(".png") && digestPattern.matches(it.removeSuffix(".png")) }
        ?.let { File(queue, it).takeIf(File::isFile) }

    fun savedPng(slot: Int) = File(directory, "frame-$slot.png")

    fun readState(): RotationState = try {
        val json = JSONObject(String(state.readFully(), Charsets.UTF_8))
        val frame = if (json.has("slot")) {
            val slot = json.getInt("slot")
            require(slot in 0..1)
            SavedFrame(
                slot,
                json.getInt("position"),
                json.getString("file"),
                json.optString("dailyDate").ifEmpty { null },
                json.optInt("queueRevision"),
                json.optString("recipe").ifEmpty { null },
            )
        } else null
        val pending = json.optJSONArray("pendingUnlockIds")
        val phase = UnlockPhase.entries.firstOrNull { it.name == json.optString("unlockPhase") }
        RotationState(
            frame,
            json.optInt("unlockBoot", -1),
            UnlockCycle(
                json.optLong("unlockCycle", 0),
                // Older WAITING states were also saved at initial attachment, without a wake.
                phase.takeUnless { it == UnlockPhase.WAITING && pending == null },
            ),
            if (pending == null) {
                listOfNotNull(json.optString("pendingUnlockId").ifEmpty { null })
            } else {
                (0 until minOf(pending.length(), MAX_PENDING_UNLOCKS))
                    .map { pending.optString(it) }.filter { it.isNotEmpty() }.distinct()
            },
        )
    } catch (_: FileNotFoundException) {
        RotationState()
    } catch (error: Exception) {
        Log.w(TAG, "Cannot read saved wallpaper state", error)
        RotationState()
    }

    fun stage(entry: QueueEntry, slot: Int): File {
        val source = queuedPng(entry)
        val target = savedPng(slot)
        val staged = File.createTempFile("frame-", ".pending", directory)
        try {
            // Both directories are in filesDir. A hard link keeps the last
            // displayed frame available across queue replacement and cleanup.
            Files.delete(staged.toPath())
            try {
                Files.createLink(staged.toPath(), source.toPath())
            } catch (_: IOException) {
                source.copyTo(staged)
            }
            if (!staged.renameTo(target)) throw IOException("Cannot stage wallpaper")
            return target
        } finally {
            staged.delete()
        }
    }

    fun publish(rotation: RotationState) {
        val json = JSONObject()
            .put("unlockBoot", rotation.unlockBoot)
            .put("unlockCycle", rotation.unlockCycle.id)
            .put("unlockPhase", rotation.unlockCycle.phase?.name)
            .put("pendingUnlockIds", JSONArray(rotation.pendingUnlockIds))
        rotation.frame?.let {
            json.put("slot", it.slot)
                .put("position", it.position)
                .put("file", it.file)
                .put("dailyDate", it.dailyDate)
                .put("queueRevision", it.queueRevision)
                .put("recipe", it.recipe)
        }
        val staged = File(directory, "frame.json.new")
        try {
            staged.createNewFile()
            publishAtomically(staged, state.baseFile, json.toString().toByteArray())
        } finally {
            staged.delete()
        }
    }

    private fun publishAtomically(staged: File, target: File, bytes: ByteArray) {
        Files.write(
            staged.toPath(), bytes,
            StandardOpenOption.WRITE, StandardOpenOption.TRUNCATE_EXISTING, StandardOpenOption.SYNC,
        )
        // AtomicFile.finishWrite logs rename failures instead of reporting them to the caller.
        Files.move(staged.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE)
    }

    fun record(event: JSONObject) {
        val line = event.put("pid", android.os.Process.myPid()).toString() + "\n"
        try {
            journal.appendText(line)
        } catch (error: IOException) {
            Log.w(TAG, "Cannot write rotation measurement", error)
        }
    }

    private companion object {
        const val TAG = "PasteliaRotation"
        val digestPattern = Regex("[0-9a-f]{64}")
    }
}
