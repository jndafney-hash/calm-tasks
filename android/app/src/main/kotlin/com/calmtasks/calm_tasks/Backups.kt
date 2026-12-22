package com.calmtasks.calm_tasks

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.system.exitProcess

/**
 * Backups (channel `calm_tasks/backup`). The Dart side writes the backup
 * file into the cache; this only moves bytes where the user chose:
 *
 * - saveAs(path, name): Android's "Save to…" screen, then copies the file.
 * - pickFolder(): choose a folder for automatic backups (kept permission).
 * - writeToFolder(tree, path, name, prefix, keep): copies the file into
 *   that folder and deletes older ones starting with [prefix] beyond [keep].
 * - restart(): starts the app afresh (after a restore).
 */
class Backups(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null
    private var pendingFile: File? = null

    fun handle(method: String, args: Map<String, Any?>, result: MethodChannel.Result) {
        when (method) {
            "saveAs" -> {
                val path = args["path"] as? String
                val name = args["name"] as? String ?: "CalmTasks.calmtasks"
                if (path == null) return result.error("bad_args", "no path", null)
                pending?.success(false)
                pending = result
                pendingFile = File(path)
                val i = Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("application/octet-stream")
                    .putExtra(Intent.EXTRA_TITLE, name)
                start(i, SAVE_REQUEST)
            }
            "pickFolder" -> {
                pending?.success(null)
                pending = result
                val i = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                    .addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                    )
                start(i, FOLDER_REQUEST)
            }
            "writeToFolder" -> {
                val tree = (args["tree"] as? String)?.let { Uri.parse(it) }
                val path = args["path"] as? String
                val name = args["name"] as? String
                val prefix = args["prefix"] as? String ?: ""
                val keep = (args["keep"] as? Number)?.toInt() ?: 4
                if (tree == null || path == null || name == null) {
                    return result.error("bad_args", "missing", null)
                }
                Thread {
                    val ok = try {
                        writeToFolder(tree, File(path), name, prefix, keep)
                        null
                    } catch (e: Exception) {
                        e.message ?: e.javaClass.simpleName
                    }
                    activity.runOnUiThread {
                        if (ok == null) result.success(true) else result.error("write_failed", ok, null)
                    }
                }.start()
            }
            "restart" -> {
                val launch = activity.packageManager.getLaunchIntentForPackage(activity.packageName)
                if (launch?.component != null) {
                    activity.startActivity(Intent.makeRestartActivityTask(launch.component))
                }
                result.success(null)
                exitProcess(0)
            }
            else -> result.notImplemented()
        }
    }

    private fun start(i: Intent, code: Int) {
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(i, code)
        } catch (_: ActivityNotFoundException) {
            pending?.error("no_picker", "No file picker on this phone", null)
            pending = null
        }
    }

    /** From MainActivity.onActivityResult; true if it was ours. */
    fun onResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        val r = pending
        when (requestCode) {
            SAVE_REQUEST -> {
                pending = null
                val uri = data?.data
                val file = pendingFile
                if (resultCode != Activity.RESULT_OK || uri == null || file == null) {
                    r?.success(false)
                    return true
                }
                Thread {
                    val err = try {
                        activity.contentResolver.openOutputStream(uri, "w")!!.use { out ->
                            file.inputStream().use { it.copyTo(out) }
                        }
                        null
                    } catch (e: Exception) {
                        e.message ?: e.javaClass.simpleName
                    }
                    activity.runOnUiThread {
                        if (err == null) r?.success(true) else r?.error("write_failed", err, null)
                    }
                }.start()
                return true
            }
            FOLDER_REQUEST -> {
                pending = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    r?.success(null)
                    return true
                }
                try {
                    activity.contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                    )
                } catch (_: SecurityException) {
                }
                val name = DocumentsContract.getTreeDocumentId(uri).substringAfterLast(':').ifEmpty { "Folder" }
                r?.success(mapOf("tree" to uri.toString(), "name" to name))
                return true
            }
        }
        return false
    }

    private fun writeToFolder(tree: Uri, file: File, name: String, prefix: String, keep: Int) {
        val resolver = activity.contentResolver
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val doc = DocumentsContract.createDocument(resolver, parent, "application/octet-stream", name)
            ?: throw IllegalStateException("Couldn't create the file (is the folder still there?)")
        resolver.openOutputStream(doc, "w")!!.use { out -> file.inputStream().use { it.copyTo(out) } }

        // Keep the newest [keep] automatic backups.
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val ours = mutableListOf<Pair<String, String>>()
        resolver.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                val n = c.getString(1) ?: continue
                if (prefix.isNotEmpty() && n.startsWith(prefix)) ours.add(c.getString(0) to n)
            }
        }
        // Names carry the date (yyyy-MM-dd-HHmm), so name order = age.
        ours.sortByDescending { it.second }
        for ((id, _) in ours.drop(keep)) {
            try {
                DocumentsContract.deleteDocument(resolver, DocumentsContract.buildDocumentUriUsingTree(tree, id))
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        const val CHANNEL = "calm_tasks/backup"
        private const val SAVE_REQUEST = 51
        private const val FOLDER_REQUEST = 52
    }
}
