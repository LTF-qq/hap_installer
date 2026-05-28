import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

void main() {
  runApp(const HapInstallerApp());
}

class HapInstallerApp extends StatelessWidget {
  const HapInstallerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'App 安装器',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const InstallerPage(),
    );
  }
}

class InstallerPage extends StatefulWidget {
  const InstallerPage({super.key});

  @override
  State<InstallerPage> createState() => _InstallerPageState();
}

/// 设备类型
enum DeviceType { harmony, android, ios }

/// 设备信息
class DeviceInfo {
  final String id;
  final String name;
  final DeviceType type;
  DeviceInfo({required this.id, required this.name, required this.type});
}

class _InstallerPageState extends State<InstallerPage> {
  String? _selectedPath;
  String _status = '';
  bool _installing = false;
  String _deviceInfo = '未检测';
  String? _hdcPath;
  String? _adbPath;
  String? _ideviceinstallerPath; // iOS: ideviceinstaller
  String? _ideviceIdPath; // iOS: idevice_id
  List<DeviceInfo> _devices = []; // 所有设备（鸿蒙 + Android + iOS）
  String? _selectedDevice; // 当前选中的设备 ID

  @override
  void initState() {
    super.initState();
    _initTools();
  }

  /// 获取 Homebrew 安装前缀（兼容 Apple Silicon /opt/homebrew 和 Intel /usr/local）
  Future<String> _getHomebrewPrefix() async {
    try {
      final result = await Process.run('brew', ['--prefix']);
      if (result.exitCode == 0) {
        final prefix = result.stdout.toString().trim();
        if (prefix.isNotEmpty) return prefix;
      }
    } catch (_) {}
    // 按优先级回退：Apple Silicon 优先
    for (final fallback in ['/opt/homebrew', '/usr/local']) {
      if (Directory(p.join(fallback, 'bin')).existsSync()) return fallback;
    }
    return '/opt/homebrew';
  }

  Future<void> _initTools() async {
    final exePath = Platform.resolvedExecutable;
    final exeDir = Directory(exePath).parent.path;

    // 初始化 hdc
    final bundledHdc = Platform.isWindows
        ? p.join(exeDir, 'hdc.exe')
        : p.join(exeDir, 'hdc');
    _hdcPath = File(bundledHdc).existsSync()
        ? bundledHdc
        : (Platform.isWindows ? 'hdc.exe' : 'hdc');

    // 初始化 adb
    final bundledAdb = Platform.isWindows
        ? p.join(exeDir, 'adb.exe')
        : p.join(exeDir, 'adb');
    _adbPath = File(bundledAdb).existsSync()
        ? bundledAdb
        : (Platform.isWindows ? 'adb.exe' : 'adb');

    // 初始化 iOS 工具（ideviceinstaller / idevice_id）
    // macOS 优先查找 bundle 内，其次动态获取 Homebrew 路径，兼容 Apple Silicon 和 Intel
    if (Platform.isWindows) {
      final bundledIdeviceInstaller = p.join(exeDir, 'ideviceinstaller.exe');
      _ideviceinstallerPath = File(bundledIdeviceInstaller).existsSync()
          ? bundledIdeviceInstaller
          : 'ideviceinstaller.exe';
      final bundledIdeviceId = p.join(exeDir, 'idevice_id.exe');
      _ideviceIdPath = File(bundledIdeviceId).existsSync()
          ? bundledIdeviceId
          : 'idevice_id.exe';
    } else {
      // 先查 bundle 内
      final bundledIdeviceInstaller = p.join(exeDir, 'ideviceinstaller');
      final bundledIdeviceId = p.join(exeDir, 'idevice_id');
      if (File(bundledIdeviceInstaller).existsSync()) {
        _ideviceinstallerPath = bundledIdeviceInstaller;
      }
      if (File(bundledIdeviceId).existsSync()) {
        _ideviceIdPath = bundledIdeviceId;
      }
      // bundle 内没有则从 Homebrew 路径查找
      if (_ideviceinstallerPath == null || _ideviceIdPath == null) {
        try {
          final brewPrefix = await _getHomebrewPrefix();
          final brewBin = p.join(brewPrefix, 'bin');
          if (_ideviceinstallerPath == null) {
            final brewPath = p.join(brewBin, 'ideviceinstaller');
            _ideviceinstallerPath = File(brewPath).existsSync()
                ? brewPath
                : 'ideviceinstaller';
          }
          if (_ideviceIdPath == null) {
            final brewPath = p.join(brewBin, 'idevice_id');
            _ideviceIdPath = File(brewPath).existsSync()
                ? brewPath
                : 'idevice_id';
          }
        } catch (_) {
          _ideviceinstallerPath ??= 'ideviceinstaller';
          _ideviceIdPath ??= 'idevice_id';
        }
      }
    }

    await _refreshDevices();
  }

  Future<void> _refreshDevices() async {
    final allDevices = <DeviceInfo>[];

    // 检测鸿蒙设备
    try {
      final result = await Process.run(_hdcPath!, ['list', 'targets']);
      if (result.exitCode == 0) {
        final output = result.stdout.toString().trim();
        if (output.isNotEmpty && output != '[Empty]') {
          final ids = output
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty && s != '[Empty]');
          for (final id in ids) {
            String name = id;
            try {
              final r = await Process.run(_hdcPath!, [
                '-t',
                id,
                'shell',
                'param',
                'get',
                'const.product.model',
              ]);
              if (r.exitCode == 0) {
                final model = r.stdout.toString().trim();
                if (model.isNotEmpty) name = model;
              }
            } catch (_) {}
            allDevices.add(
              DeviceInfo(id: 'hdc:$id', name: name, type: DeviceType.harmony),
            );
          }
        }
      }
    } catch (_) {}

    // 检测 Android 设备
    try {
      final result = await Process.run(_adbPath!, ['devices']);
      if (result.exitCode == 0) {
        final output = result.stdout.toString().trim();
        for (final line in output.split('\n')) {
          final parts = line.split('\t');
          if (parts.length == 2 && parts[1].trim() == 'device') {
            final id = parts[0].trim();
            String name = id;
            try {
              final r = await Process.run(_adbPath!, [
                '-s',
                id,
                'shell',
                'getprop',
                'ro.product.model',
              ]);
              if (r.exitCode == 0) {
                final model = r.stdout.toString().trim();
                if (model.isNotEmpty) name = model;
              }
            } catch (_) {}
            allDevices.add(
              DeviceInfo(id: 'adb:$id', name: name, type: DeviceType.android),
            );
          }
        }
      }
    } catch (_) {}

    // 检测 iOS 设备（需要 libimobiledevice 工具链）
    if (_ideviceIdPath != null) {
      try {
        final ideviceIdExe = _ideviceIdPath!;
        final toolExists = ideviceIdExe.contains(Platform.isWindows ? '\\' : '/')
            ? File(ideviceIdExe).existsSync()
            : true;
        if (toolExists) {
          final exeDir = Directory(Platform.resolvedExecutable).parent.path;
          final env = Map<String, String>.from(Platform.environment);

          if (Platform.isMacOS) {
            // macOS: 设置 DYLD_LIBRARY_PATH，确保 bundle 内工具能找到依赖的 dylib
            final existingDyld = env['DYLD_LIBRARY_PATH'] ?? '';
            env['DYLD_LIBRARY_PATH'] = existingDyld.isNotEmpty
                ? '$exeDir:$existingDyld'
                : exeDir;
          } else if (Platform.isWindows) {
            // Windows: 将 exe 目录加入 PATH，确保能找到依赖的 DLL
            final existingPath = env['PATH'] ?? '';
            env['PATH'] = existingPath.isNotEmpty
                ? '$exeDir;$existingPath'
                : exeDir;
          }

          final result =
              await _runIdeviceTool(
                ideviceIdExe,
                ['-l'],
                environment: env,
              );
          if (result.exitCode == 0) {
            final output = result.stdout.toString().trim();
            if (output.isNotEmpty) {
              for (final id
                  in output
                      .split('\n')
                      .map((s) => s.trim())
                      .where((s) => s.isNotEmpty)) {
                String name = id;
                try {
                  // 查找 ideviceinfo 工具
                  final infoExeName = Platform.isWindows
                      ? 'ideviceinfo.exe'
                      : 'ideviceinfo';
                  final bundledInfoExe = p.join(exeDir, infoExeName);
                  String infoExe = infoExeName;
                  if (File(bundledInfoExe).existsSync()) {
                    infoExe = bundledInfoExe;
                  } else if (Platform.isMacOS) {
                    final brewInfoExe = p.join(
                      '/opt/homebrew',
                      'bin',
                      'ideviceinfo',
                    );
                    infoExe = File(brewInfoExe).existsSync()
                        ? brewInfoExe
                        : 'ideviceinfo';
                  }
                  final nameResult =
                      await _runIdeviceTool(
                        infoExe,
                        ['-u', id, '-k', 'DeviceName'],
                        environment: env,
                      );
                  if (nameResult.exitCode == 0) {
                    final deviceName = nameResult.stdout.toString().trim();
                    if (deviceName.isNotEmpty) name = deviceName;
                  }
                } catch (_) {}
                allDevices.add(
                  DeviceInfo(id: 'ios:$id', name: name, type: DeviceType.ios),
                );
              }
            }
          }
        }
      } catch (_) {}
    }

    setState(() {
      _devices = allDevices;
      if (allDevices.isNotEmpty) {
        // 保持之前选中设备，或默认选第一个
        if (_selectedDevice == null ||
            !allDevices.any((d) => d.id == _selectedDevice)) {
          _selectedDevice = allDevices.first.id;
        }
        _updateDeviceInfo();
      } else {
        _deviceInfo = '未检测到设备';
        _selectedDevice = null;
      }
    });
  }

  void _updateDeviceInfo() {
    final total = _devices.length;
    final sel = _devices.where((d) => d.id == _selectedDevice).firstOrNull;
    if (sel == null) {
      _deviceInfo = '未检测到设备';
      return;
    }
    final selName = sel.name;
    final typeLabel = sel.type == DeviceType.harmony
        ? '鸿蒙'
        : sel.type == DeviceType.android
        ? 'Android'
        : 'iOS';
    _deviceInfo = total == 1
        ? '已连接: $selName ($typeLabel)'
        : '已连接 $total 台设备，已选: $selName ($typeLabel)';
  }

  Future<void> _pickFile() async {
    try {
      String? path;
      if (Platform.isMacOS) {
        final result = await Process.run('osascript', [
          '-e',
          'set f to choose file of type {"hap", "app", "apk", "ipa"} with prompt "选择 HAP / APP / APK / IPA 文件"',
          '-e',
          'return POSIX path of f',
        ]);
        if (result.exitCode == 0) {
          path = result.stdout.toString().trim();
        }
      } else if (Platform.isWindows) {
        final result = await Process.run('powershell', [
          '-NoProfile',
          '-STA',
          '-Command',
          'Add-Type -AssemblyName System.Windows.Forms; '
              '\$dlg = New-Object System.Windows.Forms.OpenFileDialog; '
              '\$dlg.Filter = "安装包 (*.hap;*.app;*.apk;*.ipa)|*.hap;*.app;*.apk;*.ipa"; '
              '\$dlg.Title = "选择安装包文件"; '
              'if (\$dlg.ShowDialog() -eq "OK") { \$dlg.FileName }',
        ]);
        if (result.exitCode == 0) {
          path = result.stdout.toString().trim();
        }
      }
      if (path != null && path.isNotEmpty) {
        setState(() {
          _selectedPath = path;
          _status = '';
        });
      }
    } catch (e) {
      // 用户取消或出错，忽略
    }
  }

  bool _isAppFile(String path) {
    return path.toLowerCase().endsWith('.app');
  }

  bool _isApkFile(String path) {
    return path.toLowerCase().endsWith('.apk');
  }

  bool _isIpaFile(String path) {
    return path.toLowerCase().endsWith('.ipa');
  }

  /// 从 .app 包中拆解出 .hap 文件
  Future<List<String>> _extractHapsFromApp(String appPath) async {
    final tempDir = Directory.systemTemp.createTempSync('hap_install_');

    if (Platform.isWindows) {
      // Windows 使用 .NET ZipFile 解压（不检查扩展名，支持 .app 文件）
      // PowerShell 单引号字符串中反斜杠无需转义，只需处理路径中的单引号
      final escapedAppPath = appPath.replaceAll("'", "''");
      final escapedDestPath = tempDir.path.replaceAll("'", "''");
      final psCommand =
          "Add-Type -AssemblyName System.IO.Compression.FileSystem; "
          "[System.IO.Compression.ZipFile]::ExtractToDirectory('$escapedAppPath', '$escapedDestPath')";
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        psCommand,
      ]);
      if (result.exitCode != 0) {
        throw Exception('解压 .app 失败: ${result.stderr}');
      }
    } else {
      // macOS/Linux 使用 unzip
      final result = await Process.run('unzip', [
        '-o',
        appPath,
        '*.hap',
        '-d',
        tempDir.path,
      ]);
      if (result.exitCode != 0) {
        throw Exception('解压 .app 失败: ${result.stderr}');
      }
    }

    final hapFiles = <String>[];
    await for (final entity in tempDir.list(recursive: true)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.hap')) {
        hapFiles.add(entity.path);
      }
    }

    if (hapFiles.isEmpty) {
      throw Exception('.app 包中未找到 .hap 文件');
    }
    return hapFiles;
  }

  /// 获取选中鸿蒙设备的原始 ID（去掉 hdc: 前缀）
  String? get _selectedHdcDeviceId {
    if (_selectedDevice != null && _selectedDevice!.startsWith('hdc:')) {
      return _selectedDevice!.substring(4);
    }
    return null;
  }

  /// 获取选中 Android 设备的原始 ID（去掉 adb: 前缀）
  String? get _selectedAdbDeviceId {
    if (_selectedDevice != null && _selectedDevice!.startsWith('adb:')) {
      return _selectedDevice!.substring(4);
    }
    return null;
  }

  /// 获取选中 iOS 设备的原始 ID（去掉 ios: 前缀）
  String? get _selectedIosDeviceId {
    if (_selectedDevice != null && _selectedDevice!.startsWith('ios:')) {
      return _selectedDevice!.substring(4);
    }
    return null;
  }

  Future<void> _install() async {
    if (_selectedPath == null) return;
    setState(() {
      _installing = true;
      _status = '正在安装...';
    });

    try {
      // APK 文件 -> 使用 adb 安装
      if (_isApkFile(_selectedPath!)) {
        await _installApk(_selectedPath!);
        return;
      }

      // IPA 文件 -> 使用 ideviceinstaller 安装
      if (_isIpaFile(_selectedPath!)) {
        await _installIpa(_selectedPath!);
        return;
      }

      // HAP / APP 文件 -> 使用 hdc 安装
      List<String> hapFiles;
      if (_isAppFile(_selectedPath!)) {
        _updateStatus('正在从 .app 包中提取 .hap 文件...');
        hapFiles = await _extractHapsFromApp(_selectedPath!);
        _updateStatus('提取到 ${hapFiles.length} 个 .hap 文件，开始安装...');
      } else {
        hapFiles = [_selectedPath!];
      }

      final results = <String>[];
      for (int i = 0; i < hapFiles.length; i++) {
        final hapName = p.basename(hapFiles[i]);
        _updateStatus('正在安装 (${i + 1}/${hapFiles.length}): $hapName');

        List<String> args;
        if (_devices.where((d) => d.type == DeviceType.harmony).length > 1 &&
            _selectedHdcDeviceId != null) {
          args = ['-t', _selectedHdcDeviceId!, 'install', hapFiles[i]];
        } else {
          args = ['install', hapFiles[i]];
        }
        final result = await Process.run(_hdcPath!, args);
        final output = result.stdout.toString().trim();
        final err = result.stderr.toString().trim();

        if (result.exitCode == 0 &&
            (output.contains('msg:install success') ||
                output.contains('msg:install bundle successfully'))) {
          results.add('$hapName: 安装成功');
        } else {
          final friendlyErr = _translateHdcError(output, err);
          results.add('$hapName: $friendlyErr');
        }
      }

      final allSuccess = results.every((r) => r.contains('安装成功'));
      setState(() {
        _status = allSuccess
            ? '全部安装成功!\n${results.join('\n')}'
            : '安装完成（部分失败）\n${results.join('\n')}';
      });
    } catch (e) {
      setState(() => _status = '安装出错: $e');
    } finally {
      setState(() => _installing = false);
    }
  }

  Future<void> _installApk(String apkPath) async {
    final apkName = p.basename(apkPath);
    _updateStatus('正在安装: $apkName');

    List<String> args;
    if (_selectedAdbDeviceId != null) {
      args = ['-s', _selectedAdbDeviceId!, 'install', '-r', apkPath];
    } else {
      args = ['install', '-r', apkPath];
    }
    final result = await Process.run(_adbPath!, args);
    final output = result.stdout.toString().trim();
    final err = result.stderr.toString().trim();

    if (result.exitCode == 0 && output.toLowerCase().contains('success')) {
      setState(() => _status = '$apkName: 安装成功');
    } else {
      // 将常见 adb 错误翻译为中文
      String friendlyErr = _translateAdbError(output, err);
      setState(() => _status = '$apkName: $friendlyErr');
    }
    setState(() => _installing = false);
  }

  Future<void> _installIpa(String ipaPath) async {
    final ipaName = p.basename(ipaPath);
    _updateStatus('正在安装: $ipaName');

    // Set library path for bundled tools to find dependencies
    final exeDir = Directory(Platform.resolvedExecutable).parent.path;
    final env = Map<String, String>.from(Platform.environment);
    if (Platform.isMacOS) {
      final existingDyld = env['DYLD_LIBRARY_PATH'] ?? '';
      env['DYLD_LIBRARY_PATH'] = existingDyld.isNotEmpty
          ? '$exeDir:$existingDyld'
          : exeDir;
    } else if (Platform.isWindows) {
      final existingPath = env['PATH'] ?? '';
      env['PATH'] = existingPath.isNotEmpty
          ? '$exeDir;$existingPath'
          : exeDir;
    }

    List<String> args;
    if (_selectedIosDeviceId != null) {
      args = ['-u', _selectedIosDeviceId!, '-i', ipaPath];
    } else {
      args = ['-i', ipaPath];
    }
    final result = await _runIdeviceTool(
      _ideviceinstallerPath!,
      args,
      environment: env,
      timeout: const Duration(minutes: 2),
    );
    final output = result.stdout.toString().trim();
    final err = result.stderr.toString().trim();

    if (result.exitCode == 0 &&
        (output.toLowerCase().contains('complete') ||
            output.toLowerCase().contains('success') ||
            output.toLowerCase().contains('installed'))) {
      setState(() => _status = '$ipaName: 安装成功');
    } else {
      final detail = err.isNotEmpty ? err : output;
      setState(() => _status = '$ipaName: 安装失败\n$detail');
    }
    setState(() => _installing = false);
  }

  void _updateStatus(String msg) {
    if (mounted) {
      setState(() => _status = msg);
    }
  }

  /// Run an idevice tool with UTF-8 encoding support on Windows.
  /// Run an idevice tool with correct encoding on Windows.
  /// On Windows, idevice tools output in the system code page (e.g. GBK on
  /// Chinese Windows), but Dart Process.run defaults to UTF-8 decoding.
  /// We use systemEncoding to properly decode the output.
  Future<ProcessResult> _runIdeviceTool(
    String exe,
    List<String> args, {
    Map<String, String>? environment,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (Platform.isWindows) {
      return Process.run(
        exe,
        args,
        environment: environment,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(
        timeout,
        onTimeout: () => ProcessResult(0, 1, '', 'timeout'),
      );
    } else {
      return Process.run(
        exe, args,
        runInShell: false,
        environment: environment,
      ).timeout(
        timeout,
        onTimeout: () => ProcessResult(0, 1, '', 'timeout'),
      );
    }
  }

  /// 将常见 hdc 安装错误翻译为中文提示
  String _translateHdcError(String output, String err) {
    final combined = '$output\n$err'.toLowerCase();
    if (combined.contains('version downgrade') ||
        combined.contains('code:9568263')) {
      return '安装失败: 要安装的版本比手机上已安装的版本更低，无法降级安装。请先卸载旧版本再安装。';
    }
    if (combined.contains('signature verification failed') ||
        combined.contains('code:9568241')) {
      return '安装失败: 应用签名验证失败，请使用已正确签名的安装包。';
    }
    if (combined.contains('no enough space') ||
        combined.contains('code:9568255')) {
      return '安装失败: 手机存储空间不足，请清理空间后重试。';
    }
    if (combined.contains('not compatible') ||
        combined.contains('code:9568252')) {
      return '安装失败: 安装包与设备系统版本不兼容。';
    }
    if (combined.contains('already installed') ||
        combined.contains('code:9568250')) {
      return '安装失败: 该应用已安装相同版本，无需重复安装。';
    }
    // 未匹配到已知错误，保留原始信息
    final detail = err.isNotEmpty ? err : output;
    return '安装失败: $detail';
  }

  /// 将常见 adb 安装错误翻译为中文提示
  String _translateAdbError(String output, String err) {
    final combined = '$output\n$err'.toLowerCase();
    if (combined.contains('version_downgrade') ||
        combined.contains('install_failed_downgrade')) {
      return '安装失败: 要安装的版本比手机上已安装的版本更低，无法降级安装。请先卸载旧版本再安装。';
    }
    if (combined.contains('install_failed_insufficient_storage')) {
      return '安装失败: 手机存储空间不足，请清理空间后重试。';
    }
    if (combined.contains('install_failed_duplicate_package')) {
      return '安装失败: 已存在相同包名的应用。';
    }
    if (combined.contains('install_failed_no_shared_user')) {
      return '安装失败: 应用与已安装版本的用户共享设置不一致。';
    }
    if (combined.contains('install_failed_test_only')) {
      return '安装失败: 该 APK 为测试版本，无法安装到非测试设备。';
    }
    if (combined.contains('install_failed_verification')) {
      return '安装失败: APK 验证失败，可能包文件损坏。';
    }
    // 未匹配到已知错误码，优先取 stderr（adb 错误信息在 stderr）
    final detail = err.isNotEmpty ? err : output;
    return '安装失败: $detail';
  }

  String _fileName(String? path) {
    if (path == null) return '';
    return p.basename(path);
  }

  Color _statusColor() {
    if (_status.contains('成功') && !_status.contains('部分失败'))
      return Colors.green;
    if (_status.contains('失败') || _status.contains('出错')) return Colors.red;
    return Colors.blue;
  }

  @override
  Widget build(BuildContext context) {
    final fileLabel = _selectedPath != null
        ? _fileName(_selectedPath!)
        : '点击选择安装包';
    final isApp = _selectedPath != null && _isAppFile(_selectedPath!);
    final isApk = _selectedPath != null && _isApkFile(_selectedPath!);
    final isIpa = _selectedPath != null && _isIpaFile(_selectedPath!);

    return Scaffold(
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.phone_android, size: 64, color: Colors.blue),
              const SizedBox(height: 16),
              const Text(
                'App 安装器',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                '将安装包装到鸿蒙 / Android / iOS 手机',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 32),
              // 设备状态
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          _devices.isNotEmpty
                              ? Icons.check_circle
                              : Icons.info_outline,
                          color: _devices.isNotEmpty
                              ? Colors.green
                              : Colors.orange,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _deviceInfo,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        TextButton(
                          onPressed: _refreshDevices,
                          child: const Text('刷新'),
                        ),
                      ],
                    ),
                    // 多设备时显示选择器
                    if (_devices.length > 1) ...[
                      const SizedBox(height: 8),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      const Text(
                        '选择目标设备:',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      ..._devices.map((d) {
                        final typeLabel = d.type == DeviceType.harmony
                            ? '鸿蒙'
                            : d.type == DeviceType.android
                            ? 'Android'
                            : 'iOS';
                        final display = d.id == d.name
                            ? '$d.name ($typeLabel)'
                            : '${d.name} ($typeLabel)';
                        return RadioListTile<String>(
                          title: Text(
                            display,
                            style: const TextStyle(fontSize: 13),
                          ),
                          value: d.id,
                          groupValue: _selectedDevice,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          onChanged: (v) {
                            setState(() {
                              _selectedDevice = v;
                              _updateDeviceInfo();
                            });
                          },
                        );
                      }),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 文件选择
              SizedBox(
                width: double.infinity,
                height: 120,
                child: OutlinedButton(
                  onPressed: _pickFile,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: _selectedPath != null
                          ? Colors.green
                          : Colors.grey.shade400,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isApp
                            ? Icons.archive
                            : isApk
                            ? Icons.android
                            : isIpa
                            ? Icons.phone_iphone
                            : Icons.folder_open,
                        size: 36,
                        color: _selectedPath != null
                            ? Colors.green
                            : Colors.grey,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        fileLabel,
                        style: TextStyle(
                          fontSize: 16,
                          color: _selectedPath != null
                              ? Colors.green
                              : Colors.grey,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isApp)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '(.app 是商店上传包，将自动拆解为 .hap 安装)',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.orange.shade700,
                            ),
                          ),
                        ),
                      if (isApk)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'APK 将通过 adb 安装到 Android 设备',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.blue.shade700,
                            ),
                          ),
                        ),
                      if (isIpa)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'IPA 将通过 ideviceinstaller 安装到 iOS 设备',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.purple.shade700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              // 安装按钮
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _selectedPath != null && !_installing
                      ? _install
                      : null,
                  child: _installing
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : const Text('安装到手机', style: TextStyle(fontSize: 18)),
                ),
              ),
              // 状态
              if (_status.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _statusColor().withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _status,
                    style: TextStyle(fontSize: 13, color: _statusColor()),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              const Text(
                '使用说明：\n'
                '1. 用 USB 连接手机到电脑\n'
                '2. 鸿蒙/Android：开启开发者模式和 USB 调试\n'
                '   iOS：点击"信任此电脑"，并安装 Apple 驱动\n'
                '3. .hap → 鸿蒙，.apk → Android，.ipa → iOS\n'
                '4. .app 包将自动拆解为 .hap 安装',
                style: TextStyle(fontSize: 12, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
