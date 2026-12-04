package com.express.biala

import android.content.ClipData
import android.content.Intent
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEVICE_ID_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "getPersistentDeviceId") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val androidId = Settings.Secure.getString(
                        contentResolver,
                        Settings.Secure.ANDROID_ID,
                    )?.trim()
                    if (androidId.isNullOrEmpty() || androidId.equals(BROKEN_EMULATOR_ANDROID_ID, ignoreCase = true)) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val digest = MessageDigest.getInstance("SHA-256")
                        .digest("$DEVICE_ID_SALT:$androidId".toByteArray(Charsets.UTF_8))
                    val hex40 = digest.joinToString("") { "%02x".format(it) }.take(40)
                    result.success("hw-$hex40")
                } catch (_: Exception) {
                    result.success(null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WHATSAPP_SHARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "sharePrescription") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val phoneNumber = call.argument<String>("phoneNumber")
                    ?.filter(Char::isDigit)
                    ?.takeIf(String::isNotEmpty)
                val imagePath = call.argument<String>("imagePath")
                val text = call.argument<String>("text")
                if (phoneNumber == null || imagePath.isNullOrBlank() || text.isNullOrBlank()) {
                    result.error("INVALID_SHARE_DATA", "Phone, image and order text are required", null)
                    return@setMethodCallHandler
                }

                try {
                    val imageFile = File(imagePath)
                    if (!imageFile.isFile) {
                        result.error("IMAGE_NOT_FOUND", "Prescription image is unavailable", null)
                        return@setMethodCallHandler
                    }

                    val imageUri = FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        imageFile,
                    )
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/webp"
                        setPackage(WHATSAPP_PACKAGE)
                        putExtra(Intent.EXTRA_STREAM, imageUri)
                        putExtra(Intent.EXTRA_TEXT, text)
                        // WhatsApp's Android share activity uses this JID to
                        // open the target chat instead of its contact picker.
                        putExtra("jid", "${phoneNumber}@s.whatsapp.net")
                        clipData = ClipData.newUri(contentResolver, "Prescription", imageUri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(intent)
                    result.success(null)
                } catch (error: Exception) {
                    result.error("WHATSAPP_SHARE_FAILED", error.message, null)
                }
            }
    }

    private companion object {
        const val DEVICE_ID_CHANNEL = "com.express.biala/device_id"
        const val DEVICE_ID_SALT = "tawseel-android-v1"
        const val BROKEN_EMULATOR_ANDROID_ID = "9774d56d682e549c"
        const val WHATSAPP_SHARE_CHANNEL = "com.express.biala/whatsapp_share"
        const val WHATSAPP_PACKAGE = "com.whatsapp"
    }
}
