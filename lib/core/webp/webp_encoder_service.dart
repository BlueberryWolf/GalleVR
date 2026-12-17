import 'dart:io';
import 'dart:developer' as developer;
import 'package:path/path.dart' as path;
import 'package:flutter_image_compress/flutter_image_compress.dart';

import '../image/image_dimensions_reader.dart';
import 'cwebp_runner.dart';

class WebpEncoderService {
  static const int maxSizeKb = 150;
  static const int maxAttempts = 5;
  static final Map<String, String> _cachedBinPaths = {};

  Future<String> _getBinPath(String baseName) async {
    final cached = _cachedBinPaths[baseName];
    if (cached != null && await File(cached).exists()) {
      return cached;
    }

    final filename = Platform.isLinux ? baseName : '$baseName.exe';
    final platformDir = Platform.isLinux ? 'linux' : 'windows';
    final candidates = [
      path.join(
        path.dirname(Platform.resolvedExecutable),
        'data',
        'flutter_assets',
        'assets',
        'bin',
        platformDir,
        filename,
      ),
      path.join(Directory.current.path, 'assets', 'bin', platformDir, filename),
    ];

    for (final c in candidates) {
      if (await File(c).exists()) {
        _cachedBinPaths[baseName] = c;
        return c;
      }
    }

    throw Exception('$filename binary not found');
  }

  Future<String> encodePhoto(
    String inputPath,
    String outputBasePath, {
    required int quality,
    int? avifQuality,
    int? targetWidth,
    int? targetHeight,
    int? maxSizeBytes,
    int? originalWidth,
    int? originalHeight,
    String format = 'webp',
    UploadQuality preset = UploadQuality.balanced,
  }) async {
    if (Platform.isAndroid) {
      final webpPath = '$outputBasePath.webp';
      int currentQuality = switch (preset) {
        UploadQuality.fast => (quality - 5).clamp(50, 100),
        UploadQuality.balanced => quality,
        UploadQuality.best => (quality + 5).clamp(50, 100),
      };
      int attempts = 0;
      const maxAttempts = 5;

      int width = originalWidth ?? 0;
      int height = originalHeight ?? 0;

      if (width <= 0 || height <= 0) {
        final dims = await ImageDimensionsReader.readFromFile(inputPath);
        if (dims != null) {
          width = dims.width;
          height = dims.height;
        }
      }

      final int finalMinWidth = targetWidth ?? (width > 0 ? width : 1920);
      final int finalMinHeight = targetHeight ?? (height > 0 ? height : 1080);

      while (attempts < maxAttempts) {
        final result = await FlutterImageCompress.compressAndGetFile(
          inputPath,
          webpPath,
          quality: currentQuality,
          minWidth: finalMinWidth,
          minHeight: finalMinHeight,
          format: CompressFormat.webp,
        );

        if (result == null) {
          throw Exception('flutter_image_compress returned null');
        }

        final size = await File(webpPath).length();
        if (maxSizeBytes == null || size <= maxSizeBytes) {
          return webpPath;
        }

        currentQuality = (currentQuality - 10).clamp(50, 100);
        attempts++;

        if (currentQuality == 50 && attempts >= maxAttempts) {
          break;
        }
      }
      return webpPath;
    }

    if (format == 'avif') {
      final avifPath = '$outputBasePath.avif';
      try {
        final avifencPath = await _getBinPath('avifenc');
        final ok = await runAvifenc(
          avifencPath: avifencPath,
          inputPath: inputPath,
          outputPath: avifPath,
          quality: avifQuality ?? quality,
          targetWidth: targetWidth,
          targetHeight: targetHeight,
          maxSizeBytes: maxSizeBytes,
          preset: preset,
        );
        if (ok) return avifPath;
      } catch (e) {
        developer.log(
          'AVIF encode failed, falling back to WebP: $e',
          name: 'WebpEncoderService',
        );
      }
    }

    final webpPath = '$outputBasePath.webp';
    final cwebpPath = await _getBinPath('cwebp');
    await runCwebp(
      cwebpPath: cwebpPath,
      inputPath: inputPath,
      outputPath: webpPath,
      quality: quality,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      maxSizeBytes: maxSizeBytes,
      preset: preset,
    );
    return webpPath;
  }
}
