package io.github.seanocali.plebeian

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.DocumentsContract
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(manifest = Config.NONE, sdk = [34])
class SafDownloadFolderChannelTest {
  @Test
  fun selectedFolderKeepsReadAndWriteAccessAndReleasesTheMatchingTree() {
    val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
    val channel = SafDownloadFolderChannel(activity)
    val callback = RecordingResult()
    channel.pickDirectory(callback)
    val launched = shadowOf(activity).nextStartedActivityForResult
    assertEquals(Intent.ACTION_OPEN_DOCUMENT_TREE, launched.intent.action)
    assertEquals(SafDownloadFolderChannel.REQUEST_CODE, launched.requestCode)

    val rootId = "primary:Download/Plebeian"
    val tree = DocumentsContract.buildTreeDocumentUri("example.provider", rootId)
    val otherTree = DocumentsContract.buildTreeDocumentUri("other.provider", rootId)
    val resolver = activity.contentResolver
    resolver.takePersistableUriPermission(otherTree, Intent.FLAG_GRANT_READ_URI_PERMISSION)
    channel.onActivityResult(launched.requestCode, Activity.RESULT_OK, Intent().setData(tree))
    channel.onActivityResult(launched.requestCode, Activity.RESULT_OK, Intent().setData(tree))

    val document = DocumentsContract.buildDocumentUriUsingTree(tree, rootId)
    assertEquals(listOf(document.toString()), callback.values)
    val child = DocumentsContract.buildDocumentUriUsingTree(tree, "$rootId/video.mkv")
    val permission = DownloadFolderPermissions.resolve(resolver, child)!!
    assertEquals(tree, permission.uri)
    assertTrue(permission.isReadPermission)
    assertTrue(permission.isWritePermission)

    DownloadFolderPermissions.release(resolver, child)
    DownloadFolderPermissions.release(resolver, child)
    assertNull(DownloadFolderPermissions.resolve(resolver, document))
    assertEquals(listOf(otherTree), resolver.persistedUriPermissions.map { it.uri })
  }

  @Test
  fun failedLaunchAllowsRetryAndCancellationCompletesOnce() {
    val activity = Robolectric.buildActivity(RetryActivity::class.java).setup().get()
    val channel = SafDownloadFolderChannel(activity)
    val failed = RecordingResult()
    channel.pickDirectory(failed)
    assertEquals(listOf("FOLDER_PICKER_FAILED"), failed.errors)

    val retried = RecordingResult()
    channel.pickDirectory(retried)
    channel.onActivityResult(SafDownloadFolderChannel.REQUEST_CODE, Activity.RESULT_CANCELED, null)
    channel.onActivityResult(SafDownloadFolderChannel.REQUEST_CODE, Activity.RESULT_CANCELED, null)
    assertEquals(listOf(null), retried.values)
    assertTrue(retried.errors.isEmpty())
  }

  class RetryActivity : Activity() {
    private var failed = false

    @Suppress("DEPRECATION")
    override fun startActivityForResult(intent: Intent, requestCode: Int) {
      if (!failed) {
        failed = true
        throw ActivityNotFoundException("Test picker failure")
      }
      super.startActivityForResult(intent, requestCode)
    }
  }

  private class RecordingResult : MethodChannel.Result {
    val values = mutableListOf<Any?>()
    val errors = mutableListOf<String>()

    override fun success(result: Any?) { values.add(result) }
    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) { errors.add(errorCode) }
    override fun notImplemented() { throw AssertionError("Unexpected unimplemented call") }
  }
}
