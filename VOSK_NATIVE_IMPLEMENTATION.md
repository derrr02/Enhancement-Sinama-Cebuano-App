# VOSK OFFLINE SPEECH RECOGNITION SETUP GUIDE
# For Tagalog and English

## 📥 STEP 1: Download Vosk Models

### Tagalog Model (~40MB)
Download from: https://alphacephei.com/vosk/models/vosk-model-tl-ph-generic-0.6.zip

### English Model (~40MB)
Download from: https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip

Extract both ZIP files.

---

## 📂 STEP 2: Copy Models to Android Assets

1. Create the assets folder structure:
```
android/app/src/main/assets/models/
```

2. Copy the extracted model folders:
```
android/app/src/main/assets/models/vosk-model-tl-ph-generic-0.6/
android/app/src/main/assets/models/vosk-model-small-en-us-0.15/
```

Each model folder should contain:
- am/
- conf/
- graph/
- ivector/
- README

---

## 🔧 STEP 3: Download Vosk AAR Library

Download: https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-android-0.3.45.aar

Save to: `android/app/libs/vosk-android-0.3.45.aar`

Create the libs folder if it doesn't exist.

---

## ⚙️ STEP 4: Update Android Build Configuration

### File: android/app/build.gradle.kts

Add after the `android {` block:

```kotlin
android {
    // ... existing config ...

    sourceSets {
        getByName("main") {
            assets.srcDirs("src/main/assets")
        }
    }
}

dependencies {
    implementation(files("libs/vosk-android-0.3.45.aar"))
    implementation("com.squareup.okhttp3:okhttp:4.9.0")
    implementation("net.java.dev.jna:jna:5.8.0@aar")
}
```

---

## 💻 STEP 5: Create Native Android Code

### File: android/app/src/main/kotlin/com/example/translation_app_ui/VoskPlugin.kt

```kotlin
package com.example.translation_app_ui

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import org.vosk.Model
import org.vosk.Recognizer
import org.vosk.android.RecognitionListener
import org.vosk.android.SpeechService
import org.vosk.android.StorageService
import java.io.File
import java.io.IOException

class VoskPlugin(private val context: Context, private val channel: MethodChannel) : MethodCallHandler, RecognitionListener {
    
    companion object {
        private const val TAG = "VoskPlugin"
        private const val CHANNEL_NAME = "com.example.translation_app/vosk"
    }

    private var model: Model? = null
    private var speechService: SpeechService? = null
    private var currentLanguage: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "initialize" -> {
                val language = call.argument<String>("language") ?: "english"
                val modelName = call.argument<String>("modelName") ?: ""
                initialize(language, modelName, result)
            }
            "startListening" -> {
                val language = call.argument<String>("language") ?: "english"
                startListening(language, result)
            }
            "stopListening" -> {
                stopListening(result)
            }
            "isModelAvailable" -> {
                val modelName = call.argument<String>("modelName") ?: ""
                result.success(isModelAvailable(modelName))
            }
            "dispose" -> {
                dispose()
                result.success(true)
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    private fun initialize(language: String, modelName: String, result: Result) {
        try {
            Log.d(TAG, "Initializing Vosk for $language with model: $modelName")

            // Unpack model from assets if needed
            StorageService.unpack(
                context,
                "models/$modelName",
                "models/$modelName",
                { model ->
                    this.model = Model(model.absolutePath)
                    this.currentLanguage = language
                    Log.d(TAG, "Vosk model initialized successfully")
                    result.success(true)
                },
                { exception ->
                    Log.e(TAG, "Failed to unpack Vosk model", exception)
                    result.success(false)
                }
            )
        } catch (e: Exception) {
            Log.e(TAG, "Error initializing Vosk", e)
            result.success(false)
        }
    }

    private fun startListening(language: String, result: Result) {
        try {
            if (model == null) {
                Log.e(TAG, "Model not initialized")
                result.error("NOT_INITIALIZED", "Vosk model not initialized", null)
                return
            }

            if (speechService != null) {
                speechService?.stop()
                speechService = null
            }

            val recognizer = Recognizer(model, 16000.0f)
            speechService = SpeechService(recognizer, 16000.0f)
            speechService?.startListening(this)

            Log.d(TAG, "Started listening for $language")
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "Error starting listening", e)
            result.error("START_ERROR", "Failed to start listening", e.message)
        }
    }

    private fun stopListening(result: Result) {
        try {
            speechService?.stop()
            Log.d(TAG, "Stopped listening")
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "Error stopping listening", e)
            result.error("STOP_ERROR", "Failed to stop listening", e.message)
        }
    }

    private fun isModelAvailable(modelName: String): Boolean {
        val modelDir = File(context.filesDir, "models/$modelName")
        return modelDir.exists() && modelDir.isDirectory
    }

    private fun dispose() {
        try {
            speechService?.stop()
            speechService = null
            model = null
            currentLanguage = null
            Log.d(TAG, "Vosk disposed")
        } catch (e: Exception) {
            Log.e(TAG, "Error disposing Vosk", e)
        }
    }

    // RecognitionListener callbacks
    override fun onPartialResult(hypothesis: String?) {
        hypothesis?.let {
            Log.d(TAG, "Partial: $it")
            mainHandler.post {
                try {
                    // Parse JSON and extract text
                    val text = parseVoskResult(it)
                    if (text.isNotEmpty()) {
                        channel.invokeMethod("onPartialResult", text)
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error in onPartialResult", e)
                }
            }
        }
    }

    override fun onResult(hypothesis: String?) {
        hypothesis?.let {
            Log.d(TAG, "Result: $it")
            mainHandler.post {
                try {
                    speechService?.stop()
                    val text = parseVoskResult(it)
                    if (text.isNotEmpty()) {
                        channel.invokeMethod("onResult", text)
                    } else {
                        channel.invokeMethod("onError", "No text recognized")
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error in onResult", e)
                    channel.invokeMethod("onError", e.message ?: "Unknown error")
                }
            }
        }
    }

    override fun onFinalResult(hypothesis: String?) {
        onResult(hypothesis)
    }

    override fun onError(exception: Exception?) {
        Log.e(TAG, "Recognition error", exception)
        mainHandler.post {
            channel.invokeMethod("onError", exception?.message ?: "Unknown error")
        }
    }

    override fun onTimeout() {
        Log.d(TAG, "Recognition timeout")
        mainHandler.post {
            speechService?.stop()
            channel.invokeMethod("onError", "Timeout")
        }
    }

    private fun parseVoskResult(json: String): String {
        return try {
            // Simple JSON parsing to extract "text" field
            val textPattern = """"text"\s*:\s*"([^"]*)"""".toRegex()
            val matchResult = textPattern.find(json)
            matchResult?.groupValues?.get(1) ?: ""
        } catch (e: Exception) {
            Log.e(TAG, "Error parsing Vosk result", e)
            ""
        }
    }
}
```

---

## 🔗 STEP 6: Register Plugin in MainActivity

### File: android/app/src/main/kotlin/com/example/translation_app_ui/MainActivity.kt

```kotlin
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
```

---

## 📋 STEP 7: Add Permissions

### File: android/app/src/main/AndroidManifest.xml

Ensure these permissions exist:

```xml
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.INTERNET" />
```

---

## ✅ STEP 8: Test Installation

Run:
```bash
flutter pub get
flutter clean
flutter build apk --debug
```

Check logcat for initialization messages:
```bash
adb logcat | grep "VoskPlugin"
```

---

## 🎯 Usage in App

The Vosk service is now integrated. When you select Tagalog or English and tap the microphone:

1. **Cebuano:** Uses offline CNN model (existing)
2. **Tagalog:** Uses offline Vosk model
3. **English:** Uses offline Vosk model

All speech recognition works OFFLINE!

---

## 📊 Model Sizes

- Cebuano CNN: ~3.4 MB (already in app)
- Tagalog Vosk: ~40 MB
- English Vosk: ~40 MB

**Total APK size will increase by ~80-90 MB**

---

## 🐛 Troubleshooting

### Models not found
- Check `android/app/src/main/assets/models/` folder exists
- Verify model folder names match exactly
- Run `flutter clean` and rebuild

### AAR not found
- Check `android/app/libs/vosk-android-0.3.45.aar` exists
- Verify gradle dependency in build.gradle.kts

### Recognition not working
- Check microphone permissions
- Check logcat for errors: `adb logcat | grep Vosk`
- Verify models unpacked to `context.filesDir/models/`

---

## 🎓 Summary

**What you need to do:**
1. Download 2 Vosk models (~80MB total)
2. Download Vosk AAR library (~15MB)
3. Copy files to correct folders
4. Update build.gradle.kts
5. Create VoskPlugin.kt
6. Update MainActivity.kt
7. Build and test

**Flutter side is DONE** - just needs native implementation!

