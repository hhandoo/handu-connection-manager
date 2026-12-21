package io.github.hhandoo.handu_link

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import androidx.activity.result.ActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/**
 * Hosts the Flutter UI and the few Android calls no plugin covers:
 * the background-session service, "save to phone", going to the home
 * screen without closing the app and noticing changed fingerprints or faces.
 *
 * A FlutterFragmentActivity, because the fingerprint prompt (local_auth's
 * BiometricPrompt) needs a FragmentActivity with an AppCompat theme.
 */
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var pendingSave: PendingSave? = null
    private var sessionsText = ""
    private val io = Executors.newSingleThreadExecutor()

    private class PendingSave(val source: File, val result: MethodChannel.Result)

    // Registered while the activity is created, as result contracts require.
    private val saveLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult(), ::onSaveResult)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(::onCall)
        }
        SessionService.onDisconnectAll = { runOnUiThread { channel?.invokeMethod("disconnectAll", null) } }
    }

    override fun onDestroy() {
        // The connections live in this activity's Dart isolate, so without it
        // there is nothing left for the service to keep alive.
        SessionService.onDisconnectAll = null
        SessionService.stop(this)
        channel?.setMethodCallHandler(null)
        channel = null
        pendingSave?.result?.success(false)
        pendingSave = null
        io.shutdown()
        super.onDestroy()
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startSessions" -> {
                sessionsText = call.argument<String>("text") ?: ""
                result.success(SessionService.start(this, sessionsText))
                // Not while connecting: it would cover the host key question.
                if (call.argument<Boolean>("connected") == true) askForNotifications()
            }
            "stopSessions" -> {
                sessionsText = ""
                SessionService.stop(this)
                result.success(null)
            }
            "moveToBackground" -> result.success(moveTaskToBack(true))
            "saveToPhone" -> saveToPhone(File(call.argument<String>("path")!!), result)
            "installApk" -> installApk(File(call.argument<String>("path")!!), result)
            "biometricCanary" -> {
                // Making a Keystore key can take a moment; not on the UI thread.
                val reset = call.argument<Boolean>("reset") == true
                try {
                    io.execute {
                        val state = biometricCanary(reset)
                        runOnUiThread { result.success(state) }
                    }
                } catch (e: RejectedExecutionException) {
                    // The activity is closing.
                    result.success(null)
                }
            }
            else -> result.notImplemented()
        }
    }

    /** Opens Android's installer for a downloaded update; the user confirms there. */
    private fun installApk(apk: File, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                    .setData(android.net.Uri.parse("package:$packageName"))
            )
            result.success("needsPermission")
            return
        }
        val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.updates", apk)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(intent)
            result.success("started")
        } catch (e: ActivityNotFoundException) {
            result.error("noInstaller", "No app can install packages", null)
        }
    }

    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        // Ask once only. The service works without it; just the notification is hidden.
        val prefs = getPreferences(MODE_PRIVATE)
        if (prefs.getBoolean(ASKED_NOTIFICATIONS, false)) return
        prefs.edit().putBoolean(ASKED_NOTIFICATIONS, true).apply()
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        // Android dropped the notification posted before it was allowed.
        if (requestCode == REQUEST_NOTIFICATIONS && sessionsText.isNotEmpty()) SessionService.start(this, sessionsText)
    }

    // The system file picker hands back a place to write to, so no storage
    // permission is needed.
    private fun saveToPhone(source: File, result: MethodChannel.Result) {
        if (pendingSave != null) {
            result.error("busy", "Another file is being saved.", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, source.name)
        pendingSave = PendingSave(source, result)
        try {
            saveLauncher.launch(intent)
        } catch (e: ActivityNotFoundException) {
            pendingSave = null
            result.error("no_picker", "This phone has no file picker.", null)
        }
    }

    private fun onSaveResult(activityResult: ActivityResult) {
        val resultCode = activityResult.resultCode
        val data = activityResult.data
        val save = pendingSave ?: return
        pendingSave = null
        val target = data?.data
        if (resultCode != RESULT_OK || target == null) {
            save.result.success(false)
            return
        }
        io.execute {
            val error = runCatching {
                val out = contentResolver.openOutputStream(target, "wt") ?: error("No output stream")
                out.use { save.source.inputStream().use { input -> input.copyTo(it) } }
            }.exceptionOrNull()
            runOnUiThread {
                if (error == null) {
                    save.result.success(true)
                } else {
                    save.result.error("write_failed", error.message, null)
                }
            }
        }
    }

    /**
     * Tells whether the fingerprints or faces enrolled on the phone changed.
     * A Keystore key that Android deletes when one is added (or the screen
     * lock is removed) is the canary: "valid" while it is intact,
     * "invalidated" once it is not, "missing" when there is none, and null
     * when it cannot be made (no fingerprint or face enrolled). [reset]
     * makes a new one, when biometric unlock is turned on. The key encrypts
     * nothing and never leaves the Keystore.
     */
    private fun biometricCanary(reset: Boolean): String? {
        return try {
            val store = KeyStore.getInstance(KEYSTORE).apply { load(null) }
            if (reset) {
                if (store.containsAlias(CANARY)) store.deleteEntry(CANARY)
                val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
                generator.init(
                    KeyGenParameterSpec.Builder(CANARY, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setUserAuthenticationRequired(true)
                        .setInvalidatedByBiometricEnrollment(true)
                        .build()
                )
                generator.generateKey()
            }
            val key = store.getKey(CANARY, null) as? SecretKey ?: return "missing"
            // Needs no fingerprint: a key that needs one for every use only
            // asks at doFinal. Throws once Android has invalidated the key.
            Cipher.getInstance("AES/GCM/NoPadding").init(Cipher.ENCRYPT_MODE, key)
            "valid"
        } catch (e: KeyPermanentlyInvalidatedException) {
            "invalidated"
        } catch (e: Exception) {
            null
        }
    }

    private companion object {
        const val KEYSTORE = "AndroidKeyStore"
        const val CANARY = "handu_link.biometric_canary"
        const val CHANNEL = "handu_link/android"
        const val ASKED_NOTIFICATIONS = "asked_notifications"
        const val REQUEST_NOTIFICATIONS = 4101
    }
}
