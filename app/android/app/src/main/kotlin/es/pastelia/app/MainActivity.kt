package es.pastelia.app

import android.app.WallpaperManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import es.pastelia.app.rotation.RotationFiles
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.IOException

class MainActivity : FlutterActivity() {
    private var wallpaperChannel: MethodChannel? = null
    private var favoritesBackupFiles: FavoritesBackupFiles? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        favoritesBackupFiles?.restoreInstanceState(savedInstanceState)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        favoritesBackupFiles?.saveInstanceState(outState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        favoritesBackupFiles = FavoritesBackupFiles(this, messenger)
        val context = applicationContext
        wallpaperChannel = MethodChannel(
            messenger,
            "es.pastelia.app/wallpaper",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "saveImage") {
                    saveImage(context, call.arguments as? Map<*, *>, result)
                    return@setMethodCallHandler
                }
                if (call.method == "openLiveWallpaperPicker") {
                    runOnUiThread {
                        result.success(openLiveWallpaperPicker())
                    }
                    return@setMethodCallHandler
                }
                if (call.method == "isRotationWallpaperActive") {
                    result.success(rotationWallpaperState(context))
                    return@setMethodCallHandler
                }
                if (call.method == "recentRotationRecipes") {
                    result.success(RotationFiles(context.filesDir).recentRecipes())
                    return@setMethodCallHandler
                }
                if (call.method != "setWallpaper") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val arguments = call.arguments as? Map<*, *>
                val path = arguments?.get("path") as? String
                val flags = when (arguments?.get("target")) {
                    "home" -> WallpaperManager.FLAG_SYSTEM
                    "lock" -> WallpaperManager.FLAG_LOCK
                    "both" -> WallpaperManager.FLAG_SYSTEM or WallpaperManager.FLAG_LOCK
                    else -> null
                }
                if (path.isNullOrBlank() || flags == null) {
                    result.error("INVALID_ARGUMENTS", null, null)
                    return@setMethodCallHandler
                }
                try {
                    val manager = WallpaperManager.getInstance(context)
                    if (!manager.isWallpaperSupported) {
                        result.error("UNSUPPORTED", null, null)
                    } else if (!manager.isSetWallpaperAllowed) {
                        result.error("DENIED", null, null)
                    } else {
                        val id = File(path).inputStream().use { stream ->
                            manager.setStream(stream, null, false, flags)
                        }
                        if (id > 0) result.success(true)
                        else result.error("IO", null, null)
                    }
                } catch (_: SecurityException) {
                    result.error("DENIED", null, null)
                } catch (_: IOException) {
                    result.error("IO", null, null)
                } catch (_: RuntimeException) {
                    result.error("UNKNOWN", null, null)
                }
            }
        }
    }

    /**
     * Copies the PNG at `path` into `Pictures/<album>/` through MediaStore.
     * minSdk is 29, where an app writes its own media with no permission, so
     * nothing is asked for and the manifest declares nothing for it. The entry
     * is pending while it is written and removed again if the copy fails.
     */
    private fun saveImage(
        context: android.content.Context,
        arguments: Map<*, *>?,
        result: MethodChannel.Result,
    ) {
        val path = arguments?.get("path") as? String
        val album = arguments?.get("album") as? String
        if (path.isNullOrBlank() || album.isNullOrBlank() || album.contains('/')) {
            result.error("INVALID_ARGUMENTS", null, null)
            return
        }
        val file = File(path)
        val resolver = context.contentResolver
        var uri: android.net.Uri? = null
        try {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, file.name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(
                    MediaStore.Images.Media.RELATIVE_PATH,
                    Environment.DIRECTORY_PICTURES + "/" + album,
                )
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            if (uri == null) {
                result.error("IO", null, null)
                return
            }
            val output = resolver.openOutputStream(uri)
            if (output == null) {
                resolver.delete(uri, null, null)
                result.error("IO", null, null)
                return
            }
            output.use { target -> file.inputStream().use { it.copyTo(target) } }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            result.success(true)
        } catch (_: SecurityException) {
            uri?.let { resolver.delete(it, null, null) }
            result.error("DENIED", null, null)
        } catch (_: IOException) {
            uri?.let { resolver.delete(it, null, null) }
            result.error("IO", null, null)
        } catch (_: RuntimeException) {
            uri?.let { resolver.delete(it, null, null) }
            result.error("UNKNOWN", null, null)
        }
    }

    /**
     * Opens the system's live wallpaper picker pointing at Pastelia's rotation
     * service, falling back to the generic live wallpaper chooser. Returns
     * false when the service is not declared in this build (release omits it)
     * or when no activity handles either intent.
     */
    private fun openLiveWallpaperPicker(): Boolean {
        if (isFinishing || isDestroyed) return false
        val component = ComponentName(packageName, ROTATION_WALLPAPER_SERVICE)
        if (!hasWallpaperService(component)) return false
        val intents = listOf(
            Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER).apply {
                putExtra(WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT, component)
            },
            Intent(WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER),
        )
        for (intent in intents) {
            // A task of its own: some OEM pickers (OxygenOS) stay open after
            // applying, and inside Pastelia's task the launcher icon would
            // bring back the picker instead of the app.
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Fall through to the generic chooser.
            } catch (_: SecurityException) {
                // Some OEM pickers restrict the direct action; try the fallback.
            } catch (_: RuntimeException) {
                // Avoid crashing if the system rejects the intent.
            }
        }
        return false
    }

    private fun rotationWallpaperState(context: android.content.Context): String = try {
        val manager = WallpaperManager.getInstance(context)
        val service = ComponentName(context.packageName, ROTATION_WALLPAPER_SERVICE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val home = manager.getWallpaperInfo(WallpaperManager.FLAG_SYSTEM)?.component == service
            val lockInfo = manager.getWallpaperInfo(WallpaperManager.FLAG_LOCK)
            val lock = lockInfo?.component == service ||
                (home && lockInfo == null && manager.getWallpaperId(WallpaperManager.FLAG_LOCK) < 0)
            when {
                home && lock -> "both"
                home -> "home"
                lock -> "lock"
                else -> "none"
            }
        } else {
            // Before Android 14 the lock screen cannot be read separately: do
            // not claim «only Home».
            @Suppress("DEPRECATION")
            val home = manager.wallpaperInfo?.component == service
            if (home) "both" else "none"
        }
    } catch (_: RuntimeException) {
        "unknown"
    }

    private fun hasWallpaperService(component: ComponentName): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getServiceInfo(
                component,
                PackageManager.ComponentInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getServiceInfo(component, 0)
        }
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    } catch (_: RuntimeException) {
        false
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (favoritesBackupFiles?.onActivityResult(requestCode, resultCode, data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        favoritesBackupFiles?.close()
        favoritesBackupFiles = null
        wallpaperChannel?.setMethodCallHandler(null)
        wallpaperChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private companion object {
        const val ROTATION_WALLPAPER_SERVICE =
            "es.pastelia.app.rotation.RotationWallpaperService"
    }
}
