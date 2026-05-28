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

```powershell
.\build.ps1
```

构建产物：`build/windows/x64/runner/Release/`

#### Windows 构建前置要求

1. **Flutter SDK**（已加入系统 PATH）
2. **Visual Studio Build Tools** — 需安装 "Desktop development with C++" 工作负载
3. 首次构建前运行 `flutter pub get` 安装依赖

## 前置依赖

### 鸿蒙（hdc）
- macOS：构建脚本自动从 DevEco Studio SDK 复制
- Windows：`hdc.exe` 和 `libusb_shared.dll` 已内置在 `windows/Runner/Resources/`，构建脚本自动打包

### Android（adb）
- macOS：构建脚本自动从 Android SDK (`~/Library/Android/sdk/platform-tools/`) 复制
- Windows：`adb.exe`、`AdbWinApi.dll`、`AdbWinUsbApi.dll` 已内置在 `windows/Runner/Resources/`，构建脚本自动打包

### iOS（ideviceinstaller）
- macOS：安装 `brew install libimobiledevice ideviceinstaller`，构建脚本自动查找并打包
- Windows：全套 `libimobiledevice` Windows 二进制（含 `ideviceinstaller.exe`、`idevice_id.exe`、`ideviceinfo.exe` 及所有 DLL 依赖）已内置，构建脚本自动打包

> 以上工具缺省不影响构建，仅对应平台功能不可用。

## 新电脑部署注意事项

将 `build/windows/x64/runner/Release/` 文件夹（或 zip 包）复制到新 Windows 电脑即可运行，无需额外配置 Flutter 或编译环境。

| 平台 | 是否需要额外安装 |
|------|---------------|
| 鸿蒙 | 手机开启开发者模式 + USB 调试 |
| Android | 手机开启 USB 调试；部分品牌需安装品牌驱动 |
| **iOS** | **需安装 Apple 驱动**（iTunes 或 [Apple Mobile Device Support](https://support.apple.com/downloads/apple-mobile-device-support)），手机需点击"信任此电脑" |

**iOS 驱动说明**：由于 Apple 驱动为专有软件，无法直接打包分发。首次在新电脑使用 iOS 安装功能时，若未安装 iTunes，请下载安装 [Apple Mobile Device Support](https://support.apple.com/downloads/apple-mobile-device-support)。安装后重启应用即可识别 iOS 设备。
