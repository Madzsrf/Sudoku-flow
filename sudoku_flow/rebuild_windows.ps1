$ErrorActionPreference = "Stop"

# Run this script from the extracted Sudoku Flow project.
if (-not (Test-Path ".\pubspec.yaml")) {
    Write-Host "Open PowerShell in the Sudoku Flow project folder first." -ForegroundColor Red
    exit 1
}

Write-Host "`n[1/5] Stopping Gradle..." -ForegroundColor Cyan
if (Test-Path ".\android\gradlew.bat") {
    Push-Location ".\android"
    try {
        & .\gradlew.bat --stop
    }
    finally {
        Pop-Location
    }
}

Write-Host "`n[2/5] Removing generated build caches..." -ForegroundColor Cyan
$generatedFolders = @(".\build", ".\.dart_tool", ".\android\.gradle")
foreach ($folder in $generatedFolders) {
    if (Test-Path $folder) {
        Remove-Item -LiteralPath $folder -Recurse -Force
    }
}

Write-Host "`n[3/5] Using a Pub cache on the same drive as this project..." -ForegroundColor Cyan
# The uploaded project was on D: while the default Windows Pub cache was on C:.
# Kotlin incremental compilation can fail when source files have different drive roots.
$env:PUB_CACHE = Join-Path $PSScriptRoot ".pub-cache"
New-Item -ItemType Directory -Force -Path $env:PUB_CACHE | Out-Null
Write-Host "PUB_CACHE = $env:PUB_CACHE"

Write-Host "`n[4/5] Fetching Flutter dependencies..." -ForegroundColor Cyan
& flutter pub get
if ($LASTEXITCODE -ne 0) {
    Write-Host "flutter pub get failed. Review the output above." -ForegroundColor Red
    exit $LASTEXITCODE
}

Write-Host "`n[5/5] Building Sudoku Flow release APK..." -ForegroundColor Cyan
& flutter build apk --release
if ($LASTEXITCODE -ne 0) {
    Write-Host "Release build failed. Copy the first error block from the output." -ForegroundColor Red
    exit $LASTEXITCODE
}

$apk = ".\build\app\outputs\flutter-apk\app-release.apk"
if (Test-Path $apk) {
    Write-Host "`nBuild successful: $apk" -ForegroundColor Green
    Invoke-Item ".\build\app\outputs\flutter-apk"
} else {
    Write-Host "Build command completed but the expected APK was not found." -ForegroundColor Yellow
    exit 1
}
