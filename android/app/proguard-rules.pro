# TensorFlow Lite
-keep class org.tensorflow.lite.** { *; }
-keep interface org.tensorflow.lite.** { *; }
-keep class org.tensorflow.lite.gpu.** { *; }
-dontwarn org.tensorflow.lite.**
-dontwarn org.tensorflow.lite.gpu.**

# Keep TFLite Flutter plugin
-keep class org.tensorflow.** { *; }

# Vosk Speech Recognition
-keep class org.vosk.** { *; }
-keep class org.vosk.android.** { *; }
-keep interface org.vosk.** { *; }
-dontwarn org.vosk.**

# Keep JNA (required by Vosk)
-keep class com.sun.jna.** { *; }
-keep class * implements com.sun.jna.** { *; }
-dontwarn com.sun.jna.**

# Keep native methods
-keepclasseswithmembernames class * {
    native <methods>;
}

# Keep classes used by TFLite through reflection
-keepclassmembers class * {
    @org.tensorflow.** *;
}
