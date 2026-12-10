package es.pastelia.app.rotation

import android.util.AtomicFile
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.nio.file.Files

internal data class QueueEntry(val file: String, val recipe: String, val sha256: String)

internal data class SavedFrame(
    val slot: Int,
    val position: Int,
    val file: String,
    val dailyDate: String?,
)

internal class RotationFiles(filesDir: File) {
    private val modeFile = File(filesDir, "rotation-mode")
    private val directory = File(filesDir, "rotation").apply { mkdirs() }
    private val queue = File(directory, "queue")
    private val state = AtomicFile(File(directory, "frame.json"))
    private val journal = File(directory, "events.jsonl")

    fun mode(): String = try {
        modeFile.readText().trim()
    } catch (_: IOException) {
        "never"
    }

    fun entries(): List<QueueEntry> = try {
        val entries = JSONObject(File(queue, "manifest.json").readText()).getJSONArray("entries")
        require(entries.length() <= 30)
        parseEntries(entries)
    } catch (_: FileNotFoundException) {
        emptyList()
    } catch (error: Exception) {
        Log.w(TAG, "Cannot read rotation queue", error)
        emptyList()
    }

    private fun parseEntries(entries: JSONArray) = List(entries.length()) { index ->
        val item = entries.getJSONObject(index)
        val file = item.getString("file")
        val recipe = item.getString("recipe")
        val digest = item.getString("sha256")
        require(file.endsWith(".png") && digestPattern.matches(file.removeSuffix(".png")))
        require(recipe.isNotBlank() && digestPattern.matches(digest))
        QueueEntry(file, recipe, digest)
    }

    fun queuedPng(entry: QueueEntry) = File(queue, entry.file)

    fun savedPng(slot: Int) = File(directory, "frame-$slot.png")

    fun savedFrame(): SavedFrame? = try {
        val json = JSONObject(String(state.readFully(), Charsets.UTF_8))
        val slot = json.getInt("slot")
        require(slot in 0..1)
        SavedFrame(
            slot,
            json.getInt("position"),
            json.getString("file"),
            json.optString("dailyDate").ifEmpty { null },
        )
    } catch (_: FileNotFoundException) {
        null
    } catch (error: Exception) {
        Log.w(TAG, "Cannot read saved wallpaper state", error)
        null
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

    fun publish(frame: SavedFrame) {
        val bytes = JSONObject()
            .put("slot", frame.slot)
            .put("position", frame.position)
            .put("file", frame.file)
            .put("dailyDate", frame.dailyDate)
            .toString().toByteArray()
        val stream = state.startWrite()
        try {
            stream.write(bytes)
            state.finishWrite(stream)
        } catch (error: IOException) {
            state.failWrite(stream)
            throw error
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
