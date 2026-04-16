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
    private var recognizer: Recognizer? = null
    private var currentLanguage: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var lastPartialResult: String = ""
    private var resultSent: Boolean = false
    private var silenceTimer: Runnable? = null
    private val SILENCE_TIMEOUT_MS = 2000L // 2 seconds of silence before auto-stop
    
    @Volatile
    private var isInitializing = false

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
        // Prevent multiple simultaneous initializations
        if (isInitializing) {
            Log.w(TAG, "Initialization already in progress, please wait")
            result.error("INIT_IN_PROGRESS", "Model initialization already in progress", null)
            return
        }
        
        isInitializing = true
        
        // Run initialization on background thread to avoid blocking UI
        Thread {
            try {
                Log.d(TAG, "Initializing Vosk for $language with model: $modelName")
            
            // Vosk expects models in assets root, but ours are in assets/models/
            // So we need to use the full path including "models/"
            val assetPath = "models/$modelName"
            Log.d(TAG, "Asset path: $assetPath")

            // Check if model exists in assets first
            try {
                val modelFiles = context.assets.list(assetPath)
                if (modelFiles.isNullOrEmpty()) {
                    Log.e(TAG, "Model directory is empty or doesn't exist: $assetPath")
                    isInitializing = false
                    mainHandler.post { result.success(false) }
                    return@Thread
                } else {
                    Log.d(TAG, "Found ${modelFiles.size} files/folders in model directory")
                    modelFiles.forEach { Log.d(TAG, "  - $it") }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to check model directory", e)
                isInitializing = false
                mainHandler.post { result.success(false) }
                return@Thread
            }

            // Load model from assets
            try {
                Log.d(TAG, "Loading model from assets: $assetPath")
                
                // Copy assets to files directory (persistent storage)
                val modelsDir = File(context.filesDir, "models")
                modelsDir.mkdirs()
                
                val modelDir = File(modelsDir, modelName.replace("/", "-"))
                if (!modelDir.exists() || !File(modelDir, "am/final.mdl").exists()) {
                    Log.d(TAG, "Extracting model to: ${modelDir.absolutePath}")
                    extractAssets(assetPath, modelDir)
                    
                    // Verify extraction was successful
                    if (!File(modelDir, "am/final.mdl").exists()) {
                        Log.e(TAG, "Model extraction failed - am/final.mdl not found")
                        isInitializing = false
                        mainHandler.post { result.success(false) }
                        return@Thread
                    }
                    Log.d(TAG, "Model extraction completed successfully")
                } else {
                    Log.d(TAG, "Model already extracted at: ${modelDir.absolutePath}")
                }
                
                // Create Model from extracted directory
                Log.d(TAG, "Creating Model from: ${modelDir.absolutePath}")
                
                // List all files in model directory for debugging
                try {
                    Log.d(TAG, "Model directory contents:")
                    modelDir.walk().forEach { file ->
                        if (file.isFile) {
                            Log.d(TAG, "  ${file.relativeTo(modelDir).path} (${file.length()} bytes)")
                        }
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "Could not list model files", e)
                }
                
                // Check if required files exist (basic check - different model types have different graph formats)
                val amFile = File(modelDir, "am/final.mdl")
                val confFile = File(modelDir, "conf/mfcc.conf")
                val graphDir = File(modelDir, "graph")
                
                Log.d(TAG, "Validating model structure:")
                Log.d(TAG, "  AM file: ${amFile.exists()}, size: ${if (amFile.exists()) amFile.length() else 0}")
                Log.d(TAG, "  Config file: ${confFile.exists()}, size: ${if (confFile.exists()) confFile.length() else 0}")
                Log.d(TAG, "  Graph dir: ${graphDir.exists()}")
                
                if (!amFile.exists() || amFile.length() == 0L) {
                    Log.e(TAG, "Missing or empty acoustic model: am/final.mdl")
                    isInitializing = false
                    mainHandler.post { result.success(false) }
                    return@Thread
                }
                if (!confFile.exists() || confFile.length() == 0L) {
                    Log.e(TAG, "Missing or empty config: conf/mfcc.conf")
                    isInitializing = false
                    mainHandler.post { result.success(false) }
                    return@Thread
                }
                if (!graphDir.exists() || !graphDir.isDirectory) {
                    Log.e(TAG, "Missing graph directory")
                    isInitializing = false
                    mainHandler.post { result.success(false) }
                    return@Thread
                }
                
                // Check graph directory has files
                val graphFiles = graphDir.listFiles()
                if (graphFiles == null || graphFiles.isEmpty()) {
                    Log.e(TAG, "Graph directory is empty")
                    isInitializing = false
                    mainHandler.post { result.success(false) }
                    return@Thread
                }
                Log.d(TAG, "Graph directory contains ${graphFiles.size} files")
                
                Log.d(TAG, "Core model files verified and non-empty")
                
                try {
                    val model = Model(modelDir.absolutePath)
                    
                    this.model = model
                    this.currentLanguage = language
                    Log.d(TAG, "✅ Vosk model initialized successfully for $language")
                    isInitializing = false
                    mainHandler.post { result.success(true) }
                } catch (oom: OutOfMemoryError) {
                    Log.e(TAG, "❌ Out of memory loading model", oom)
                    System.gc() // Suggest garbage collection
                    isInitializing = false
                    mainHandler.post { 
                        result.error("OUT_OF_MEMORY", "Not enough memory to load model. Try closing other apps.", null)
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "❌ Failed to load Vosk model for $language", e)
                e.printStackTrace()
                
                // Clear cached model on failure so next attempt will re-extract
                try {
                    val modelsDir = File(context.filesDir, "models")
                    val modelDir = File(modelsDir, modelName.replace("/", "-"))
                    if (modelDir.exists()) {
                        Log.d(TAG, "Clearing failed model cache: ${modelDir.absolutePath}")
                        modelDir.deleteRecursively()
                    }
                } catch (cleanupError: Exception) {
                    Log.e(TAG, "Failed to clean up model cache", cleanupError)
                }
                
                isInitializing = false
                mainHandler.post { result.success(false) }
            }
            } catch (e: Exception) {
                Log.e(TAG, "❌ Error initializing Vosk for $language", e)
                e.printStackTrace()
                isInitializing = false
                mainHandler.post { result.success(false) }
            }
        }.start()
    }
    
    private fun extractAssets(assetPath: String, destDir: File) {
        try {
            val assetManager = context.assets
            val files = assetManager.list(assetPath)
            
            if (files == null || files.isEmpty()) {
                // It's a file, copy it
                Log.d(TAG, "Copying file: $assetPath -> ${destDir.absolutePath}")
                destDir.parentFile?.mkdirs()
                assetManager.open(assetPath).use { input ->
                    destDir.outputStream().use { output ->
                        input.copyTo(output)
                    }
                }
            } else {
                // It's a directory, recurse
                Log.d(TAG, "Creating directory: ${destDir.absolutePath}")
                destDir.mkdirs()
                for (file in files) {
                    extractAssets("$assetPath/$file", File(destDir, file))
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error extracting asset: $assetPath", e)
            throw e
        }
    }

    private fun startListening(language: String, result: Result) {
        try {
            if (model == null) {
                Log.e(TAG, "❌ Model not initialized - cannot start listening")
                result.error("NOT_INITIALIZED", "Vosk model not initialized. Call initialize first.", null)
                return
            }

            // Stop existing service if any
            if (speechService != null) {
                Log.d(TAG, "Stopping existing speech service")
                speechService?.stop()
                speechService?.shutdown()
                speechService = null
            }

            // Cancel any existing silence timer
            silenceTimer?.let { timer ->
                mainHandler.removeCallbacks(timer)
            }
            silenceTimer = null

            // Reset state
            lastPartialResult = ""
            resultSent = false

            // Create new recognizer and speech service
            Log.d(TAG, "Creating recognizer with sample rate 16000Hz")
            recognizer = Recognizer(model, 16000.0f)
            
            // Configure recognizer for better speech recognition
            // NOTE: setMaxAlternatives(0) = single best result, >0 = N alternatives
            // setWords(true) = word-level timing info, setWords(false) = text only
            try {
                // Use simple configuration for better compatibility
                recognizer?.setMaxAlternatives(0)
                recognizer?.setWords(false)
                Log.d(TAG, "Recognizer configured: words=false, maxAlt=0")
            } catch (e: Exception) {
                Log.w(TAG, "Could not configure recognizer options", e)
            }
            
            // Verify recognizer is ready
            try {
                val testResult = recognizer?.result
                Log.d(TAG, "Recognizer test result: $testResult")
            } catch (e: Exception) {
                Log.e(TAG, "Recognizer not ready", e)
                result.error("RECOGNIZER_ERROR", "Recognizer initialization failed", e.message)
                return
            }
            
            Log.d(TAG, "Creating speech service (includes VAD - Voice Activity Detection)")
            speechService = SpeechService(recognizer, 16000.0f)
            
            // Check if speech service was created successfully
            if (speechService == null) {
                Log.e(TAG, "Failed to create SpeechService")
                result.error("CREATE_ERROR", "Failed to create speech service", null)
                return
            }
            
            Log.d(TAG, "Starting speech listener...")
            val started = speechService?.startListening(this)
            Log.d(TAG, "Speech service startListening returned: $started")

            Log.d(TAG, "✅ Started listening for $language")
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error starting listening for $language", e)
            result.error("START_ERROR", "Failed to start listening: ${e.message}", e.toString())
        }
    }

    private fun stopListening(result: Result) {
        try {
            // Cancel silence timer
            silenceTimer?.let { timer ->
                mainHandler.removeCallbacks(timer)
            }
            
            // Stop the speech service and get final result
            speechService?.stop()
            
            // Give a moment for final result to be processed
            mainHandler.postDelayed({
                // Only send result if we haven't already sent one
                if (!resultSent) {
                    if (lastPartialResult.isNotEmpty()) {
                        Log.d(TAG, "Sending last partial result as final: $lastPartialResult")
                        channel.invokeMethod("onResult", lastPartialResult)
                        resultSent = true
                    } else {
                        Log.d(TAG, "No speech detected")
                        channel.invokeMethod("onError", "No speech detected")
                    }
                }
                
                // Shutdown the service
                speechService?.shutdown()
                lastPartialResult = ""
            }, 300) // Give 300ms for final result callback
            
            Log.d(TAG, "Stopped listening")
            result.success(true)
        } catch (e: Exception) {
            Log.e(TAG, "Error stopping listening", e)
            result.error("STOP_ERROR", "Failed to stop listening", e.message)
        }
    }

    private fun isModelAvailable(modelName: String): Boolean {
        val modelsDir = File(context.filesDir, "models")
        val modelDir = File(modelsDir, modelName.replace("/", "-"))
        val amFile = File(modelDir, "am/final.mdl")
        return modelDir.exists() && modelDir.isDirectory && amFile.exists()
    }

    private fun dispose() {
        try {
            // Cancel silence timer
            silenceTimer?.let { timer ->
                mainHandler.removeCallbacks(timer)
            }
            silenceTimer = null
            
            speechService?.stop()
            speechService?.shutdown()
            speechService = null
            recognizer?.close()
            recognizer = null
            model = null
            currentLanguage = null
            lastPartialResult = ""
            resultSent = false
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
                    Log.d(TAG, "Parsed partial text: '$text' (${text.length} chars)")
                    
                    if (text.isNotEmpty()) {
                        lastPartialResult = text
                        channel.invokeMethod("onPartialResult", text)
                        
                        // Cancel existing silence timer
                        silenceTimer?.let { timer ->
                            mainHandler.removeCallbacks(timer)
                        }
                        
                        // Start new silence timer - auto-stop after 2 seconds of silence
                        silenceTimer = Runnable {
                            if (!resultSent && lastPartialResult.isNotEmpty()) {
                                Log.d(TAG, "Silence detected - auto-finalizing result: $lastPartialResult")
                                speechService?.stop()
                                channel.invokeMethod("onResult", lastPartialResult)
                                resultSent = true
                                lastPartialResult = ""
                            }
                        }
                        mainHandler.postDelayed(silenceTimer!!, SILENCE_TIMEOUT_MS)
                    } else {
                        Log.d(TAG, "Empty partial result - ignoring")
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
                    // Cancel silence timer
                    silenceTimer?.let { timer ->
                        mainHandler.removeCallbacks(timer)
                    }
                    
                    // Only process if we haven't sent a result yet
                    if (!resultSent) {
                        val text = parseVoskResult(it)
                        if (text.isNotEmpty()) {
                            lastPartialResult = "" // Clear partial since we have final
                            speechService?.stop()
                            channel.invokeMethod("onResult", text)
                            resultSent = true
                        } else if (lastPartialResult.isNotEmpty()) {
                            // Use last partial if final is empty
                            speechService?.stop()
                            channel.invokeMethod("onResult", lastPartialResult)
                            resultSent = true
                            lastPartialResult = ""
                        } else {
                            speechService?.stop()
                            channel.invokeMethod("onError", "No text recognized")
                            resultSent = true
                        }
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error in onResult", e)
                    if (!resultSent) {
                        channel.invokeMethod("onError", e.message ?: "Unknown error")
                        resultSent = true
                    }
                }
            }
        } ?: run {
            // hypothesis is null
            if (lastPartialResult.isNotEmpty() && !resultSent) {
                mainHandler.post {
                    Log.d(TAG, "Using last partial result: $lastPartialResult")
                    channel.invokeMethod("onResult", lastPartialResult)
                    resultSent = true
                    lastPartialResult = ""
                }
            }
        }
    }

    override fun onFinalResult(hypothesis: String?) {
        Log.d(TAG, "Final result: $hypothesis")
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
            // Cancel silence timer
            silenceTimer?.let { timer ->
                mainHandler.removeCallbacks(timer)
            }
            
            if (!resultSent) {
                // If we have partial result, use it
                if (lastPartialResult.isNotEmpty()) {
                    Log.d(TAG, "Timeout - using last partial result: $lastPartialResult")
                    channel.invokeMethod("onResult", lastPartialResult)
                    resultSent = true
                    lastPartialResult = ""
                } else {
                    speechService?.stop()
                    channel.invokeMethod("onError", "Timeout - no speech detected")
                    resultSent = true
                }
            }
        }
    }

    private fun parseVoskResult(json: String): String {
        return try {
            Log.d(TAG, "Parsing JSON: $json")
            
            // Try to extract "text" field first (for final results)
            var textPattern = """"text"\s*:\s*"([^"]*)"""".toRegex()
            var matchResult = textPattern.find(json)
            var text = matchResult?.groupValues?.get(1)
            
            // If no "text" field, try "partial" field (for partial results)
            if (text.isNullOrEmpty()) {
                textPattern = """"partial"\s*:\s*"([^"]*)"""".toRegex()
                matchResult = textPattern.find(json)
                text = matchResult?.groupValues?.get(1)
            }
            
            val result = text ?: ""
            Log.d(TAG, "Extracted text: '$result'")
            result
        } catch (e: Exception) {
            Log.e(TAG, "Error parsing Vosk result", e)
            ""
        }
    }
}
