package com.gokadzev.musify

import android.os.Build
import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    // Aligns the Flutter view vertically with the window.
    WindowCompat.setDecorFitsSystemWindows(getWindow(), false)

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      // Disable the Android splash screen fade out animation to avoid
      // a flicker before the similar frame is drawn in Flutter.
      splashScreen.setOnExitAnimationListener { splashScreenView -> splashScreenView.remove() }
    }

    super.onCreate(savedInstanceState)
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    // Home screen widget: Flutter writes what is playing, the widget shows it.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "skyfy/widget")
      .setMethodCallHandler { call, result ->
        if (call.method == "update") {
          val prefs = getSharedPreferences(SkyfyWidgetProvider.PREFS, MODE_PRIVATE).edit()
          prefs.putString("title", call.argument<String>("title") ?: "Skyfy")
          prefs.putString("artist", call.argument<String>("artist") ?: "")
          prefs.putBoolean("playing", call.argument<Boolean>("playing") ?: false)
          prefs.apply()
          SkyfyWidgetProvider.updateAll(this)
          result.success(null)
        } else {
          result.notImplemented()
        }
      }
  }
}
