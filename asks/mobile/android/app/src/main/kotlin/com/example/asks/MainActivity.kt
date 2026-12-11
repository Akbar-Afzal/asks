package com.example.asks

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// SMS sending lives in the local plugin packages/asks_sms, so it also works
// in the background (auto reminders while the app is closed).
//
// Channel "asks/tts" (Step 7, voice): Android does not let an app install
// voice data by itself, so this opens the closest screen where the
// shopkeeper only taps "Urdu > Download".
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "asks/tts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installVoiceData" -> result.success(openVoiceInstall())
                    else -> result.notImplemented()
                }
            }
    }

    /// Returns what was opened: "installer" (Google's voice data screen),
    /// "settings" (phone's Text-to-speech settings), "store" (Play Store page
    /// of Speech Services by Google) or "none".
    private fun openVoiceInstall(): String {
        val google = "com.google.android.tts"
        if (!isInstalled(google)) {
            return if (open(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$google"))) ||
                open(Intent(Intent.ACTION_VIEW,
                    Uri.parse("https://play.google.com/store/apps/details?id=$google")))
            ) "store" else "none"
        }
        if (open(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).setPackage(google))) {
            return "installer"
        }
        if (open(Intent("com.android.settings.TTS_SETTINGS"))) return "settings"
        if (open(Intent(Settings.ACTION_SETTINGS))) return "settings"
        return "none"
    }

    private fun isInstalled(pkg: String): Boolean = try {
        packageManager.getPackageInfo(pkg, 0)
        true
    } catch (_: Exception) {
        false
    }

    private fun open(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}
