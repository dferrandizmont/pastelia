package es.pastelia.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.UUID

internal class FavoritesBackupFiles(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private sealed interface Operation {
        data class Open(val maxBytes: Int) : Operation
        data class Save(val stagedFile: File) : Operation
    }

    private data class Reply(val attachment: Any, val result: MethodChannel.Result)

    private class Selection(val operation: Operation, var reply: Reply? = null) {
        var transferring = false
    }

    private data class Outcome(val value: Any? = null, val error: String? = null) {
        fun send(reply: MethodChannel.Result) {
            if (error == null) reply.success(value)
            else reply.error(error, null, null)
        }
    }

    private class TooLarge : IOException()

    private val channel = MethodChannel(messenger, "es.pastelia.app/favorites_backup")
    private val resolver = activity.applicationContext.contentResolver
    private val attachment = Any()

    init {
        channel.setMethodCallHandler(::pick)
    }

    private fun pick(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "recoverLostSelection") {
            recoverLostSelection(result)
            return
        }
        if (pending != null) {
            result.error("BUSY", null, null)
            return
        }

        val intent: Intent
        val operation: Operation
        when (call.method) {
            "open" -> {
                val maxBytes = call.argument<Int>("maxBytes")
                if (maxBytes == null || maxBytes <= 0) {
                    result.error("INVALID_ARGUMENTS", null, null)
                    return
                }
                intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply { type = "*/*" }
                operation = Operation.Open(maxBytes)
            }
            "save" -> {
                val name = call.argument<String>("name")
                val bytes = call.argument<ByteArray>("bytes")
                if (name.isNullOrBlank() || bytes == null) {
                    result.error("INVALID_ARGUMENTS", null, null)
                    return
                }
                val file = File(activity.cacheDir, "pastelia-favorites-${UUID.randomUUID()}.json")
                try {
                    file.writeBytes(bytes)
                } catch (_: IOException) {
                    file.delete()
                    result.error("IO", null, null)
                    return
                }
                intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    type = "application/json"
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                operation = Operation.Save(file)
            }
            else -> {
                result.notImplemented()
                return
            }
        }

        intent.addCategory(Intent.CATEGORY_OPENABLE)
        val selection = Selection(operation, Reply(attachment, result))
        pending = selection
        try {
            activity.startActivityForResult(intent, REQUEST_CODE)
        } catch (_: ActivityNotFoundException) {
            finish(selection, Outcome(error = "UNAVAILABLE"))
        } catch (_: RuntimeException) {
            finish(selection, Outcome(error = "IO"))
        }
    }

    fun saveInstanceState(outState: Bundle) {
        val selection = pending ?: return
        if (selection.transferring) return
        val state = Bundle().apply {
            putString("process", processToken)
            when (val operation = selection.operation) {
                is Operation.Open -> putInt("maxBytes", operation.maxBytes)
                is Operation.Save -> putString("file", operation.stagedFile.name)
            }
        }
        outState.putBundle(STATE_KEY, state)
    }

    fun restoreInstanceState(savedState: Bundle?) {
        val state = savedState?.getBundle(STATE_KEY) ?: return
        // The live process already owns the selection or has consumed its result.
        if (pending != null || state.getString("process") == processToken) return
        val file = state.getString("file")
        val maxBytes = state.getInt("maxBytes")
        val operation = when {
            file != null -> Operation.Save(File(activity.cacheDir, file))
            maxBytes > 0 -> Operation.Open(maxBytes)
            else -> return
        }
        pending = Selection(operation)
    }

    private fun recoverLostSelection(result: MethodChannel.Result) {
        val outcome = recovered
        val selection = pending
        when {
            outcome != null -> {
                recovered = null
                outcome.send(result)
            }
            selection != null && selection.reply == null -> {
                // Dart may ask before Android has delivered the picker result.
                selection.reply = Reply(attachment, result)
            }
            else -> result.success(null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val selection = pending ?: return true
        if (selection.transferring) return true
        val uri = data?.data
        when {
            resultCode == Activity.RESULT_CANCELED -> finish(selection, Outcome())
            resultCode != Activity.RESULT_OK || uri == null -> finish(selection, Outcome(error = "IO"))
            else -> {
                selection.transferring = true
                val resolver = this.resolver
                Thread {
                    val outcome = runCatching {
                        when (val operation = selection.operation) {
                            is Operation.Open -> read(resolver, uri, operation.maxBytes)
                            is Operation.Save -> write(resolver, uri, operation.stagedFile)
                        }
                    }.fold(
                        onSuccess = { Outcome(value = it) },
                        onFailure = { error ->
                            val code = if (error is TooLarge) "TOO_LARGE" else "IO"
                            Outcome(error = code)
                        },
                    )
                    mainHandler.post { finish(selection, outcome) }
                }.start()
            }
        }
        return true
    }

    fun close() {
        channel.setMethodCallHandler(null)
        val selection = pending ?: return
        val reply = selection.reply
        if (reply != null && reply.attachment === attachment) {
            selection.reply = null
            reply.result.error("UNAVAILABLE", null, null)
        }
        if (activity.isFinishing && !selection.transferring) finish(selection, Outcome())
    }

    private companion object {
        const val REQUEST_CODE = 0x5042
        const val STATE_KEY = "es.pastelia.app.favorites_backup.pending"
        val processToken = UUID.randomUUID().toString()
        val mainHandler = Handler(Looper.getMainLooper())

        // Keep the transfer and its result alive across Activity/engine recreation.
        var pending: Selection? = null
        var recovered: Outcome? = null

        fun finish(selection: Selection, outcome: Outcome) {
            if (pending !== selection) return
            pending = null
            (selection.operation as? Operation.Save)?.stagedFile?.delete()
            val reply = selection.reply?.result
            if (reply != null) outcome.send(reply)
            else if (outcome.value != null || outcome.error != null) recovered = outcome
        }

        fun read(resolver: ContentResolver, uri: Uri, maxBytes: Int): ByteArray {
            val stream = resolver.openInputStream(uri) ?: throw IOException()
            return stream.use {
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                while (true) {
                    // One extra byte distinguishes an exact fit from a larger document.
                    val remaining = maxBytes - output.size()
                    val count = it.read(buffer, 0, minOf(buffer.size - 1, remaining) + 1)
                    if (count < 0) break
                    if (count > remaining) throw TooLarge()
                    output.write(buffer, 0, count)
                }
                output.toByteArray()
            }
        }

        fun write(resolver: ContentResolver, uri: Uri, stagedFile: File): Boolean {
            stagedFile.inputStream().use { source ->
                val stream = try {
                    resolver.openOutputStream(uri, "wt")
                } catch (error: Exception) {
                    when (error) {
                        is UnsupportedOperationException,
                        is IllegalArgumentException,
                        is FileNotFoundException -> resolver.openOutputStream(uri)
                        else -> throw error
                    }
                } ?: throw IOException()
                stream.use { source.copyTo(it) }
            }
            return true
        }
    }
}
