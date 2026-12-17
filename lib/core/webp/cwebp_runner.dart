import 'dart:io';
import 'dart:isolate';

import '../native/image_resizer.dart';

enum UploadQuality { fast, balanced, best }

UploadQuality parseUploadQuality(String? value) {
  switch (value) {
    case 'fast':
      return UploadQuality.fast;
    case 'best':
      return UploadQuality.best;
    default:
      return UploadQuality.balanced;
  }
}

class PhotoTier {
  final int maxDimension;
  final int webpQuality;
  final int avifQuality;
  final int maxSizeBytes;
  final int maxTierPixels;

  const PhotoTier({
    required this.maxDimension,
    required this.webpQuality,
    required this.avifQuality,
    required this.maxSizeBytes,
    required this.maxTierPixels,
  });
}

PhotoTier photoTierForBadges(List<String> badges) {
  final lower = badges.map((b) => b.toLowerCase()).toSet();
  if (lower.contains('mega_supporter') || lower.contains('mega supporter')) {
    return const PhotoTier(
      maxDimension: 7680,
      webpQuality: 95,
      avifQuality: 88,
      maxSizeBytes: 5242880,
      maxTierPixels: 33177600,
    );
  }
  if (lower.contains('super_supporter') || lower.contains('super supporter')) {
    return const PhotoTier(
      maxDimension: 3840,
      webpQuality: 92,
      avifQuality: 84,
      maxSizeBytes: 2621440,
      maxTierPixels: 8294400,
    );
  }
  if (lower.contains('supporter') || lower.contains('donator')) {
    return const PhotoTier(
      maxDimension: 2560,
      webpQuality: 90,
      avifQuality: 80,
      maxSizeBytes: 1048576,
      maxTierPixels: 3686400,
    );
  }
  return const PhotoTier(
    maxDimension: 1920,
    webpQuality: 85,
    avifQuality: 74,
    maxSizeBytes: 153600,
    maxTierPixels: 2073600,
  );
}

bool isValidVRChatAspectRatio(int width, int height) {
  const tolerance = 0.01;
  final ratio = width / height;
  const landscape = 16.0 / 9.0;
  const portrait = 9.0 / 16.0;
  return (ratio - landscape).abs() < tolerance ||
      (ratio - portrait).abs() < tolerance;
}

({
  int? targetWidth,
  int? targetHeight,
  int quality,
  int avifQuality,
  int maxSizeBytes,
})
computeWebpEncodePlan({
  required int width,
  required int height,
  required List<String> badges,
}) {
  final tier = photoTierForBadges(badges);

  int? targetWidth;
  int? targetHeight;
  if (width > tier.maxDimension || height > tier.maxDimension) {
    if (width >= height) {
      targetWidth = tier.maxDimension;
      targetHeight = (height * (tier.maxDimension / width)).round();
    } else {
      targetHeight = tier.maxDimension;
      targetWidth = (width * (tier.maxDimension / height)).round();
    }
  }

  final processedPixels = (targetWidth ?? width) * (targetHeight ?? height);
  final maxSizeBytes =
      (tier.maxSizeBytes * (processedPixels / tier.maxTierPixels))
          .round()
          .clamp(153600, tier.maxSizeBytes);

  return (
    targetWidth: targetWidth,
    targetHeight: targetHeight,
    quality: tier.webpQuality,
    avifQuality: tier.avifQuality,
    maxSizeBytes: maxSizeBytes,
  );
}

Future<void> runCwebp({
  required String cwebpPath,
  required String inputPath,
  required String outputPath,
  required int quality,
  int? targetWidth,
  int? targetHeight,
  int? maxSizeBytes,
  UploadQuality preset = UploadQuality.balanced,
}) async {
  final method = switch (preset) {
    UploadQuality.fast => '4',
    UploadQuality.balanced => '5',
    UploadQuality.best => '6',
  };
  final qualityFlags =
      preset == UploadQuality.fast
          ? const <String>[]
          : const ['-sharp_yuv', '-af'];
  final resizeArgs =
      targetWidth != null && targetHeight != null
          ? ['-resize', targetWidth.toString(), targetHeight.toString()]
          : const <String>[];

  final first = await Process.run(cwebpPath, [
    '-mt',
    '-m',
    method,
    ...qualityFlags,
    '-q',
    quality.toString(),
    ...resizeArgs,
    '-o',
    outputPath,
    inputPath,
  ]);
  if (first.exitCode != 0) {
    throw Exception('cwebp failed: ${first.stderr}');
  }

  if (maxSizeBytes == null || await File(outputPath).length() <= maxSizeBytes) {
    return;
  }

  // Hit the byte budget in one multi-pass run (wowie!!)
  final targetBytes = (maxSizeBytes * 0.97).round();
  final sized = await Process.run(cwebpPath, [
    '-mt',
    '-m',
    method,
    ...qualityFlags,
    '-size',
    targetBytes.toString(),
    '-pass',
    '6',
    ...resizeArgs,
    '-o',
    outputPath,
    inputPath,
  ]);
  if (sized.exitCode == 0 && await File(outputPath).length() <= maxSizeBytes) {
    return;
  }

  final fallback = await Process.run(cwebpPath, [
    '-mt',
    '-m',
    method,
    ...qualityFlags,
    '-q',
    '50',
    ...resizeArgs,
    '-o',
    outputPath,
    inputPath,
  ]);
  if (fallback.exitCode != 0) {
    throw Exception('cwebp failed: ${fallback.stderr}');
  }
}

Future<bool> runAvifenc({
  required String avifencPath,
  required String inputPath,
  required String outputPath,
  required int quality,
  int? targetWidth,
  int? targetHeight,
  int? maxSizeBytes,
  UploadQuality preset = UploadQuality.balanced,
}) async {
  String effectiveInput = inputPath;
  String? tempResizedPng;
  bool succeeded = false;

  try {
    if (targetWidth != null && targetHeight != null) {
      tempResizedPng = '$outputPath.resize.png';
      final w = targetWidth;
      final h = targetHeight;
      final dst = tempResizedPng;
      final resized = await Isolate.run(
        () => NativeImageResizer.resizeToPngSync(inputPath, dst, w, h),
      );
      if (!resized) return false;
      effectiveInput = tempResizedPng;
    }

    final (speed, depth, useSharpYuv) = switch (preset) {
      UploadQuality.fast => ('9', '8', false),
      UploadQuality.balanced => ('8', '10', true),
      UploadQuality.best => ('6', '10', true),
    };
    final jobs = (Platform.numberOfProcessors ~/ 2).clamp(2, 4).toString();
    final baseArgs = [
      '-y',
      '420',
      '-d',
      depth,
      '-s',
      speed,
      '-j',
      jobs,
      '--autotiling',
      '--ignore-exif',
      '--ignore-xmp',
      if (useSharpYuv) '--sharpyuv',
      '-a',
      'tune=iq',
      '-a',
      'enable-qm=1',
      '-a',
      'deltaq-mode=3',
    ];

    final first = await Process.run(avifencPath, [
      ...baseArgs,
      '-q',
      quality.toString(),
      effectiveInput,
      outputPath,
    ]);
    if (first.exitCode != 0) {
      throw Exception('avifenc failed: ${first.stderr}');
    }

    if (maxSizeBytes == null ||
        await File(outputPath).length() <= maxSizeBytes) {
      succeeded = true;
      return true;
    }

    final targetBytes = (maxSizeBytes * 0.96).round();
    final sized = await Process.run(avifencPath, [
      ...baseArgs,
      '--target-size',
      targetBytes.toString(),
      effectiveInput,
      outputPath,
    ]);
    if (sized.exitCode != 0) {
      throw Exception('avifenc failed: ${sized.stderr}');
    }
    if (await File(outputPath).length() <= maxSizeBytes) {
      succeeded = true;
      return true;
    }

    final fallback = await Process.run(avifencPath, [
      ...baseArgs,
      '-q',
      '50',
      effectiveInput,
      outputPath,
    ]);
    if (fallback.exitCode != 0) {
      throw Exception('avifenc failed: ${fallback.stderr}');
    }
    succeeded = File(outputPath).existsSync();
    return succeeded;
  } finally {
    if (!succeeded) {
      try {
        final out = File(outputPath);
        if (await out.exists()) await out.delete();
      } catch (_) {}
    }
    if (tempResizedPng != null) {
      try {
        final f = File(tempResizedPng);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}
