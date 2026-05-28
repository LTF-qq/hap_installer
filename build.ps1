# HAP Installer Windows Build Script
# Usage: .\build.ps1
# Prerequisite: Flutter SDK is in PATH

$ErrorActionPreference = "Stop"

Set-Location $PSScriptRoot

Write-Host "Building Windows version..." -ForegroundColor Cyan

# Build Flutter Windows Release
flutter build windows --release
if ($LASTEXITCODE -ne 0) {
    Write-Host "Build failed!" -ForegroundColor Red
    exit 1
}

$BUILD_DIR = "build/windows/x64/runner/Release"
$RES_DIR = "windows\Runner\Resources"

# Copy hdc.exe (HarmonyOS debug tool)
if (Test-Path "$RES_DIR\hdc.exe") {
    Copy-Item "$RES_DIR\hdc.exe" "$BUILD_DIR\hdc.exe" -Force
    Write-Host "hdc.exe packed" -ForegroundColor Green
} else {
    Write-Host "WARNING: $RES_DIR\hdc.exe not found" -ForegroundColor Yellow
    Write-Host "Copy hdc.exe from DevEco Studio SDK openharmony/toolchains/"
}

# Copy libusb_shared.dll (runtime dependency of hdc.exe)
if (Test-Path "$RES_DIR\libusb_shared.dll") {
    Copy-Item "$RES_DIR\libusb_shared.dll" "$BUILD_DIR\libusb_shared.dll" -Force
    Write-Host "libusb_shared.dll packed" -ForegroundColor Green
} else {
    Write-Host "WARNING: $RES_DIR\libusb_shared.dll not found" -ForegroundColor Yellow
    Write-Host "Copy libusb_shared.dll from DevEco Studio SDK openharmony/toolchains/"
}

# Copy adb.exe (Android debug tool)
if (Test-Path "$RES_DIR\adb.exe") {
    Copy-Item "$RES_DIR\adb.exe" "$BUILD_DIR\adb.exe" -Force
    Write-Host "adb.exe packed" -ForegroundColor Green
} else {
    Write-Host "WARNING: $RES_DIR\adb.exe not found" -ForegroundColor Yellow
    Write-Host "Copy adb.exe, AdbWinApi.dll, AdbWinUsbApi.dll from Android SDK platform-tools/"
}

# adb.exe DLL dependencies
foreach ($dll in @("AdbWinApi.dll", "AdbWinUsbApi.dll")) {
    if (Test-Path "$RES_DIR\$dll") {
        Copy-Item "$RES_DIR\$dll" "$BUILD_DIR\$dll" -Force
        Write-Host "$dll packed" -ForegroundColor Green
    }
}

# Copy iOS tools (ideviceinstaller / idevice_id etc.)
foreach ($tool in @("ideviceinstaller.exe", "idevice_id.exe", "ideviceinfo.exe")) {
    if (Test-Path "$RES_DIR\$tool") {
        Copy-Item "$RES_DIR\$tool" "$BUILD_DIR\$tool" -Force
        Write-Host "$tool packed" -ForegroundColor Green
    } else {
        Write-Host "INFO: $tool not found, iOS install unavailable" -ForegroundColor Yellow
    }
}

# libimobiledevice DLL dependencies
foreach ($dll in @(
    "imobiledevice.dll", "plist.dll", "usbmuxd.dll",
    "zip.dll", "bz2.dll", "lzma.dll",
    "libcrypto-1_1-x64.dll", "libssl-1_1-x64.dll",
    "libusb-1.0.dll", "libusb0.dll", "libxml2.dll", "zlib1.dll",
    "iconv-2.dll", "pthreadVC3.dll", "vcruntime140.dll",
    "readline.dll", "getopt.dll",
    "libcurl.dll", "pcre.dll", "pcreposix.dll",
    "ideviceactivation.dll", "irecovery.dll",
    "imobiledevice-net-lighthouse.dll",
    "libimobiledevice.dll", "libplist.dll", "libusbmuxd.dll"
)) {
    if (Test-Path "$RES_DIR\$dll") {
        Copy-Item "$RES_DIR\$dll" "$BUILD_DIR\$dll" -Force
        Write-Host "$dll packed" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Build complete!" -ForegroundColor Green
Write-Host "App path: $BUILD_DIR"
Write-Host "Distribution: zip the entire Release folder"
