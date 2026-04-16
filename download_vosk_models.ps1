# Vosk Model Download and Setup Script
# Run this from the translation_app_ui directory

Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Vosk Model Download & Setup Script" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host ""

# Create directories
$assetsDir = "android\app\src\main\assets\models"
$libsDir = "android\app\libs"

Write-Host "Creating directories..." -ForegroundColor Yellow
New-Item -ItemType Directory -Force -Path $assetsDir | Out-Null
New-Item -ItemType Directory -Force -Path $libsDir | Out-Null
Write-Host "✓ Directories created" -ForegroundColor Green
Write-Host ""

# Download Tagalog model
$tagalogUrl = "https://alphacephei.com/vosk/models/vosk-model-tl-ph-generic-0.6.zip"
$tagalogZip = "vosk-model-tl-ph-generic-0.6.zip"

Write-Host "Downloading Tagalog model (~40MB)..." -ForegroundColor Yellow
Write-Host "URL: $tagalogUrl" -ForegroundColor Gray
try {
    Invoke-WebRequest -Uri $tagalogUrl -OutFile $tagalogZip -UseBasicParsing
    Write-Host "✓ Tagalog model downloaded" -ForegroundColor Green
    
    Write-Host "Extracting Tagalog model..." -ForegroundColor Yellow
    Expand-Archive -Path $tagalogZip -DestinationPath $assetsDir -Force
    Remove-Item $tagalogZip
    Write-Host "✓ Tagalog model extracted to $assetsDir" -ForegroundColor Green
} catch {
    Write-Host "✗ Failed to download Tagalog model: $_" -ForegroundColor Red
}
Write-Host ""

# Download English model
$englishUrl = "https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip"
$englishZip = "vosk-model-small-en-us-0.15.zip"

Write-Host "Downloading English model (~40MB)..." -ForegroundColor Yellow
Write-Host "URL: $englishUrl" -ForegroundColor Gray
try {
    Invoke-WebRequest -Uri $englishUrl -OutFile $englishZip -UseBasicParsing
    Write-Host "✓ English model downloaded" -ForegroundColor Green
    
    Write-Host "Extracting English model..." -ForegroundColor Yellow
    Expand-Archive -Path $englishZip -DestinationPath $assetsDir -Force
    Remove-Item $englishZip
    Write-Host "✓ English model extracted to $assetsDir" -ForegroundColor Green
} catch {
    Write-Host "✗ Failed to download English model: $_" -ForegroundColor Red
}
Write-Host ""

# Download Vosk AAR library
$aarUrl = "https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-android-0.3.45.aar"
$aarFile = "$libsDir\vosk-android-0.3.45.aar"

Write-Host "Downloading Vosk AAR library (~15MB)..." -ForegroundColor Yellow
Write-Host "URL: $aarUrl" -ForegroundColor Gray
try {
    Invoke-WebRequest -Uri $aarUrl -OutFile $aarFile -UseBasicParsing
    Write-Host "✓ Vosk AAR library downloaded to $libsDir" -ForegroundColor Green
} catch {
    Write-Host "✗ Failed to download Vosk AAR: $_" -ForegroundColor Red
}
Write-Host ""

# Verify files
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Verification" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan

$tagalogModel = "$assetsDir\vosk-model-tl-ph-generic-0.6"
$englishModel = "$assetsDir\vosk-model-small-en-us-0.15"

if (Test-Path $tagalogModel) {
    Write-Host "✓ Tagalog model: $tagalogModel" -ForegroundColor Green
} else {
    Write-Host "✗ Tagalog model not found!" -ForegroundColor Red
}

if (Test-Path $englishModel) {
    Write-Host "✓ English model: $englishModel" -ForegroundColor Green
} else {
    Write-Host "✗ English model not found!" -ForegroundColor Red
}

if (Test-Path $aarFile) {
    Write-Host "✓ Vosk AAR: $aarFile" -ForegroundColor Green
} else {
    Write-Host "✗ Vosk AAR not found!" -ForegroundColor Red
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Next Steps" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "1. Update android/app/build.gradle.kts (see VOSK_NATIVE_IMPLEMENTATION.md)" -ForegroundColor Yellow
Write-Host "2. Create VoskPlugin.kt (see VOSK_NATIVE_IMPLEMENTATION.md)" -ForegroundColor Yellow
Write-Host "3. Update MainActivity.kt (see VOSK_NATIVE_IMPLEMENTATION.md)" -ForegroundColor Yellow
Write-Host "4. Run: flutter clean && flutter build apk" -ForegroundColor Yellow
Write-Host ""
Write-Host "Full instructions in: VOSK_NATIVE_IMPLEMENTATION.md" -ForegroundColor Cyan
