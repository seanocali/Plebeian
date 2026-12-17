package io.github.seanocali.plebeian

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.content.UriPermission
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

internal class SafDownloadFolderChannel(private val activity: Activity) {
  companion object {
    private const val CHANNEL = "com.plebeian/saf_download_folder"
    internal const val REQUEST_CODE = 7462
    private const val ACCESS_FLAGS =
      Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
  }

  private var channel: MethodChannel? = null
  private var pendingPicker: MethodChannel.Result? = null

  fun attach(messenger: BinaryMessenger) {
    channel = MethodChannel(messenger, CHANNEL, StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue())
      .also { it.setMethodCallHandler(::onMethodCall) }
  }

  private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    if (call.method == "pickDirectory") {
      activity.runOnUiThread { pickDirectory(result) }
      return
    }

    val resolver = activity.contentResolver
    val value = try {
      when (call.method) {
        "getPersistedPermissionUris" -> resolver.persistedUriPermissions.map { it.uri.toString() }
        "resolvePersistedPermissionUri" -> DownloadFolderPermissions.resolve(resolver, call.requireUri())?.uri?.toString()
        "releasePersistedPermission" -> {
          DownloadFolderPermissions.release(resolver, call.requireUri())
          null
        }
        else -> {
          result.notImplemented()
          return
        }
      }
    } catch (error: Exception) {
      result.error("FOLDER_PERMISSION_FAILED", error.message, null)
      return
    }
    result.success(value)
  }

  private fun MethodCall.requireUri(): Uri = Uri.parse(requireNotNull(argument<String>("uri")))

  @Suppress("DEPRECATION")
  internal fun pickDirectory(result: MethodChannel.Result) {
    if (activity.isFinishing || activity.isDestroyed) {
      result.error("NO_ACTIVITY", "The download folder picker requires an active screen", null)
      return
    }
    if (pendingPicker != null) {
      result.error("ALREADY_PICKING", "A download folder picker is already open", null)
      return
    }

    pendingPicker = result
    try {
      val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        .addFlags(ACCESS_FLAGS or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
      activity.startActivityForResult(intent, REQUEST_CODE)
    } catch (error: Exception) {
      pendingPicker = null
      result.error("FOLDER_PICKER_FAILED", error.message, null)
    }
  }

  fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
    if (requestCode != REQUEST_CODE) return false
    val result = pendingPicker ?: return true
    pendingPicker = null
    if (resultCode != Activity.RESULT_OK) {
      result.success(null)
      return true
    }

    val folder = try {
      val tree = requireNotNull(data?.data) { "The picker returned no download folder" }
      val documentUri = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
      activity.contentResolver.takePersistableUriPermission(tree, ACCESS_FLAGS)
      documentUri.toString()
    } catch (error: Exception) {
      result.error("FOLDER_PERMISSION_FAILED", error.message, null)
      return true
    }
    result.success(folder)
    return true
  }

  fun dispose() {
    channel?.setMethodCallHandler(null)
    channel = null
    val result = pendingPicker
    pendingPicker = null
    result?.error("ACTIVITY_DESTROYED", "The download folder picker was closed", null)
  }
}

/** Maps a file or folder URI back to the exact grant saved by Android. */
internal object DownloadFolderPermissions {
  fun resolve(resolver: ContentResolver, uri: Uri): UriPermission? {
    val permissions = resolver.persistedUriPermissions
    permissions.firstOrNull { it.uri == uri }?.let { return it }
    val tree = treeIdentity(uri) ?: return null
    return permissions.firstOrNull { treeIdentity(it.uri) == tree }
  }

  fun release(resolver: ContentResolver, uri: Uri) {
    val permission = resolve(resolver, uri) ?: return
    val flags = permission.accessFlags()
    if (flags == 0) return

    try {
      resolver.releasePersistableUriPermission(permission.uri, flags)
    } catch (error: SecurityException) {
      // The provider may have revoked the grant between lookup and release.
      val remaining = resolve(resolver, uri)
      if (remaining != null && remaining.accessFlags() != 0) throw error
    }
  }

  private fun UriPermission.accessFlags(): Int =
    (if (isReadPermission) Intent.FLAG_GRANT_READ_URI_PERMISSION else 0) or
      (if (isWritePermission) Intent.FLAG_GRANT_WRITE_URI_PERMISSION else 0)

  private fun treeIdentity(uri: Uri): TreeIdentity? {
    if (!DocumentsContract.isTreeUri(uri)) return null
    val scheme = uri.scheme ?: return null
    val authority = uri.authority ?: return null
    return try {
      TreeIdentity(scheme, authority, DocumentsContract.getTreeDocumentId(uri))
    } catch (_: IllegalArgumentException) {
      null
    }
  }

  private data class TreeIdentity(val scheme: String, val authority: String, val rootId: String)
}
