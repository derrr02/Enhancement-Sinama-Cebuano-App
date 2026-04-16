# Script to view Android logs for debugging Vosk STT
Write-Host "=== Viewing Android Logs ===" -ForegroundColor Green
Write-Host "Press Ctrl+C to stop" -ForegroundColor Yellow
Write-Host ""

# Clear existing logs
adb logcat -c

# View logs with filters for our app
adb logcat | Select-String -Pattern "VoskPlugin|flutter|translation_app"
