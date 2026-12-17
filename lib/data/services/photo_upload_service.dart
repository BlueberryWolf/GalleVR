import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:developer' as developer;
import 'package:flutter/services.dart';
import 'package:gallevr/data/models/verification_models.dart';
import 'package:path/path.dart' as path;

import '../models/config_model.dart';
import '../models/log_metadata.dart';
import '../models/photo_metadata.dart';
import '../repositories/photo_metadata_repository.dart';
import '../../core/audio/sound_service.dart';
import '../../core/utils/upload_client.dart';
import 'app_service_manager.dart';
import 'photo_event_service.dart';
import 'tos_service.dart';
import 'vrchat_service.dart';

class PhotoUploadService {
  static final _uploadLock = Semaphore(4);
  static final _client = UploadClient();
  static final _batch = UploadBatch();

  final VRChatService _vrchatService;
  final PhotoMetadataRepository _photoMetadataRepository;
  final SoundService _soundService;
  final TOSService _tosService;

  PhotoUploadService({
    VRChatService? vrchatService,
    PhotoMetadataRepository? photoMetadataRepository,
    SoundService? soundService,
    TOSService? tosService,
  }) : _vrchatService = vrchatService ?? VRChatService(),
       _photoMetadataRepository =
           photoMetadataRepository ?? PhotoMetadataRepository(),
       _soundService = soundService ?? AppServiceManager().soundService,
       _tosService = tosService ?? TOSService();

  Future<bool> uploadPhoto(
    String photoPath,
    ConfigModel config,
    LogMetadata? logMetadata, {
    PhotoMetadata? metadata,
    String? originalPath,
    bool deleteFileOnComplete = false,
    bool skipInitialSave = false,
  }) async {
    final filename = path.basename(photoPath);
    developer.log(
      'Starting upload for photo: $filename',
      name: 'PhotoUploadService',
    );

    _batch.begin();

    bool ok = false;
    String? uploadedUrl;

    try {
      PhotoMetadata photoMetadata =
          metadata ?? await _createPhotoMetadata(photoPath, logMetadata);

      final isResonitePhoto =
          photoMetadata.application == 'Resonite' ||
          (config.resonitePhotosDirectory.isNotEmpty &&
              path.isWithin(config.resonitePhotosDirectory, photoPath));

      if (isResonitePhoto && photoMetadata.application != 'Resonite') {
        photoMetadata = photoMetadata.copyWith(application: 'Resonite');
      }

      final auths = await Future.wait([
        _vrchatService.loadAuthData(),
        _vrchatService.loadAuthDataSecondary(),
      ]);
      final primaryAuth = auths[0];
      final secondaryAuth = auths[1];

      final uploadAuth = AuthData.pickForPlatform(
        isResonite: isResonitePhoto,
        primary: primaryAuth,
        secondary: secondaryAuth,
      );

      if (uploadAuth == null) {
        final error =
            'No authentication data found for ${isResonitePhoto ? "Resonite" : "VRChat"}. Please log in.';
        developer.log(error, name: 'PhotoUploadService');
        PhotoEventService().notifyError('upload', error, photoPath: photoPath);
        return false;
      }

      final checks = await Future.wait([
        _vrchatService.checkVerificationStatus(uploadAuth),
        _tosService.needsToAcceptTOS(),
      ]);
      if (!checks[0]) {
        final error =
            'Account ${uploadAuth.displayName} is not verified. Please verify your account in the Account tab';
        developer.log(error, name: 'PhotoUploadService');
        PhotoEventService().notifyError('upload', error, photoPath: photoPath);
        return false;
      }

      if (checks[1]) {
        final error =
            'You need to accept the Terms of Service before uploading photos.';
        developer.log(error, name: 'PhotoUploadService');
        PhotoEventService().notifyError('upload', error, photoPath: photoPath);
        return false;
      }

      final isResoniteAccount = uploadAuth.isResonite;

      if (isResonitePhoto) {
        final resoniteUserId = uploadAuth.userId;
        if (photoMetadata.takenById != null &&
            photoMetadata.takenById != resoniteUserId) {
          final error =
              'Photo taken by ${photoMetadata.takenById}, but logged in as $resoniteUserId. Skipping upload.';
          developer.log(error, name: 'PhotoUploadService');
          PhotoEventService().notifyError(
            'upload',
            error,
            photoPath: photoPath,
          );
          return false;
        }

        if (photoMetadata.cameraManufacturer == null ||
            photoMetadata.cameraManufacturer!.isEmpty) {
          final error =
              'Resonite screenshot detected (no CameraManufacturer metadata). Skipping upload.';
          developer.log(error, name: 'PhotoUploadService');
          PhotoEventService().notifyError(
            'upload',
            error,
            photoPath: photoPath,
          );
          return false;
        }
      }

      if (isResonitePhoto && !isResoniteAccount) {
        final error =
            'Resonite photos can only be uploaded to Resonite accounts';
        developer.log(error, name: 'PhotoUploadService');
        PhotoEventService().notifyError('upload', error, photoPath: photoPath);
        return false;
      }
      if (!isResonitePhoto && isResoniteAccount) {
        final error = 'VRChat photos cannot be uploaded to Resonite accounts';
        developer.log(error, name: 'PhotoUploadService');
        PhotoEventService().notifyError('upload', error, photoPath: photoPath);
        return false;
      }

      if (photoMetadata.application == 'VRChat') {
        photoMetadata = photoMetadata.copyWith(
          players: [
            Player(
              id: uploadAuth.userId,
              name: uploadAuth.displayName ?? uploadAuth.userId,
            ),
          ],
        );
      }

      if (!skipInitialSave) {
        final saveResult = await _photoMetadataRepository.savePhotoMetadata(
          photoMetadata,
        );
        developer.log(
          'Metadata saved locally: $saveResult for ${photoMetadata.filename}',
          name: 'PhotoUploadService',
        );
      }

      final file = File(photoPath);
      if (!await file.exists()) {
        final error = 'Photo file does not exist: $photoPath';
        developer.log(error, name: 'PhotoUploadService');
        PhotoEventService().notifyError('upload', error, photoPath: photoPath);
        return false;
      }

      final metadataJson = json.encode(photoMetadata.toJson());
      final metadataBase64 = base64.encode(utf8.encode(metadataJson));
      final auth = uploadAuth;

      final uploadType =
          path.extension(photoPath).toLowerCase() == '.avif' ? 'avif' : 'webp';
      final res = await _uploadLock.run(
        () => _client.upload(
          filePath: photoPath,
          userId: auth.userId,
          accessKey: auth.accessKey,
          metadataBase64: metadataBase64,
          type: uploadType,
        ),
      );

      if (res.statusCode == 200) {
        uploadedUrl = res.body;
        ok = await _handleUploadSuccess(
          uploadedUrl,
          photoMetadata,
          photoPath,
          originalPath,
        );
        return ok;
      } else {
        final error =
            'Upload failed with status ${res.statusCode}: ${res.body}';
        developer.log(error, name: 'PhotoUploadService');
        PhotoEventService().notifyError('upload', error, photoPath: photoPath);
        return false;
      }
    } catch (e) {
      final error = 'Error uploading photo: $e';
      developer.log(error, name: 'PhotoUploadService');
      PhotoEventService().notifyError('upload', error, photoPath: photoPath);
      return false;
    } finally {
      if (deleteFileOnComplete) {
        try {
          final file = File(photoPath);
          if (await file.exists()) {
            await file.delete();
            developer.log(
              'Deleted temporary file: $photoPath',
              name: 'PhotoUploadService',
            );
          }
        } catch (e) {
          developer.log(
            'Error deleting temporary file: $e',
            name: 'PhotoUploadService',
          );
        }
      }

      _batch.end(
        ok: ok,
        url: uploadedUrl,
        onChime:
            config.soundEnabled
                ? () => unawaited(_soundService.playUploadSound(config))
                : null,
        onCopy:
            config.autoCopyGalleryUrl
                ? (url) {
                  unawaited(
                    Clipboard.setData(ClipboardData(text: url)).then((_) {
                      developer.log(
                        'Copied gallery URL to clipboard: $url',
                        name: 'PhotoUploadService',
                      );
                      PhotoEventService().notifyError(
                        'info',
                        'Gallery URL copied to clipboard',
                        photoPath: originalPath ?? photoPath,
                      );
                    }),
                  );
                }
                : null,
        onIdle: () {
          final mgr = AppServiceManager();
          if (Platform.isWindows && mgr.windowsService.isHidden.value) {
            unawaited(mgr.windowsService.trimMemory());
          } else if (Platform.isLinux && mgr.linuxService.isHidden.value) {
            unawaited(mgr.linuxService.trimMemory());
          }
        },
      );
    }
  }

  Future<bool> _handleUploadSuccess(
    String galleryUrl,
    PhotoMetadata photoMetadata,
    String photoPath,
    String? originalPath,
  ) async {
    developer.log('Photo uploaded successfully', name: 'PhotoUploadService');
    PhotoEventService().notifyError(
      'success',
      'Photo uploaded successfully',
      photoPath: photoPath,
    );

    final updatedMetadata = photoMetadata.copyWith(galleryUrl: galleryUrl);

    final saveResult = await _photoMetadataRepository.savePhotoMetadata(
      updatedMetadata,
    );
    developer.log(
      'Updated metadata with gallery URL, save result: $saveResult',
      name: 'PhotoUploadService',
    );

    PhotoEventService().notifyPhotoUploaded(originalPath ?? photoPath);
    return true;
  }

  Future<PhotoMetadata> _createPhotoMetadata(
    String photoPath,
    LogMetadata? logMetadata,
  ) async {
    final file = File(photoPath);
    final stats = await file.stat();
    final creationTimeMs = stats.modified.millisecondsSinceEpoch;

    return PhotoMetadata(
      takenDate: creationTimeMs,
      filename: path.basename(photoPath),
      views: 0,
      world: logMetadata?.world,
      players: logMetadata?.players ?? [],
      localPath: photoPath,
    );
  }
}
