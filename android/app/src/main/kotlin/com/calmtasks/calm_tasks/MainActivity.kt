package com.calmtasks.calm_tasks

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.webkit.MimeTypeMap
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity: local_auth (locked notes) needs one.
class MainActivity : FlutterFragmentActivity() {
    private var contactResult: MethodChannel.Result? = null
    private var photoResult: MethodChannel.Result? = null
    private var photoFile: File? = null
    private var channel: MethodChannel? = null
    private var pendingAction: String? = null
    private var permissionResult: MethodChannel.Result? = null
    private val backups by lazy { Backups(this) }
    private val location by lazy { WeatherLocation(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAction = actionOf(intent)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, UPDATE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateDir" -> {
                    val dir = File(cacheDir, "updates").apply { mkdirs() }
                    result.success(dir.path)
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("bad_args", "no path", null)
                    } else {
                        try {
                            installApk(File(path))
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, LINKS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> result.success(openLink(call.argument<String>("uri")))
                // App shortcuts: list the phone's apps (off the main
                // thread: it can take a moment), an app's icon, open one.
                "apps" -> Thread {
                    val l = Apps.list(this)
                    runOnUiThread { result.success(l) }
                }.start()
                "appIcon" -> Thread {
                    val b = Apps.icon(this, call.argument<String>("pkg") ?: "")
                    runOnUiThread { result.success(b) }
                }.start()
                "openApp" -> result.success(Apps.open(this, call.argument<String>("pkg") ?: ""))
                // Build 378: which phone a bug report is about.
                "device" -> result.success(
                    "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} · Android ${android.os.Build.VERSION.RELEASE}",
                )
                // Build 312: bug report screenshots go to the top of the
                // photos (Pictures/Calm Tasks), so they're the first one
                // offered when you tap + in the Claude chat.
                "toPhotos" -> Thread {
                    val n = toPhotos(call.argument<List<String>>("files") ?: emptyList())
                    runOnUiThread { result.success(n) }
                }.start()
                "share" -> result.success(
                    shareText(call.argument<String>("text"), call.argument<List<String>>("files") ?: emptyList()),
                )
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, FILES_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "filesDir" -> result.success(filesDir.path)
                // The picture on the clipboard (copied image), saved to a
                // temp file; null if there isn't one.
                "pasteImage" -> result.success(pastedImage())
                "secure" -> {
                    // Locked notes: no screenshots, blank in Recents.
                    val flag = android.view.WindowManager.LayoutParams.FLAG_SECURE
                    if (call.argument<Boolean>("on") == true) window.addFlags(flag) else window.clearFlags(flag)
                    result.success(null)
                }
                "open" -> {
                    val path = call.argument<String>("path")
                    result.success(path != null && openFile(File(path)))
                }
                                // A smaller JPEG copy (long side ≤ 1568 px) for ✨ hints.
                "shrinkImage" -> {
                    val path = call.argument<String>("path") ?: ""
                    Thread {
                        val out = shrinkImage(File(path))
                        runOnUiThread { result.success(out) }
                    }.start()
                }
                "seal" -> result.success(SecretBox.seal(call.argument<String>("text") ?: ""))
                "unseal" -> result.success(SecretBox.open(call.argument<String>("text") ?: ""))
                // Build 332: Vault (see VaultKey.kt). Values are never logged.
                "vaultWrap" -> result.success(VaultKey.wrap(call.argument<String>("text") ?: ""))
                "vaultUnwrap" -> result.success(VaultKey.unwrap(call.argument<String>("text") ?: ""))
                "vaultDrop" -> {
                    VaultKey.drop()
                    result.success(null)
                }
                "copySecret" -> {
                    VaultKey.copySecret(this, call.argument<String>("label") ?: "", call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "clearClipIf" -> {
                    VaultKey.clearIf(this, call.argument<String>("text") ?: "")
                    result.success(null)
                }
                // The camera app takes one photo into files/hint_shots (✨ hints).
                "takePhoto" -> {
                    photoResult?.success(null)
                    photoResult = result
                    // The manifest asks for CAMERA (barcode scanning), so
                    // Android wants it granted before the camera app opens.
                    if (checkSelfPermission(android.Manifest.permission.CAMERA) ==
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        launchCamera()
                    } else {
                        requestPermissions(arrayOf(android.Manifest.permission.CAMERA), PHOTO_PERMISSION)
                    }
                }
                // Android's contact picker: only the one person chosen is
                // shared with us (no contacts permission), and only the name
                // is read.
                "pickContact" -> {
                    contactResult?.success(null)
                    contactResult = result
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(
                            Intent(Intent.ACTION_PICK, android.provider.ContactsContract.Contacts.CONTENT_URI),
                            CONTACT_REQUEST,
                        )
                    } catch (_: Exception) {
                        contactResult = null
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, Backups.CHANNEL).setMethodCallHandler { call, result ->
            @Suppress("UNCHECKED_CAST")
            val args = (call.arguments as? Map<String, Any?>) ?: emptyMap()
            backups.handle(call.method, args, result)
        }

        MethodChannel(messenger, WeatherLocation.CHANNEL).setMethodCallHandler { call, result ->
            location.handle(call.method, result)
        }

        MethodChannel(messenger, Focus.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    Focus.show(
                        applicationContext,
                        call.argument<String>("title") ?: "Focus",
                        call.argument<Number>("endAt")?.toLong(),
                        call.argument<String>("pausedText"),
                        call.argument<String>("doneTitle") ?: "Focus done",
                        call.argument<String>("doneText") ?: "",
                    )
                    result.success(null)
                }
                "stop" -> {
                    Focus.stop(applicationContext)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, NOTIFY_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                                "state" -> result.success(notificationState())
                "bells" -> result.success(BuildBell.get(applicationContext))
                // Build 340: battery alerts.
                "batteryWatch" -> {
                    val id = call.argument<String>("id")
                    if (id != null) BatteryWatch.set(applicationContext, id, call.argument<String>("json"))
                    result.success(null)
                }
                "batterySamples" -> result.success(
                    BatteryWatch.samples(applicationContext, call.argument<String>("id") ?: ""),
                )
                "setBells" -> {
                    BuildBell.set(applicationContext, call.argument<String>("json") ?: "[]")
                    result.success(null)
                }
                // Build 328: the Clay bake timer's countdown + done alarm.
                "bake" -> {
                    val end = call.argument<Number>("endAt")?.toLong()
                    Bake.show(
                        applicationContext,
                        call.argument<String>("title") ?: "Baking",
                        end,
                        call.argument<String>("paused"),
                        call.argument<String>("doneTitle") ?: "Bake done",
                        call.argument<String>("doneText") ?: "",
                    )
                    result.success(null)
                }
                "bakeStop" -> {
                    Bake.stop(applicationContext)
                    result.success(null)
                }
                // A one-off note from the app (e.g. an API running low).
                "post" -> {
                    try {
                        Reminders.ensureChannel(applicationContext)
                        // Build 334: a tap opens what it's about (the test,
                        // render or question), not just the app.
                        val open = notifyOpen(
                            applicationContext,
                            call.argument<Int>("id") ?: 7_100_000,
                            call.argument<String>("open"),
                        )
                        val n = androidx.core.app.NotificationCompat.Builder(applicationContext, Reminders.CHANNEL_ID)
                            .setSmallIcon(R.drawable.ic_notification)
                            .setContentTitle(call.argument<String>("title") ?: "Calm Tasks")
                            .setContentText(call.argument<String>("text") ?: "")
                            .setStyle(androidx.core.app.NotificationCompat.BigTextStyle().bigText(call.argument<String>("text") ?: ""))
                            .setContentIntent(open)
                            .setAutoCancel(true)
                            .build()
                        NotificationManagerCompat.from(applicationContext)
                            .notify(call.argument<Int>("id") ?: 7_100_000, n)
                        result.success(true)
                    } catch (e: SecurityException) {
                        result.success(false)
                    }
                }
                "request" -> {
                    if (Build.VERSION.SDK_INT >= 33 && notificationState() == "ask") {
                        permissionResult?.success(notificationState())
                        permissionResult = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
                    } else {
                        result.success(notificationState())
                    }
                }
                "openSettings" -> {
                    val i = if (Build.VERSION.SDK_INT >= 26) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(android.net.Uri.fromParts("package", packageName, null))
                    }
                    try {
                        startActivity(i)
                    } catch (_: ActivityNotFoundException) {
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        channel = MethodChannel(messenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> {
                        Thread { Widgets.refreshAll(applicationContext) }.start()
                        result.success(null)
                    }
                    "takeLaunchAction" -> {
                        result.success(pendingAction)
                        pendingAction = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** "on", "off" (turned off; only Settings can fix it) or "ask". */
    private fun notificationState(): String {
        if (NotificationManagerCompat.from(this).areNotificationsEnabled()) return "on"
        if (Build.VERSION.SDK_INT < 33) return "off"
        val granted = ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) return "off"
        val asked = getSharedPreferences("reminders", MODE_PRIVATE).getBoolean("asked", false)
        // Android stops showing the prompt after it's been refused twice.
        return if (!asked || shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)) "ask" else "off"
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (location.onPermission(requestCode)) return
        if (requestCode == PHOTO_PERMISSION) {
            if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
                launchCamera()
            } else {
                photoResult?.success(null)
                photoResult = null
            }
            return
        }
        if (requestCode != PERMISSION_REQUEST) return
        getSharedPreferences("reminders", MODE_PRIVATE).edit().putBoolean("asked", true).apply()
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            Thread { Reminders.schedule(applicationContext) }.start()
        }
        permissionResult?.success(notificationState())
        permissionResult = null
    }

    @Deprecated("Activity result API is not used here")
    private fun shrinkImage(src: File): String? = try {
        val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        android.graphics.BitmapFactory.decodeFile(src.path, bounds)
        val long = maxOf(bounds.outWidth, bounds.outHeight)
        if (long <= 0) {
            null
        } else {
            var sample = 1
            while (long / (sample * 2) >= 1568) sample *= 2
            val bmp = android.graphics.BitmapFactory.decodeFile(
                src.path,
                android.graphics.BitmapFactory.Options().apply { inSampleSize = sample },
            )
            val scale = minOf(1f, 1568f / maxOf(bmp.width, bmp.height))
            val sized = if (scale < 1f) {
                android.graphics.Bitmap.createScaledBitmap(
                    bmp, (bmp.width * scale).toInt(), (bmp.height * scale).toInt(), true,
                )
            } else {
                bmp
            }
            val dir = File(filesDir, "hint_shots").apply { mkdirs() }
            val out = File(dir, "small_${System.currentTimeMillis()}.jpg")
            out.outputStream().use { sized.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, it) }
            out.path
        }
    } catch (_: Throwable) {
        null
    }

    /** The camera app takes one photo into files/hint_shots (✨ hints). */
    private fun launchCamera() {
        val dir = File(filesDir, "hint_shots").apply { mkdirs() }
        val f = File(dir, "shot_${System.currentTimeMillis()}.jpg")
        try {
            val uri = FileProvider.getUriForFile(this, "$packageName.updates", f)
            val i = Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE)
                .putExtra(android.provider.MediaStore.EXTRA_OUTPUT, uri)
                .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            photoFile = f
            @Suppress("DEPRECATION")
            startActivityForResult(i, PHOTO_REQUEST)
        } catch (_: Exception) {
            photoResult?.success(null)
            photoResult = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == CONTACT_REQUEST) {
            val r = contactResult
            contactResult = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) {
                r?.success(null)
                return
            }
            val name = try {
                contentResolver.query(
                    uri, arrayOf(android.provider.ContactsContract.Contacts.DISPLAY_NAME), null, null, null,
                )?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
            } catch (_: Exception) {
                null
            }
            r?.success(name)
            return
        }
                if (requestCode == PHOTO_REQUEST) {
            val r = photoResult
            val f = photoFile
            photoResult = null
            photoFile = null
            r?.success(if (resultCode == RESULT_OK && f != null && f.length() > 0) f.path else null)
            return
        }
        if (backups.onResult(requestCode, resultCode, data)) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        actionOf(intent)?.let { channel?.invokeMethod("launchAction", it) }
    }

    /** Android's share sheet with plain text (Test run reports). */
    private fun toPhotos(files: List<String>): Int {
        if (android.os.Build.VERSION.SDK_INT < 29) return 0
        var n = 0
        val base = filesDir.canonicalPath
        for (path in files) {
            try {
                val f = java.io.File(path)
                // Only the app's own files (Test Run pictures).
                if (!f.isFile || !f.canonicalPath.startsWith(base)) continue
                val png = f.name.lowercase().endsWith(".png")
                val v = android.content.ContentValues().apply {
                    put(android.provider.MediaStore.Images.Media.DISPLAY_NAME, "Calm Tasks ${System.currentTimeMillis()}-$n" + if (png) ".png" else ".jpg")
                    put(android.provider.MediaStore.Images.Media.MIME_TYPE, if (png) "image/png" else "image/jpeg")
                    put(android.provider.MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Calm Tasks")
                    put(android.provider.MediaStore.Images.Media.IS_PENDING, 1)
                }
                val r = contentResolver
                val uri = r.insert(android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v) ?: continue
                r.openOutputStream(uri)?.use { out -> f.inputStream().use { it.copyTo(out) } }
                v.clear()
                v.put(android.provider.MediaStore.Images.Media.IS_PENDING, 0)
                r.update(uri, v, null, null)
                n++
            } catch (_: Exception) {}
        }
        return n
    }

    private fun shareText(text: String?, files: List<String> = emptyList()): Boolean {
        if (text.isNullOrEmpty()) return false
        // Only Test Run attachments (screenshots, files) are ever shared.
        val root = File(filesDir, "testrun_files").canonicalPath + File.separator
        val uris = ArrayList<Uri>()
        for (p in files) {
            val f = File(p)
            val ok = try { f.canonicalPath.startsWith(root) && f.exists() } catch (_: java.io.IOException) { false }
            if (!ok) continue
            try {
                uris.add(FileProvider.getUriForFile(this, "$packageName.updates", f))
            } catch (_: IllegalArgumentException) {
            }
        }
        val send = if (uris.isEmpty()) {
            Intent(Intent.ACTION_SEND).setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, text)
        } else {
            val images = files.all { it.substringAfterLast('.').lowercase() in setOf("png", "jpg", "jpeg", "webp", "gif", "heic") }
            Intent(Intent.ACTION_SEND_MULTIPLE).setType(if (images) "image/*" else "*/*")
                .putExtra(Intent.EXTRA_TEXT, text)
                .putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                .also { i ->
                    val clip = android.content.ClipData.newRawUri(null, uris[0])
                    for (u in uris.drop(1)) clip.addItem(android.content.ClipData.Item(u))
                    i.clipData = clip
                }
        }
        return try {
            startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    /** Phone (dialer, never calls by itself), text, email, website or map. */
    private fun openLink(raw: String?): Boolean {
        val uri = raw?.let { Uri.parse(it) } ?: return false
        val action = when (uri.scheme?.lowercase()) {
            "tel" -> Intent.ACTION_DIAL
            "smsto", "sms", "mailto" -> Intent.ACTION_SENDTO
            "http", "https", "geo" -> Intent.ACTION_VIEW
            else -> return false
        }
        return try {
            startActivity(Intent(action, uri))
            true
        } catch (e: ActivityNotFoundException) {
            if (uri.scheme == "geo") {
                // No maps app: try the web.
                val q = uri.getQueryParameter("q") ?: return false
                try {
                    startActivity(
                        Intent(Intent.ACTION_VIEW, Uri.parse("https://maps.google.com/?q=" + Uri.encode(q))),
                    )
                    true
                } catch (_: ActivityNotFoundException) {
                    false
                }
            } else {
                false
            }
        }
    }

    /** Opens a stored attachment in whatever app handles its type. */
    private fun openFile(file: File): Boolean {
        // Only the app's own attachments and note PDFs are ever shared.
        val inside = try {
            val path = file.canonicalPath
            listOf("attachments", "note_pdfs", "testrun_files").any {
                path.startsWith(File(filesDir, it).canonicalPath + File.separator)
            }
        } catch (_: java.io.IOException) {
            false
        }
        if (!inside || !file.exists()) return false
        val uri = try {
            FileProvider.getUriForFile(this, "$packageName.updates", file)
        } catch (_: IllegalArgumentException) {
            return false
        }
        val ext = file.extension.lowercase()
        val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: when (ext) {
            "log", "md", "txt" -> "text/plain"
            else -> "*/*"
        }
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, type)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return try {
            startActivity(Intent.createChooser(view, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    /** Hands a downloaded APK to Android's package installer. */
    private fun installApk(apk: File) {
        val dir = File(cacheDir, "updates").canonicalPath + File.separator
        require(apk.canonicalPath.startsWith(dir) && apk.name.endsWith(".apk")) { "not an update" }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun actionOf(intent: Intent?): String? = try {
        if (isImageShare(intent)) sharedImages(intent!!)
        else if (isTextShare(intent)) sharedText(intent!!)
        else if (LaunchKey.trusted(this, intent)) readAction(intent) else null
    } catch (_: RuntimeException) {
        null
    }

    private fun isTextShare(intent: Intent?): Boolean =
        intent?.action == Intent.ACTION_SEND && (intent.type ?: "") == "text/plain"

    /** Build 310: text shared from a store app (a game's link) for the wishlist. */
    private fun sharedText(intent: Intent): String? {
        val text = (intent.getStringExtra(Intent.EXTRA_TEXT) ?: "").trim().take(2000)
        return if (text.isEmpty()) null else "shared_text:" + text.replace("\n", " ")
    }

    private fun isImageShare(intent: Intent?): Boolean =
        (intent?.action == Intent.ACTION_SEND || intent?.action == Intent.ACTION_SEND_MULTIPLE) &&
            (intent?.type ?: "").startsWith("image/")

    /**
     * A screenshot shared to Calm Tasks: copied into the app's own Test Run
     * files (at most 6 pictures, 15 MB each) so it can become an idea.
     */
    private fun sharedImages(intent: Intent): String? {
        val uris = mutableListOf<Uri>()
        if (intent.action == Intent.ACTION_SEND) {
            @Suppress("DEPRECATION")
            (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))?.let { uris += it }
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris += it }
        }
        val dir = File(filesDir, "testrun_files").apply { mkdirs() }
        val paths = mutableListOf<String>()
        for ((i, uri) in uris.take(6).withIndex()) {
            if (uri.scheme != "content") continue
            try {
                val out = File(dir, "${System.currentTimeMillis() * 1000 + i}_shared_${i + 1}.png")
                contentResolver.openInputStream(uri)?.use { input ->
                    out.outputStream().use { o ->
                        val buf = ByteArray(64 * 1024)
                        var total = 0L
                        while (true) {
                            val n = input.read(buf)
                            if (n < 0) break
                            total += n
                            if (total > 15L * 1024 * 1024) throw IllegalStateException("too big")
                            o.write(buf, 0, n)
                        }
                    }
                }
                if (out.length() > 0) paths += out.path else out.delete()
            } catch (_: Exception) {
            }
        }
        return if (paths.isEmpty()) null else "shared_images:" + paths.joinToString("|")
    }

    private fun readAction(intent: Intent?): String? {
        val day = intent?.getStringExtra(CalendarWidgetProvider.EXTRA_DAY)
        return when (intent?.action) {
            ACTION_QUICK_ADD -> if (day != null) "quick_add:$day" else "quick_add"
            ACTION_OPEN_TASK -> intent.getLongExtra(ReminderReceiver.EXTRA_TASK_ID, -1L)
                .takeIf { it >= 0 }?.let { "open_task:$it" }
            ACTION_OPEN_CALENDAR -> "calendar:${day ?: ""}"
            ACTION_OPEN_HABITS -> "habits"
            ACTION_OPEN_FOOD -> "food"
            ACTION_OPEN_PLANTS -> "plants"
            ACTION_OPEN_LINK -> intent.getStringExtra(EXTRA_LINK)
                ?.takeIf { it.length <= 200 && LINK_SHAPE.matches(it) }
            ACTION_OPEN_PROJECT -> intent.getLongExtra(EXTRA_PROJECT, -1L)
                .takeIf { it >= 0 }?.let { "open_project:$it" }
            ACTION_WATER_AMOUNTS -> "water_amounts"
            Focus.ACTION_OPEN_FOCUS -> "focus"
            ACTION_LOG_HABIT -> intent.getLongExtra(HabitsWidgetProvider.EXTRA_HABIT, -1L)
                .takeIf { it >= 0 }?.let { "log_habit:$it" }
            else -> null
        }
    }

    companion object {
        const val CHANNEL = "calm_tasks/widget"
        const val UPDATE_CHANNEL = "calm_tasks/update"
        const val FILES_CHANNEL = "calm_tasks/files"
        const val NOTIFY_CHANNEL = "calm_tasks/notifications"
        const val ACTION_QUICK_ADD = "com.calmtasks.calm_tasks.QUICK_ADD"
        const val ACTION_OPEN_TASK = "com.calmtasks.calm_tasks.OPEN_TASK"
        const val ACTION_OPEN_CALENDAR = "com.calmtasks.calm_tasks.OPEN_CALENDAR"
        const val ACTION_OPEN_HABITS = "com.calmtasks.calm_tasks.OPEN_HABITS"
        const val ACTION_OPEN_FOOD = "com.calmtasks.calm_tasks.OPEN_FOOD"
        const val ACTION_OPEN_PLANTS = "com.calmtasks.calm_tasks.OPEN_PLANTS"
        const val CONTACT_REQUEST = 7301
        const val PHOTO_REQUEST = 7302
        const val PHOTO_PERMISSION = 7303
        const val ACTION_OPEN_PROJECT = "com.calmtasks.calm_tasks.OPEN_PROJECT"
        const val ACTION_OPEN_LINK = "com.calmtasks.calm_tasks.OPEN_LINK"
        const val EXTRA_LINK = "notify_link"
        private val LINK_SHAPE = Regex("^vibe_(test|fail|render|question):[A-Za-z0-9][A-Za-z0-9_.-]*/[A-Za-z0-9][A-Za-z0-9_.-]*(\\|[A-Za-z0-9_.-]{0,80})?$")

        /** Opens the app at [link] (or just the app), one per notification id. */
        fun notifyOpen(ctx: Context, id: Int, link: String?): PendingIntent {
            val i = if (link.isNullOrEmpty()) {
                Intent(ctx, MainActivity::class.java)
            } else {
                LaunchKey.open(ctx).setAction(ACTION_OPEN_LINK).putExtra(EXTRA_LINK, link)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            return PendingIntent.getActivity(
                ctx, id, i,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }
        const val EXTRA_PROJECT = "project_id"
        const val ACTION_WATER_AMOUNTS = "com.calmtasks.calm_tasks.WATER_AMOUNTS"
        const val ACTION_LOG_HABIT = "com.calmtasks.calm_tasks.LOG_HABIT"
        const val LINKS_CHANNEL = "calm_tasks/links"
        private const val PERMISSION_REQUEST = 41
    }

    private fun pastedImage(): String? {
        val cm = getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager
        val clip = cm.primaryClip ?: return null
        for (i in 0 until clip.itemCount) {
            val uri = clip.getItemAt(i).uri ?: continue
            val type = contentResolver.getType(uri) ?: ""
            if (!type.startsWith("image/")) continue
            val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(type) ?: "png"
            return try {
                val out = File(cacheDir, "pasted_${System.currentTimeMillis()}.$ext")
                contentResolver.openInputStream(uri)?.use { input ->
                    out.outputStream().use { input.copyTo(it) }
                } ?: return null
                out.path
            } catch (e: Exception) {
                null
            }
        }
        return null
    }
}
