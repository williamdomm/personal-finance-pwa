package io.github.williamdomm.personalfinance

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Back on the Home tab moves the app to the background instead of closing it (FR-093).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "io.github.williamdomm.personalfinance/app")
            .setMethodCallHandler { call, result ->
                if (call.method == "minimize") {
                    moveTaskToBack(true)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
