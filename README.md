# App 安装器

将安装包安装到鸿蒙 / Android / iOS 手机的桌面工具。

支持格式：`.hap` / `.app` / `.apk` / `.ipa`

## 构建

### macOS

```bash
./build.sh macos
```

构建产物：`build/macos/Build/Products/Release/hap_installer.app`

### Windows

```bash
./build.sh windows
```

构建产物：`build/windows/x64/runner/Release/`

## 前置依赖

### 鸿蒙（hdc）
- macOS：构建脚本自动从 DevEco Studio SDK 复制
- Windows：需将 `hdc.exe` 和 `libusb_shared.dll` 放到 `windows/Runner/Resources/`

### Android（adb）
- macOS：构建脚本自动从 Android SDK (`~/Library/Android/sdk/platform-tools/`) 复制
- Windows：需将 `adb.exe`、`AdbWinApi.dll`、`AdbWinUsbApi.dll` 放到 `windows/Runner/Resources/`

### iOS（ideviceinstaller）
- macOS：安装 `brew install libimobiledevice ideviceinstaller`，构建脚本自动查找并打包
- Windows：需将 `ideviceinstaller.exe`、`idevice_id.exe`、`ideviceinfo.exe` 及 `libimobiledevice.dll`、`libplist.dll`、`libusbmuxd.dll` 放到 `windows/Runner/Resources/`

> 以上工具缺省不影响构建，仅对应平台功能不可用。
