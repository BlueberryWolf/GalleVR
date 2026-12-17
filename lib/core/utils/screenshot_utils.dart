import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as path;

class ScreenshotUtils {
  static final RegExp vrchatScreenshotPattern = RegExp(
    r'^VRChat_\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}\.\d{3}_\d+x\d+\.png$',
    caseSensitive: false,
  );

  static const List<int> _pngIendTrailer = [
    0x00,
    0x00,
    0x00,
    0x00,
    0x49,
    0x45,
    0x4E,
    0x44,
    0xAE,
    0x42,
    0x60,
    0x82,
  ];

  static final RegExp vrchatFilenameBasePattern = RegExp(
    r'VRChat_\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}\.\d{3}(?:_\d+x\d+)?',
    caseSensitive: false,
  );

  static final RegExp vrchatTimestampPattern = RegExp(
    r'VRChat_\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}\.\d{3}',
  );

  static const _resoniteExtensions = {'.png', '.jpg', '.jpeg', '.webp'};

  static bool isVRChatScreenshot(String filePath) {
    final filename = path.basename(filePath);
    return vrchatScreenshotPattern.hasMatch(filename);
  }

  static bool isResonitePhoto(String filePath) {
    return _resoniteExtensions.contains(path.extension(filePath).toLowerCase());
  }

  static Future<String?> readVRChatPhotosDirectory(String logsDirectory) async {
    if (logsDirectory.isEmpty) return null;
    try {
      final configFile = File(path.join(logsDirectory, 'config.json'));
      if (!await configFile.exists()) return null;

      final decoded = json.decode(await configFile.readAsString());
      if (decoded is! Map<String, dynamic>) return null;

      final rawFolder = decoded['picture_output_folder'];
      if (rawFolder is! String || rawFolder.trim().isEmpty) return null;

      final resolved = _resolveVRChatConfigPath(
        rawFolder.trim(),
        logsDirectory,
      );
      if (resolved == null || resolved.isEmpty) return null;

      if (await Directory(resolved).exists()) {
        return resolved;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static String? _resolveVRChatConfigPath(
    String rawFolder,
    String logsDirectory,
  ) {
    if (Platform.isWindows) {
      return path.normalize(rawFolder);
    }
    if (rawFolder.startsWith('/')) {
      return path.normalize(rawFolder);
    }
    if (RegExp(r'^[zZ]:[/\\]').hasMatch(rawFolder)) {
      return path.normalize('/${rawFolder.substring(2).replaceAll(r'\', '/')}');
    }
    if (RegExp(r'^[cC]:[/\\]').hasMatch(rawFolder)) {
      final idx = logsDirectory.indexOf('/pfx/drive_c');
      if (idx != -1) {
        final driveC = logsDirectory.substring(0, idx + '/pfx/drive_c'.length);
        final rel = rawFolder.substring(3).replaceAll(r'\', '/');
        return path.normalize(path.join(driveC, rel));
      }
    }
    return null;
  }

  static String translatePlatformPath(
    String inputPath,
    String configPhotosDirectory,
  ) {
    if ((Platform.isLinux || Platform.isMacOS) && inputPath.contains(r'\')) {
      final photosDirName = path.basename(configPhotosDirectory);
      const pathSeparator = r'\';

      final vrchatFolderIndex = inputPath.toLowerCase().lastIndexOf(
        photosDirName.toLowerCase() + pathSeparator,
      );

      if (vrchatFolderIndex != -1) {
        final relativePath = inputPath.substring(
          vrchatFolderIndex + photosDirName.length + 1,
        );
        final platformRelativePath = relativePath.replaceAll(
          r'\',
          path.separator,
        );

        return path.join(configPhotosDirectory, platformRelativePath);
      }
    }
    return inputPath;
  }

  static String normalizePathKey(String filePath) {
    final normalized = path.normalize(filePath);
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static Future<bool> _hasPngIend(File file, int length) async {
    if (length < 24) return false;
    RandomAccessFile? raf;
    try {
      raf = await file.open(mode: FileMode.read);
      await raf.setPosition(length - 12);
      final tail = await raf.read(12);
      if (tail.length != 12) return false;
      for (int i = 0; i < 12; i++) {
        if (tail[i] != _pngIendTrailer[i]) return false;
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      await raf?.close();
    }
  }

  static Future<bool> _canOpenRead(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open(mode: FileMode.read);
      return true;
    } catch (_) {
      return false;
    } finally {
      await raf?.close();
    }
  }

  static Future<bool> waitForFileReady(
    File file, {
    int maxAttempts = 80,
    Duration interval = const Duration(milliseconds: 40),
  }) async {
    final isPng = file.path.toLowerCase().endsWith('.png');
    int lastSize = -1;
    int stableTicks = 0;
    for (int i = 0; i < maxAttempts; i++) {
      try {
        final stat = await file.stat();
        if (stat.type == FileSystemEntityType.file && stat.size > 0) {
          if (isPng) {
            if (await _hasPngIend(file, stat.size)) {
              return true;
            }
            if (stat.size == lastSize) {
              stableTicks++;
              if (stableTicks >= 10 && await _canOpenRead(file)) {
                return true;
              }
            } else {
              stableTicks = 0;
            }
          } else if (stat.size == lastSize && await _canOpenRead(file)) {
            return true;
          }
          lastSize = stat.size;
        }
      } catch (_) {}
      await Future.delayed(interval);
    }

    try {
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.file && stat.size > 0) {
        return true;
      }
    } catch (_) {}
    return false;
  }
}
