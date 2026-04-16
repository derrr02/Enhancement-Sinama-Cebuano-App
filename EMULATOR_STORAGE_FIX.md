# 🔧 Fix: INSTALL_FAILED_INSUFFICIENT_STORAGE

## Problem:
- Your APK is **484.87 MB** (huge because of Vosk models)
- Emulator doesn't have enough storage

## ✅ SOLUTION 1: Use Physical Device (RECOMMENDED)

1. Connect your phone via USB
2. Enable USB debugging on phone
3. Run:
   ```bash
   flutter run
   ```

Phone nimo usually daghan storage compared sa emulator!

---

## ✅ SOLUTION 2: Increase Emulator Storage

1. Open Android Studio
2. Go to: **Tools** → **Device Manager**
3. Edit your emulator (sdk gphone64 x86 64)
4. Click **Show Advanced Settings**
5. Change **Internal Storage** from 2GB to **8GB**
6. Click **Finish**
7. Start emulator and run:
   ```bash
   flutter run
   ```

---

## ✅ SOLUTION 3: Cold Boot Emulator (Clear Everything)

```powershell
# Close emulator then:
C:\Users\deric\AppData\Local\Android\Sdk\emulator\emulator.exe -avd sdk_gphone64_x86_64 -wipe-data
```

This will delete everything from emulator and start fresh.

---

## ✅ SOLUTION 4: Build Release APK & Manual Install

```bash
# Build smaller release APK
flutter build apk --release

# Manual install
C:\Users\deric\AppData\Local\Android\Sdk\platform-tools\adb.exe install -r build\app\outputs\flutter-apk\app-release.apk
```

---

## 📊 Why So Big?

Your APK contains:
- Vosk English model: ~40 MB
- Vosk Tagalog model: ~40 MB  
- Cebuano CNN model: 3.4 MB
- Debug symbols and uncompressed assets: ~400 MB

**Release APK will be smaller** (~180 MB) because it's optimized and compressed.

---

## 🎯 BEST SOLUTION:

**Use your physical phone bro!** Just:
1. Connect phone via USB
2. `flutter run`
3. Done!

Mas dali ug mas dako ang storage sa phone compared sa emulator.
