package es.pastelia.app.rotation

import android.util.AtomicFile
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

internal data class QueueEntry(
    val file: String,
    val recipe: String,
    val sha256: String,
    val legacyFile: String?,
) {
    fun matches(frame: SavedFrame?) = frame != null &&
        (file == frame.file || if (frame.recipe != null) recipe == frame.recipe else legacyFile == frame.file)
}

internal data class QueueManifest(val entries: List<QueueEntry> = emptyList(), val revision: Int = 0) {
    fun positionOf(frame: SavedFrame?) = entries.indexOfFirst { it.matches(frame) }

    // Surprise refills can replace every entry while the current wallpaper is
    // still valid. Only an explicit prune changes the revision.
    fun invalidates(frame: SavedFrame) =
        frame.queueRevision != revision && positionOf(frame) == -1
}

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

internal class RotationFiles(filesDir: File) {
    private val modeFile = File(filesDir, "rotation-mode")
    private val scaleFile = File(filesDir, "rotation-scale")
    private val directory = File(filesDir, "rotation").apply { mkdirs() }
    val queue = File(directory, "queue")
    private val state = AtomicFile(File(directory, "frame.json"))
    private val journal = File(directory, "events.jsonl")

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
        QueueManifest(parseEntries(entries), json.optInt("queueRevision"))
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
        val bytes = json.toString().toByteArray()
        val staged = File(directory, "frame.json.new")
        try {
            staged.outputStream().use { stream ->
                stream.write(bytes)
                stream.fd.sync()
            }
            // AtomicFile.finishWrite logs rename failures instead of reporting them to the caller.
            Files.move(staged.toPath(), state.baseFile.toPath(), StandardCopyOption.ATOMIC_MOVE)
        } finally {
            staged.delete()
        }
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
