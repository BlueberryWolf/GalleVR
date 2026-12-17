import 'dart:async';
import 'dart:io';
import 'dart:developer' as developer;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../../core/image/image_dimensions_reader.dart';
import '../../core/utils/upload_client.dart';
import '../../core/webp/cwebp_runner.dart';
import '../../core/webp/webp_encoder_service.dart';
import '../models/config_model.dart';
import '../models/log_metadata.dart';
import '../models/photo_metadata.dart';
import '../models/verification_models.dart';
import '../repositories/photo_metadata_repository.dart';
import 'photo_event_service.dart';
import 'photo_upload_service.dart';
import 'vrchat_service.dart';
import 'vrcx_metadata_service.dart';

class PhotoProcessorService {
  static final _compressLock = Semaphore(2);

  final PhotoUploadService _photoUploadService;
  final PhotoMetadataRepository _photoMetadataRepository;
  final WebpEncoderService _webpEncoderService;
  final VRChatService _vrchatService;

  PhotoProcessorService({
    PhotoUploadService? photoUploadService,
    PhotoMetadataRepository? photoMetadataRepository,
    WebpEncoderService? webpEncoderService,
    VRChatService? vrchatService,
  }) : _photoUploadService = photoUploadService ?? PhotoUploadService(),
       _photoMetadataRepository =
           photoMetadataRepository ?? PhotoMetadataRepository(),
       _webpEncoderService = webpEncoderService ?? WebpEncoderService(),
       _vrchatService = vrchatService ?? VRChatService();

  Future<String?> processPhoto(
    String sourcePath,
    ConfigModel config,
    LogMetadata? metadata,
  ) async {
    final filename = path.basename(sourcePath);
    developer.log(
      'Starting to process photo: $filename',
      name: 'PhotoProcessorService',
    );
    try {
      final file = File(sourcePath);
      if (!await file.exists()) {
        final error = 'Source file does not exist: $sourcePath';
        developer.log(error, name: 'PhotoProcessorService');
        PhotoEventService().notifyError('processing', error);
        return null;
      }

      final authData = await _vrchatService.loadAuthData();
      final secondaryAuth = await _vrchatService.loadAuthDataSecondary();

      final parsedMetadata = await VrcxMetadataService().extractVrcxMetadata(
        sourcePath,
      );
      final bool isResonite =
          (parsedMetadata?.application == 'Resonite') ||
          (config.resonitePhotosDirectory.isNotEmpty &&
              path.isWithin(config.resonitePhotosDirectory, sourcePath));

      final uploadAuth = AuthData.pickForPlatform(
        isResonite: isResonite,
        primary: authData,
        secondary: secondaryAuth,
      );

      final badges =
          uploadAuth?.badges.map((b) => b.toLowerCase()).toList() ?? [];

      final webpPath = await compressPhotoToWebP(
        sourcePath,
        badges,
        isResonite: isResonite,
        format: config.uploadFormat,
        qualityPreset: config.uploadQuality,
      );

      if (webpPath == null) {
        return null;
      }

      final sourceStats = await file.stat();
      final creationTimeMs = sourceStats.modified.millisecondsSinceEpoch;

      final photoMetadata = PhotoMetadata(
        takenDate: creationTimeMs,
        filename: filename,
        views: 0,
        world: parsedMetadata?.world ?? metadata?.world,
        players: parsedMetadata?.players ?? metadata?.players ?? [],
        localPath: sourcePath,
        application: isResonite ? 'Resonite' : parsedMetadata?.application,
        takenGlobalPosition: parsedMetadata?.takenGlobalPosition,
        takenGlobalRotation: parsedMetadata?.takenGlobalRotation,
        takenGlobalScale: parsedMetadata?.takenGlobalScale,
        cameraFov: parsedMetadata?.cameraFov,
        cameraManufacturer: parsedMetadata?.cameraManufacturer,
        takenById: parsedMetadata?.takenById,
        isNonVrcx:
            isResonite
                ? false
                : (parsedMetadata?.isNonVrcx ??
                    (parsedMetadata?.world == null && metadata?.world == null)),
      );

      final saveResult = await _photoMetadataRepository.savePhotoMetadata(
        photoMetadata,
      );
      developer.log(
        'Metadata saved: $saveResult for ${photoMetadata.filename}',
        name: 'PhotoProcessorService',
      );

      String metadataDetails = 'Metadata saved locally';
      if (photoMetadata.world != null) {
        metadataDetails +=
            ' (World: ${photoMetadata.world!.name}, Players: ${photoMetadata.players.length})';
      }
      PhotoEventService().notifyError(
        'info',
        metadataDetails,
        photoPath: sourcePath,
      );

      if (config.uploadEnabled) {
        developer.log(
          'Starting asynchronous upload for photo: ${path.basename(webpPath)}',
          name: 'PhotoProcessorService',
        );
        PhotoEventService().notifyError(
          'info',
          'Starting upload process...',
          photoPath: sourcePath,
        );

        unawaited(
          _photoUploadService
              .uploadPhoto(
                webpPath,
                config,
                metadata,
                metadata: photoMetadata,
                originalPath: sourcePath,
                deleteFileOnComplete: true,
                skipInitialSave: true,
              )
              .catchError((Object e) {
                developer.log(
                  'Unhandled error in background photo upload: $e',
                  name: 'PhotoProcessorService',
                );
                return false;
              }),
        );
      } else {
        PhotoEventService().notifyError(
          'success',
          'Photo processing completed successfully',
          photoPath: sourcePath,
        );

        try {
          final webpFile = File(webpPath);
          if (await webpFile.exists()) {
            await webpFile.delete();
            developer.log(
              'Deleted temporary WebP file: $webpPath',
              name: 'PhotoProcessorService',
            );
          }
        } catch (e) {
          developer.log(
            'Error deleting temporary WebP file: $e',
            name: 'PhotoProcessorService',
          );
        }
      }

      return sourcePath;
    } catch (e) {
      final error = 'Unexpected error processing photo: $e';
      developer.log(error, name: 'PhotoProcessorService');
      PhotoEventService().notifyError(
        'processing',
        error,
        photoPath: sourcePath,
      );
      return null;
    }
  }

  Future<String?> compressPhotoToWebP(
    String sourcePath,
    List<String> badges, {
    required bool isResonite,
    String format = 'webp',
    String qualityPreset = 'balanced',
  }) async {
    final filename = path.basename(sourcePath);
    try {
      final tempDir = await getTemporaryDirectory();
      final outputDir = Directory(
        path.join(
          tempDir.path,
          'GalleVR-Temp',
          DateTime.now().toIso8601String().split('T')[0],
        ),
      );

      if (!await outputDir.exists()) {
        developer.log(
          'Creating output directory: ${outputDir.path}',
          name: 'PhotoProcessorService',
        );
        await outputDir.create(recursive: true);
      }

      final fileName = path.basenameWithoutExtension(sourcePath);
      final outputBasePath = path.join(outputDir.path, fileName);

      int width = 0;
      int height = 0;

      try {
        final dims = await ImageDimensionsReader.readFromFile(sourcePath);
        if (dims != null) {
          width = dims.width;
          height = dims.height;
        }
      } catch (e) {
        developer.log(
          'Failed to parse image dimensions: $e',
          name: 'PhotoProcessorService',
        );
      }

      if (width <= 0 || height <= 0) {
        final error =
            'Failed to determine image dimensions from header: $filename';
        developer.log(error, name: 'PhotoProcessorService');
        PhotoEventService().notifyError(
          'processing',
          error,
          photoPath: sourcePath,
        );
        return null;
      }

      if (!isResonite && !isValidVRChatAspectRatio(width, height)) {
        final ratio = (width / height).toStringAsFixed(2);
        final error = 'Invalid aspect ratio: $ratio (expected 16:9 or 9:16)';
        developer.log(error, name: 'PhotoProcessorService');
        PhotoEventService().notifyError(
          'processing',
          error,
          photoPath: sourcePath,
        );
        return null;
      }

      final plan = computeWebpEncodePlan(
        width: width,
        height: height,
        badges: badges,
      );

      if (Platform.isWindows || Platform.isLinux || Platform.isAndroid) {
        final encodedPath = await _compressLock.run(
          () => _webpEncoderService.encodePhoto(
            sourcePath,
            outputBasePath,
            quality: plan.quality,
            avifQuality: plan.avifQuality,
            targetWidth: plan.targetWidth,
            targetHeight: plan.targetHeight,
            maxSizeBytes: plan.maxSizeBytes,
            originalWidth: width,
            originalHeight: height,
            format: format,
            preset: parseUploadQuality(qualityPreset),
          ),
        );
        return encodedPath;
      } else {
        developer.log(
          'Unsupported platform for image encoding: ${Platform.operatingSystem}',
          name: 'PhotoProcessorService',
        );
        return null;
      }
    } catch (e) {
      developer.log(
        'Error in compressPhotoToWebP: $e',
        name: 'PhotoProcessorService',
      );
      PhotoEventService().notifyError(
        'processing',
        'Error compressing photo: $e',
        photoPath: sourcePath,
      );
      return null;
    }
  }
}
