#!/bin/sh
# 构建 HAP Installer 后，将 hdc 打包进 .app
BUILD_DIR="${1:-build/macos/Build/Products/Release}"
APP_PATH="$BUILD_DIR/hap_installer.app"

if [ ! -d "$APP_PATH" ]; then
    BUILD_DIR="build/macos/Build/Products/Debug"
    APP_PATH="$BUILD_DIR/hap_installer.app"
fi

if [ ! -d "$APP_PATH" ]; then
    echo "错误: 找不到 hap_installer.app，请先构建项目"
    exit 1
fi

echo "打包 hdc 到 $APP_PATH"
cp macos/Runner/Resources/hdc "$APP_PATH/Contents/MacOS/hdc"
chmod +x "$APP_PATH/Contents/MacOS/hdc"
echo "完成! 应用路径: $APP_PATH"
