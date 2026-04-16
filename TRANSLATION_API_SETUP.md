# Quick Start: Setup Translation API

## Step 1: Install Python Dependencies
```bash
pip install flask flask-cors requests
```

## Step 2: Run the Translation API Server
Set your Hugging Face token first (required for Cebuano speech recognition):

```powershell
$env:HF_TOKEN="hf_YOUR_NEW_TOKEN"
```

```bash
python translation_api_server.py
```

You should see:
```
Translation API Server Starting...
📡 Server will run on:
   - Local: http://localhost:5000
   - Network: http://0.0.0.0:5000
```

## Step 3: Test the API

### Option A: Using Command Line (PowerShell)
```powershell
# Test health check
Invoke-RestMethod -Uri "http://localhost:5000/api/health" -Method GET

# Test STT health check (used by app's Cebuano speech service)
Invoke-RestMethod -Uri "http://localhost:5000/health" -Method GET

# Test translation
$body = @{
    text = "kamusta"
    from = "cebuano"
    to = "sama"
} | ConvertTo-Json

Invoke-RestMethod -Uri "http://localhost:5000/api/translate" -Method POST -ContentType "application/json" -Body $body
```

### Option B: Using Browser
Open: http://localhost:5000

## Step 4: Configure Flutter App

### For Android Emulator:
In your Flutter app, add this anywhere (e.g., in `main.dart` before running):

```dart
import 'package:translation_app_ui/services/translation_api_service.dart';

void main() {
  // Configure API URL for Android Emulator
  TranslationApiService.setApiUrl('http://10.0.2.2:5000/api');
  
  runApp(MyApp());
}
```

### For Real Device (Same WiFi):
1. Find your computer's IP address:
   ```powershell
   ipconfig
   ```
   Look for "IPv4 Address" (e.g., 192.168.1.10)

2. Update Flutter app:
   ```dart
   TranslationApiService.setApiUrl('http://192.168.1.10:5000/api');
   ```

3. Make sure:
   - Computer and phone are on same WiFi
   - Windows Firewall allows port 5000
   - API server is running

## Step 5: Test in Flutter App

Run your Flutter app and:
1. Go to Translation Screen
2. Select: Cebuano → Sama
3. Type: "kamusta"
4. Press translate
5. Should show: "kumusta" or "hello" (from API)

Check console logs:
- ✅ `🌐 Attempting API translation: Cebuano → Sama`
- ✅ `✅ API translation successful: 2 results`

Or if offline:
- ⚠️ `⚠️ API translation failed, using offline database`
- 📀 `📀 Using offline database for translation`

## Troubleshooting

### API Server Not Starting
```bash
# Check if port 5000 is already in use
netstat -ano | findstr :5000

# Kill the process if needed
taskkill /PID <process_id> /F

# Try again
python translation_api_server.py
```

### Can't Connect from Emulator
- Make sure you use `http://10.0.2.2:5000/api` (not localhost)
- Check if API server is running
- Test health endpoint first

### Can't Connect from Real Device
- Ensure same WiFi network
- Check firewall settings
- Try pinging your computer from phone
- Use correct IP address

### Allow Through Windows Firewall
```powershell
# Run as Administrator
New-NetFirewallRule -DisplayName "Translation API" -Direction Inbound -LocalPort 5000 -Protocol TCP -Action Allow
```

## Adding More Translations

### Option A: Edit the Python File
Open `translation_api_server.py` and add to the dictionary:
```python
CEBUANO_TO_SAMA = {
    'kamusta': ['kumusta', 'hello'],
    'maayo': ['mabiya', 'good'],
    'salamat': ['sukul', 'thanks'],
    # Add more here
    'kumusta': ['hello', 'hi'],
}
```

### Option B: Use the API Endpoint
```powershell
$body = @{
    cebuano = "kumusta"
    sama = @("hello", "hi")
} | ConvertTo-Json

Invoke-RestMethod -Uri "http://localhost:5000/api/add_translation" -Method POST -ContentType "application/json" -Body $body
```

## Next Steps

1. **Replace Sample Dictionary**: Integrate your actual trained translation model
2. **Add Database**: Store translations in SQLite or PostgreSQL
3. **Deploy to Cloud**: Use Heroku, Railway, or AWS for permanent hosting
4. **Add Authentication**: Secure your API with API keys
5. **Add Logging**: Track usage and errors

## Files Created

- `lib/services/translation_api_service.dart` - API client in Flutter
- `lib/services/connectivity_service.dart` - Internet connection checker
- `lib/data/word_repository.dart` - Updated with API integration
- `translation_api_server.py` - Sample Python server
- `INTERNET_TRANSLATION_GUIDE.md` - Detailed documentation

## Ready to Use!

Your app now supports:
- ✅ Offline STT using trained Cebuano model
- ✅ Online translation (Cebuano ↔ Sama) via API
- ✅ Automatic fallback to local database
- ✅ Easy configuration for different environments
