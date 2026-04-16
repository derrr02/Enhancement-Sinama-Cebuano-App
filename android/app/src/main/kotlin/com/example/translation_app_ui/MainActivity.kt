package com.example.translation_app_ui

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val VOSK_CHANNEL = "com.example.translation_app/vosk"
    private var voskPlugin: VoskPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VOSK_CHANNEL)
        voskPlugin = VoskPlugin(applicationContext, channel)
        channel.setMethodCallHandler(voskPlugin)
    }

    override fun onDestroy() {
        super.onDestroy()
        voskPlugin = null
    }
}
