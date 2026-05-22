#!/bin/sh
# HAP 安装器构建脚本
# 用法: ./build.sh [macos|windows]  默认 macos
platform=${1:-macos}

cd "$(cd "$(dirname "$0")" && pwd)"

export JAVA_HOME=$(/usr/libexec/java_home -v 11)
export FLUTTER_SDK=/Users/li/fvm/versions/3.38.1
export PATH="$FLUTTER_SDK/bin:$JAVA_HOME/bin:$PATH"

if [ "$platform" = "windows" ]; then
    echo "构建 Windows 版本..."
    flutter build windows --release || exit 1

    BUILD_DIR="build/windows/x64/runner/Release"
    if [ -f "windows/Runner/Resources/hdc.exe" ]; then
        cp windows/Runner/Resources/hdc.exe "$BUILD_DIR/hdc.exe"
        echo "hdc.exe 已打包"
    else
        echo "\033[33;1m警告: 未找到 windows/Runner/Resources/hdc.exe\033[0m"
        echo "请从 DevEco Studio SDK 的 openharmony/toolchains/ 下复制 hdc.exe"
    fi

    # 复制 libusb DLL（hdc.exe 的运行时依赖）
    if [ -f "windows/Runner/Resources/libusb_shared.dll" ]; then
        cp windows/Runner/Resources/libusb_shared.dll "$BUILD_DIR/libusb_shared.dll"
        echo "libusb_shared.dll 已打包"
    else
        echo "\033[33;1m警告: 未找到 windows/Runner/Resources/libusb_shared.dll\033[0m"
        echo "请从 DevEco Studio SDK 的 openharmony/toolchains/ 下复制 libusb_shared.dll"
    fi

    # 复制 adb（Android 调试工具）
    if [ -f "windows/Runner/Resources/adb.exe" ]; then
        cp windows/Runner/Resources/adb.exe "$BUILD_DIR/adb.exe"
        echo "adb.exe 已打包"
    else
        echo "\033[33;1m警告: 未找到 windows/Runner/Resources/adb.exe\033[0m"
        echo "请从 Android SDK 的 platform-tools/ 下复制 adb.exe 及 AdbWinApi.dll、AdbWinUsbApi.dll"
    fi
    # adb.exe 的 DLL 依赖
    for dll in AdbWinApi.dll AdbWinUsbApi.dll; do
        if [ -f "windows/Runner/Resources/$dll" ]; then
            cp "windows/Runner/Resources/$dll" "$BUILD_DIR/$dll"
            echo "$dll 已打包"
        fi
    done

    # 复制 iOS 工具（ideviceinstaller / idevice_id 等）
    for tool in ideviceinstaller.exe idevice_id.exe ideviceinfo.exe; do
        if [ -f "windows/Runner/Resources/$tool" ]; then
            cp "windows/Runner/Resources/$tool" "$BUILD_DIR/$tool"
            echo "$tool 已打包"
        else
            echo "\033[33;1m提示: 未找到 $tool，iOS 安装功能不可用\033[0m"
        fi
    done
    # libimobiledevice DLL 依赖
    for dll in libimobiledevice.dll libplist.dll libusbmuxd.dll; do
        if [ -f "windows/Runner/Resources/$dll" ]; then
            cp "windows/Runner/Resources/$dll" "$BUILD_DIR/$dll"
            echo "$dll 已打包"
        fi
    done

    echo "\033[32;1m构建完成!\033[0m"
    echo "应用路径: $BUILD_DIR"
    echo "分发方式: 将整个 Release 文件夹压缩为 zip"
else
    echo "构建 macOS 版本..."
    flutter build macos --release || exit 1

    APP_PATH="build/macos/Build/Products/Release/hap_installer.app"
    MACOS_DIR="$APP_PATH/Contents/MacOS"
    HDC_SRC="/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains"

    # 复制 hdc 和 libusb_shared.dylib
    cp "$HDC_SRC/hdc" "$MACOS_DIR/hdc"
    cp "$HDC_SRC/libusb_shared.dylib" "$MACOS_DIR/libusb_shared.dylib"

    # 修复 hdc 的动态库路径：@rpath -> @executable_path
    install_name_tool -change @rpath/libusb_shared.dylib @executable_path/libusb_shared.dylib "$MACOS_DIR/hdc"

    # 重新签名（修改二进制会破坏签名）
    codesign --force --sign - "$MACOS_DIR/libusb_shared.dylib"
    codesign --force --sign - "$MACOS_DIR/hdc"

    # 复制 adb（Android 调试工具）
    ADB_SRC="$HOME/Library/Android/sdk/platform-tools"
    if [ -f "$ADB_SRC/adb" ]; then
        cp "$ADB_SRC/adb" "$MACOS_DIR/adb"
        chmod +x "$MACOS_DIR/adb"
        codesign --force --sign - "$MACOS_DIR/adb"
        echo "adb 已打包"
    else
        echo "\033[33;1m警告: 未找到 adb，请安装 Android SDK platform-tools\033[0m"
        echo "默认路径: $ADB_SRC"
    fi

    # 复制 iOS 工具（libimobiledevice）并修复所有 dylib 依赖路径
    # 确保打包的二进制在无 Homebrew 环境下也能正常运行（不依赖绝对路径）
    HOMEBREW_PREFIX=$(brew --prefix 2>/dev/null || echo '/opt/homebrew')
    HOMEBREW_BIN="$HOMEBREW_PREFIX/bin"

    # 预先清除 MacOS 目录中旧的 iOS 工具文件（codesign 后只读且有 xattr，必须先删除再复制）
    for f in ideviceinstaller idevice_id ideviceinfo libplist-2.0.4.dylib libimobiledevice-glue-1.0.0.dylib libusbmuxd-2.0.7.dylib libimobiledevice-1.0.6.dylib libssl.3.dylib libcrypto.3.dylib liblzma.5.dylib libzstd.1.dylib libzip.5.dylib; do
        target="$MACOS_DIR/$f"
        if [ -f "$target" ]; then
            xattr -c "$target" 2>/dev/null
            chmod u+w "$target" 2>/dev/null
            rm -f "$target"
        fi
    done

    # 需要打包的工具列表
    IOS_TOOLS="ideviceinstaller idevice_id ideviceinfo"
    # 需要打包的 dylib 列表（完整版本名，顺序：被依赖的先复制）
    IOS_DYLIBS="
        libplist-2.0.4.dylib
        libimobiledevice-glue-1.0.0.dylib
        libusbmuxd-2.0.7.dylib
        libimobiledevice-1.0.6.dylib
        libssl.3.dylib
        libcrypto.3.dylib
        liblzma.5.dylib
        libzstd.1.dylib
        libzip.5.dylib
    "

    # 查找 dylib 真实路径的函数
    find_dylib() {
        local name="$1"
        # 遍历 Homebrew opt 下所有 lib 目录
        for candidate in \
            "$HOMEBREW_PREFIX/opt/libplist/lib/$name" \
            "$HOMEBREW_PREFIX/opt/libimobiledevice-glue/lib/$name" \
            "$HOMEBREW_PREFIX/opt/libusbmuxd/lib/$name" \
            "$HOMEBREW_PREFIX/opt/libimobiledevice/lib/$name" \
            "$HOMEBREW_PREFIX/opt/openssl@3/lib/$name" \
            "$HOMEBREW_PREFIX/opt/xz/lib/$name" \
            "$HOMEBREW_PREFIX/opt/zstd/lib/$name" \
            "$HOMEBREW_PREFIX/opt/libzip/lib/$name" \
            "$HOMEBREW_PREFIX/lib/$name"; do
            if [ -f "$candidate" ]; then
                # 解析符号链接
                echo "$(python3 -c "import os; print(os.path.realpath('$candidate'))" 2>/dev/null || echo "$candidate")"
                return 0
            fi
        done
        return 1
    }

    # 1. 复制所有 dylib 并修复 id
    echo "--- 打包 iOS dylib 依赖 ---"
    for dylib in $IOS_DYLIBS; do
        dylib=$(echo "$dylib" | tr -d ' ')
        [ -z "$dylib" ] && continue
        src=$(find_dylib "$dylib")
        if [ -n "$src" ] && [ -f "$src" ]; then
            chmod u+w "$MACOS_DIR/$dylib" 2>/dev/null  # 先赋写权限，再删除，兼容只读文件
            rm -f "$MACOS_DIR/$dylib"
            cp "$src" "$MACOS_DIR/$dylib"
            chmod 755 "$MACOS_DIR/$dylib"
            # 修改 dylib 自身的 id 为 @executable_path 相对路径
            install_name_tool -id "@executable_path/$dylib" "$MACOS_DIR/$dylib" 2>/dev/null
            echo "  $dylib OK"
        else
            echo "  [WARN] $dylib not found"
        fi
    done

    # 2. 修复所有 dylib 内部的交叉引用路径
    echo "--- 修复 dylib 内部交叉引用 ---"
    for dylib in $IOS_DYLIBS; do
        dylib=$(echo "$dylib" | tr -d ' ')
        [ -z "$dylib" ] && continue
        target="$MACOS_DIR/$dylib"
        [ -f "$target" ] || continue
        # 找出所有指向 /opt/homebrew 或 /usr/local 的依赖，替换为 @executable_path
        otool -L "$target" 2>/dev/null | grep -E '(/opt/homebrew|/usr/local)' | awk '{print $1}' | while read old_path; do
            dep_name=$(basename "$old_path")
            install_name_tool -change "$old_path" "@executable_path/$dep_name" "$target" 2>/dev/null
        done
    done

    # 3. 复制 iOS 工具并修复其 dylib 引用
    echo "--- 打包 iOS 工具 ---"
    for tool in $IOS_TOOLS; do
        src=""
        if [ -f "macos/Runner/Resources/$tool" ]; then
            src="macos/Runner/Resources/$tool"
        elif [ -f "$HOMEBREW_BIN/$tool" ]; then
            src="$HOMEBREW_BIN/$tool"
        elif command -v "$tool" >/dev/null 2>&1; then
            src=$(command -v "$tool")
        fi
        if [ -n "$src" ]; then
            chmod u+w "$MACOS_DIR/$tool" 2>/dev/null  # 先赋写权限，再删除，兼容只读文件
            rm -f "$MACOS_DIR/$tool"
            cp "$src" "$MACOS_DIR/$tool"
            chmod +x "$MACOS_DIR/$tool"
            # 修复工具对 dylib 的引用路径
            otool -L "$MACOS_DIR/$tool" 2>/dev/null | grep -E '(/opt/homebrew|/usr/local)' | awk '{print $1}' | while read old_path; do
                dep_name=$(basename "$old_path")
                install_name_tool -change "$old_path" "@executable_path/$dep_name" "$MACOS_DIR/$tool" 2>/dev/null
            done
            codesign --force --sign - "$MACOS_DIR/$tool"
            echo "  $tool OK"
        else
            echo "  [WARN] $tool not found, iOS install disabled"
            echo "  Fix: brew install libimobiledevice ideviceinstaller"
        fi
    done

    # 4. 对所有 dylib 重新签名（必须在修改路径之后）
    echo "--- 签名 iOS dylib ---"
    for dylib in $IOS_DYLIBS; do
        dylib=$(echo "$dylib" | tr -d ' ')
        [ -z "$dylib" ] && continue
        target="$MACOS_DIR/$dylib"
        [ -f "$target" ] || continue
        codesign --force --sign - "$target"
        echo "  signed: $dylib"
    done

    echo "\033[32;1m构建完成!\033[0m"
    echo "应用路径: $APP_PATH"
    echo "可直接双击运行，或拖到 /Applications 目录"
fi
