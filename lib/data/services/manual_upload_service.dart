import 'dart:developer' as developer;
import 'dart:io';
import 'package:path/path.dart' as path;

import '../models/config_model.dart';
import '../models/photo_metadata.dart';
import '../models/verification_models.dart';
import '../repositories/photo_metadata_repository.dart';
import 'photo_processor_service.dart';
import 'photo_upload_service.dart';
import 'vrchat_service.dart';

class ManualUploadService {
  final VRChatService _vrchatService;
  final PhotoMetadataRepository _photoMetadataRepository;
  final PhotoUploadService _photoUploadService;

  ManualUploadService({
    VRChatService? vrchatService,
    PhotoMetadataRepository? photoMetadataRepository,
    PhotoUploadService? photoUploadService,
  }) : _vrchatService = vrchatService ?? VRChatService(),
       _photoMetadataRepository =
           photoMetadataRepository ?? PhotoMetadataRepository(),
       _photoUploadService = photoUploadService ?? PhotoUploadService();

  Future<String?> uploadPhoto(
    String photoPath,
    ConfigModel config, {
    Function(String)? onStatusUpdate,
    Function(double)? onProgress,
  }) async {
    final result = await _upload(
      photoPath,
      config,
      markEdited: false,
      onStatusUpdate: onStatusUpdate,
      onProgress: onProgress,
    );
    return result.success ? result.metadata?.galleryUrl : null;
  }

  Future<({bool success, String? errorMessage, PhotoMetadata? metadata})>
  uploadEditedPhoto(String filePath, ConfigModel config) {
    return _upload(filePath, config, markEdited: true);
  }

  Future<({bool success, String? errorMessage, PhotoMetadata? metadata})>
  _upload(
    String photoPath,
    ConfigModel config, {
    required bool markEdited,
    Function(String)? onStatusUpdate,
    Function(double)? onProgress,
  }) async {
    final filename = path.basename(photoPath);
    developer.log(
      'Starting ${markEdited ? 'mass' : 'manual'} upload for photo: $filename',
      name: 'ManualUploadService',
    );

    try {
      if (markEdited && !await File(photoPath).exists()) {
        return (success: false, errorMessage: 'File not found', metadata: null);
      }

      onStatusUpdate?.call('Loading photo metadata...');
      onProgress?.call(0.1);

      var photoMetadata = await _photoMetadataRepository
          .getPhotoMetadataForFile(photoPath);

      if (markEdited) {
        if (photoMetadata == null || photoMetadata.world == null) {
          return (
            success: false,
            errorMessage: 'No world/player metadata found for this photo',
            metadata: null,
          );
        }
        photoMetadata = photoMetadata.copyWith(isEdited: true);
      } else if (photoMetadata == null) {
        throw Exception('No metadata found for this photo.');
      }

      final isResonitePhoto =
          photoMetadata.application == 'Resonite' ||
          (config.resonitePhotosDirectory.isNotEmpty &&
              path.isWithin(config.resonitePhotosDirectory, photoPath));

      final auths = await Future.wait([
        _vrchatService.loadAuthData(),
        _vrchatService.loadAuthDataSecondary(),
      ]);
      final uploadAuth = AuthData.pickForPlatform(
        isResonite: isResonitePhoto,
        primary: auths[0],
        secondary: auths[1],
      );

      if (uploadAuth == null) {
        final msg =
            'No authentication data found for ${isResonitePhoto ? "Resonite" : "VRChat"}. Please log in.';
        onStatusUpdate?.call('Upload failed: $msg');
        return (success: false, errorMessage: msg, metadata: null);
      }

      onStatusUpdate?.call('Processing and compressing photo...');
      onProgress?.call(0.4);

      final webpPath = await PhotoProcessorService().compressPhotoToWebP(
        photoPath,
        uploadAuth.badges,
        isResonite: isResonitePhoto,
        format: config.uploadFormat,
        qualityPreset: config.uploadQuality,
      );

      if (webpPath == null) {
        const msg = 'Failed to process photo to WebP format';
        onStatusUpdate?.call('Upload failed: $msg');
        return (success: false, errorMessage: msg, metadata: null);
      }

      onStatusUpdate?.call('Uploading photo...');
      onProgress?.call(0.7);

      final success = await _photoUploadService.uploadPhoto(
        webpPath,
        config,
        null,
        metadata: photoMetadata,
        originalPath: photoPath,
        deleteFileOnComplete: true,
      );

      if (success) {
        onStatusUpdate?.call('Upload complete!');
        onProgress?.call(1.0);
        final updated = await _photoMetadataRepository.getPhotoMetadataForFile(
          photoPath,
        );
        return (
          success: true,
          errorMessage: null,
          metadata: updated ?? photoMetadata,
        );
      }

      onStatusUpdate?.call('Upload failed');
      return (success: false, errorMessage: 'Upload failed', metadata: null);
    } catch (e) {
      developer.log(
        'Upload failed: $e',
        name: 'ManualUploadService',
        error: e,
      );
      onStatusUpdate?.call('Upload failed: $e');
      return (
        success: false,
        errorMessage: 'Unexpected error: $e',
        metadata: null,
      );
    }
  }
}
