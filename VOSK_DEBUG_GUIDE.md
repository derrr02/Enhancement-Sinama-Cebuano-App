# Vosk STT Debugging Guide

## Problem: Mic button not working for Tagalog/English

### Step 1: Check Logs
Connect your Android device and run:
```powershell
.\view_logs.ps1
```

Or manually:
```powershell
adb logcat | Select-String -Pattern "VoskPlugin|Vosk|flutter"
```

### Step 2: Look for These Error Messages

#### Model Not Found
If you see:
```
❌ Model directory is empty or doesn't exist: models/vosk-model-xxx
```
**Solution**: The Vosk model files are not in the correct location.

#### Initialization Failed
If you see:
```
❌ Failed to unpack Vosk model
```
**Solution**: Model files might be corrupted or incomplete.

#### Permission Denied  
If you see:
```
❌ Microphone permission denied
```
**Solution**: Grant microphone permission in Android settings.

#### Native Library Error
If you see:
```
java.lang.UnsatisfiedLinkError
```
**Solution**: The Vosk .aar library is not properly included.

### Step 3: Test Steps

1. **Install the APK**
   ```powershell
   adb install -r build\app\outputs\flutter-apk\app-release.apk
   ```

2. **Open the app and check logs**
   - Open the translation screen
   - Tap the microphone button
   - Watch the logs for errors

3. **Look for initialization logs**
   You should see:
   ```
   🔧 Initializing Vosk for ENGLISH (model: vosk-model-small-en-us-0.15)
   ✅ Vosk model initialized successfully for ENGLISH
   ✅ Started listening for ENGLISH
   ```

### Step 4: Common Fixes

#### Fix 1: Rebuild with clean
```powershell
flutter clean
flutter build apk
```

#### Fix 2: Check model files exist
The models should be in:
- `android/app/src/main/assets/models/vosk-model-small-en-us-0.15/`
- `android/app/src/main/assets/models/vosk-model-tl-ph-generic-0.6/vosk-model-tl-ph-generic-0.6/`

#### Fix 3: Reinstall app
```powershell
adb uninstall com.example.translation_app_ui
adb install build\app\outputs\flutter-apk\app-release.apk
```

### Step 5: Test on Emulator
If physical device still fails, try on emulator:
```powershell
flutter emulators --launch <emulator_name>
flutter run
```

### Expected Behavior
When mic button is pressed:
1. Mic icon turns red
2. Logs show "Started listening"
3. Speak for 1-2 seconds
4. After 2 seconds of silence, result appears
5. Mic icon returns to normal

### If Still Not Working

Run the app in debug mode to see Console output:
```powershell
# Connect device
adb devices

# Run app
flutter run --verbose
```

Then press the mic button and copy the full error message.
