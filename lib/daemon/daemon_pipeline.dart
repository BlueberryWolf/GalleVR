import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;

import '../core/image/image_dimensions_reader.dart';
import '../core/metadata/vrcx_metadata_extractor.dart';
import '../core/utils/photo_dir_watcher.dart';
import '../core/utils/screenshot_utils.dart';
import '../core/utils/upload_client.dart';
import '../core/webp/cwebp_runner.dart';
import '../data/models/config_model.dart';
import '../data/models/log_metadata.dart';
import '../data/models/photo_metadata.dart';
import '../data/models/verification_models.dart';
import '../data/services/log_parser_service.dart';
import 'daemon_paths.dart';
import 'daemon_platform.dart';
import 'daemon_storage.dart';

class DaemonPipeline {
  static const String _verifyStatusEndpoint =
      'https://api.gallevr.app/vrchat/verify/status';
  static const String _authMeEndpoint =
      'https://api.gallevr.app/vrchat/auth/me';
  static const String _tosStatusEndpoint =
      'https://api.gallevr.app/vrchat/tos/status';

  final DaemonStorage _storage;
  final DaemonPlatform _platform;
  final void Function(String event, Map<String, dynamic> payload) _emitEvent;
  final LogParserService _logParser = LogParserService();

  ConfigModel? _config;
  final List<PhotoDirWatcher> _vrcWatchers = [];
  final List<StreamSubscription<String>> _vrcSubs = [];
  PhotoDirWatcher? _resoniteWatcher;
  StreamSubscription<String>? _resoniteSub;

  final Set<String> _handledPhotos = {};
  final Set<String> _pendingPaths = {};
  final List<Map<String, dynamic>> _eventHistory = [];

  final _compressLock = Semaphore(2);
  final _uploadLock = Semaphore(4);
  final _client = UploadClient();
  final _batch = UploadBatch();

  bool _isWatching = false;
  final Map<String, DateTime> _verifiedCache = {};
  final Map<String, DateTime> _tosAcceptedCache = {};
  final Map<String, Future<bool>> _inFlightVerify = {};
  final Map<String, Future<bool>> _inFlightTos = {};

  DaemonPipeline({
    required DaemonStorage storage,
    required DaemonPlatform platform,
    required void Function(String event, Map<String, dynamic> payload) emitEvent,
  }) : _storage = storage,
       _platform = platform,
       _emitEvent = emitEvent;

  bool get isWatching => _isWatching;
  ConfigModel? get config => _config;
  List<Map<String, dynamic>> get history => List.unmodifiable(_eventHistory);

  void _recordEvent(String type, String message, {String? photoPath}) {
    final entry = <String, dynamic>{
      'type': type,
      'message': message,
      if (photoPath != null) 'photoPath': photoPath,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
    _eventHistory.insert(0, entry);
    if (_eventHistory.length > 100) {
      _eventHistory.removeLast();
    }
    _emitEvent('photoEvent', entry);
  }

  Future<void> reloadConfig() async {
    _verifiedCache.clear();
    _tosAcceptedCache.clear();
    final nextConfig = await _storage.loadConfig();
    final prev = _config;
    _config = nextConfig;

    final dirsChanged =
        prev == null ||
        prev.photosDirectory != nextConfig.photosDirectory ||
        prev.logsDirectory != nextConfig.logsDirectory ||
        prev.resonitePhotosDirectory != nextConfig.resonitePhotosDirectory;

    if (dirsChanged || !_isWatching) {
      await stopWatching();
      await startWatching(nextConfig);
    }

    _platform.trimMemory();
  }

  Future<void> startWatching(ConfigModel config) async {
    _config = config;
    await stopWatching();

    var startedAny = false;

    if (config.resonitePhotosDirectory.isNotEmpty) {
      try {
        _resoniteWatcher = PhotoDirWatcher(
          config.resonitePhotosDirectory,
          matchesFile: ScreenshotUtils.isResonitePhoto,
        );
        await _resoniteWatcher!.startWatching();
        _resoniteSub = _resoniteWatcher!.photoStream.listen(
          (photoPath) => _handleResonitePhoto(photoPath),
        );
        startedAny = true;
      } catch (e) {
        _recordEvent('watcher', 'Failed to start Resonite watcher: $e');
      }
    }

    final vrcDirs = <String>[];
    final seenDirs = <String>{};
    void addVrcDir(String? dir) {
      if (dir == null || dir.isEmpty) return;
      final key = ScreenshotUtils.normalizePathKey(dir);
      if (seenDirs.add(key)) vrcDirs.add(dir);
    }

    addVrcDir(config.photosDirectory);
    addVrcDir(
      await ScreenshotUtils.readVRChatPhotosDirectory(config.logsDirectory),
    );

    for (final dirPath in vrcDirs) {
      final dir = Directory(dirPath);
      if (!await dir.exists()) continue;
      try {
        final watcher = PhotoDirWatcher(
          dirPath,
          matchesFile: ScreenshotUtils.isVRChatScreenshot,
        );
        await watcher.startWatching();
        final sub = watcher.photoStream.listen(
          (photoPath) => unawaited(_handleVRChatPhoto(photoPath)),
          onError: (e) => _recordEvent('watcher', 'Photos watcher error: $e'),
        );
        _vrcWatchers.add(watcher);
        _vrcSubs.add(sub);
        startedAny = true;
      } catch (e) {
        _recordEvent('watcher', 'Failed to start VRChat photos watcher: $e');
      }
    }

    _isWatching = startedAny;
    _emitEvent('watcherState', {'watching': _isWatching});
  }

  Future<void> stopWatching() async {
    await _resoniteSub?.cancel();
    _resoniteSub = null;
    await _resoniteWatcher?.stopWatching();
    _resoniteWatcher?.dispose();
    _resoniteWatcher = null;

    for (final sub in _vrcSubs) {
      await sub.cancel();
    }
    _vrcSubs.clear();
    for (final watcher in _vrcWatchers) {
      await watcher.stopWatching();
      watcher.dispose();
    }
    _vrcWatchers.clear();

    if (_isWatching) {
      _isWatching = false;
      _emitEvent('watcherState', {'watching': false});
    }
  }

  Future<void> _handleResonitePhoto(String photoPath) async {
    final key = ScreenshotUtils.normalizePathKey(photoPath);
    if (_handledPhotos.contains(key) || !_pendingPaths.add(key)) {
      return;
    }
    try {
      final file = File(photoPath);
      if (!await ScreenshotUtils.waitForFileReady(file)) return;
      _rememberHandled(key);
    } finally {
      _pendingPaths.remove(key);
    }

    await _processPhoto(photoPath, isResoniteHint: true);
  }

  Future<void> _handleVRChatPhoto(String screenshotPath) async {
    final config = _config;
    if (config == null) return;

    final resolvedPath = ScreenshotUtils.translatePlatformPath(
      screenshotPath,
      config.photosDirectory,
    );
    if (!ScreenshotUtils.isVRChatScreenshot(resolvedPath)) return;

    final key = ScreenshotUtils.normalizePathKey(resolvedPath);
    if (_handledPhotos.contains(key) || !_pendingPaths.add(key)) {
      return;
    }

    try {
      final file = File(resolvedPath);
      if (!await ScreenshotUtils.waitForFileReady(file)) return;
      _rememberHandled(key);
    } finally {
      _pendingPaths.remove(key);
    }

    await _processPhoto(resolvedPath, isResoniteHint: false);
  }

  void _rememberHandled(String key) {
    if (_handledPhotos.length >= 500) {
      _handledPhotos.remove(_handledPhotos.first);
    }
    _handledPhotos.add(key);
  }

  void _trimWhenIdle() {
    unawaited(_storage.shrinkMemory().then((_) => _platform.trimMemory()));
  }

  Future<void> _processPhoto(
    String sourcePath, {
    required bool isResoniteHint,
  }) async {
    final config = _config;
    if (config == null) return;

    _batch.begin();
    bool uploading = false;

    try {
      final file = File(sourcePath);
      if (!await file.exists()) return;

      final auths = await _storage.loadAuthPair();
      final primaryAuth = auths.primary;
      final secondaryAuth = auths.secondary;

      final authParams =
          primaryAuth != null
              ? {
                'userId': primaryAuth.userId,
                'displayName': primaryAuth.displayName,
              }
              : null;

      final parsedMetadata = extractVrcxMetadataSync({
        'imagePath': sourcePath,
        'authParams': authParams,
      });

      final bool isResonite =
          isResoniteHint ||
          parsedMetadata?.application == 'Resonite' ||
          (config.resonitePhotosDirectory.isNotEmpty &&
              path.isWithin(config.resonitePhotosDirectory, sourcePath));

      final LogMetadata? logMetadata =
          isResonite ? null : await _logParser.getLatestLogMetadata(config);

      final uploadAuth = AuthData.pickForPlatform(
        isResonite: isResonite,
        primary: primaryAuth,
        secondary: secondaryAuth,
      );

      final badges =
          uploadAuth?.badges.map((b) => b.toLowerCase()).toList() ?? const [];

      final webpPath = await _compressLock.run(
        () => _compressToWebP(
          sourcePath,
          badges,
          isResonite: isResonite,
          config: config,
        ),
      );
      if (webpPath == null) return;

      final stats = await file.stat();
      final filename = path.basename(sourcePath);
      var photoMetadata = PhotoMetadata(
        takenDate: stats.modified.millisecondsSinceEpoch,
        filename: filename,
        views: 0,
        world: parsedMetadata?.world ?? logMetadata?.world,
        players: parsedMetadata?.players ?? logMetadata?.players ?? const [],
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
                    (parsedMetadata?.world == null &&
                        logMetadata?.world == null)),
      );

      if (photoMetadata.application == 'VRChat' && uploadAuth != null) {
        photoMetadata = photoMetadata.copyWith(
          players: [
            Player(
              id: uploadAuth.userId,
              name: uploadAuth.displayName ?? uploadAuth.userId,
            ),
          ],
        );
      }

      await _storage.savePhotoMetadata(photoMetadata, primaryAuth: primaryAuth);

      var metadataDetails = 'Metadata saved locally';
      if (photoMetadata.world != null) {
        metadataDetails +=
            ' (World: ${photoMetadata.world!.name}, Players: ${photoMetadata.players.length})';
      }
      _recordEvent('info', metadataDetails, photoPath: sourcePath);
      _emitEvent('photoAdded', {'path': sourcePath});

      if (config.uploadEnabled) {
        _recordEvent('info', 'Starting upload process...', photoPath: sourcePath);
        uploading = true;
        unawaited(
          _uploadLock.run(
            () => _uploadPhoto(
              webpPath: webpPath,
              originalPath: sourcePath,
              photoMetadata: photoMetadata,
              config: config,
              isResonite: isResonite,
              uploadAuth: uploadAuth,
              primaryAuth: primaryAuth,
              secondaryAuth: secondaryAuth,
            ),
          ),
        );
      } else {
        _recordEvent(
          'success',
          'Photo processing completed successfully',
          photoPath: sourcePath,
        );
        await _tryDelete(webpPath);
      }
    } catch (e) {
      _recordEvent(
        'processing',
        'Unexpected error processing photo: $e',
        photoPath: sourcePath,
      );
    } finally {
      if (!uploading) {
        _batch.end(onIdle: _trimWhenIdle);
      }
    }
  }

  Future<String?> _compressToWebP(
    String sourcePath,
    List<String> badges, {
    required bool isResonite,
    required ConfigModel config,
  }) async {
    final dims = await ImageDimensionsReader.readFromFile(sourcePath);
    if (dims == null || dims.width <= 0 || dims.height <= 0) {
      _recordEvent(
        'processing',
        'Failed to determine image dimensions: ${path.basename(sourcePath)}',
        photoPath: sourcePath,
      );
      return null;
    }

    if (!isResonite && !isValidVRChatAspectRatio(dims.width, dims.height)) {
      final ratio = (dims.width / dims.height).toStringAsFixed(2);
      _recordEvent(
        'processing',
        'Invalid aspect ratio: $ratio (expected 16:9 or 9:16)',
        photoPath: sourcePath,
      );
      return null;
    }

    final plan = computeWebpEncodePlan(
      width: dims.width,
      height: dims.height,
      badges: badges,
    );
    final preset = parseUploadQuality(config.uploadQuality);
    final outDir = DaemonPaths.getTempUploadDir();
    final baseName = path.basenameWithoutExtension(sourcePath);

    if (config.uploadFormat == 'avif') {
      final avifencPath = DaemonPaths.getAvifencPath();
      if (avifencPath != null) {
        final avifPath = path.join(outDir, '$baseName.avif');
        try {
          final ok = await runAvifenc(
            avifencPath: avifencPath,
            inputPath: sourcePath,
            outputPath: avifPath,
            quality: plan.avifQuality,
            targetWidth: plan.targetWidth,
            targetHeight: plan.targetHeight,
            maxSizeBytes: plan.maxSizeBytes,
            preset: preset,
          );
          if (ok && File(avifPath).existsSync()) return avifPath;
        } catch (e) {
          _recordEvent(
            'info',
            'AVIF encode failed, falling back to WebP: $e',
            photoPath: sourcePath,
          );
        }
      }
    }

    final cwebpPath = DaemonPaths.getCwebpPath();
    if (cwebpPath == null) {
      _recordEvent('processing', 'cwebp binary not found', photoPath: sourcePath);
      return null;
    }

    final outPath = path.join(outDir, '$baseName.webp');

    try {
      await runCwebp(
        cwebpPath: cwebpPath,
        inputPath: sourcePath,
        outputPath: outPath,
        quality: plan.quality,
        targetWidth: plan.targetWidth,
        targetHeight: plan.targetHeight,
        maxSizeBytes: plan.maxSizeBytes,
        preset: preset,
      );
      return File(outPath).existsSync() ? outPath : null;
    } catch (e) {
      _recordEvent('processing', '$e', photoPath: sourcePath);
      return null;
    }
  }

  Future<bool> _checkVerification(
    AuthData authData, {
    required bool isSecondary,
  }) async {
    final cacheKey = '${authData.userId}:${authData.accessKey}';
    final now = DateTime.now();
    final lastVerified = _verifiedCache[cacheKey];
    if (lastVerified != null &&
        now.difference(lastVerified) < const Duration(minutes: 5)) {
      return true;
    }

    return _inFlightVerify.putIfAbsent(cacheKey, () async {
      try {
        final resp = await http
            .get(
              Uri.parse(
                '$_verifyStatusEndpoint/${Uri.encodeComponent(authData.userId)}',
              ),
              headers: {
                'Authorization': 'Bearer ${authData.accessKey}',
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 10));
        if (resp.statusCode == 401 ||
            resp.statusCode == 403 ||
            resp.statusCode == 404) {
          _verifiedCache.remove(cacheKey);
          return false;
        }
        if (resp.statusCode != 200) return true;
        final decoded = json.decode(resp.body) as Map<String, dynamic>;
        final verified =
            decoded['status'] == 'verified' || decoded['verified'] == true;
        if (verified) {
          _verifiedCache[cacheKey] = now;
          unawaited(
            _refreshProfileFromMe(
              authData,
              isSecondary: isSecondary,
              fallbackAgeVerified: decoded['ageVerified'] as bool?,
            ),
          );
        } else {
          _verifiedCache.remove(cacheKey);
        }
        return verified;
      } catch (_) {
        return true;
      } finally {
        _inFlightVerify.remove(cacheKey);
      }
    });
  }

  Future<void> _refreshProfileFromMe(
    AuthData authData, {
    required bool isSecondary,
    bool? fallbackAgeVerified,
  }) async {
    try {
      final resp = await http
          .get(
            Uri.parse('$_authMeEndpoint?cache=false'),
            headers: {
              'Authorization': 'Bearer ${authData.accessKey}',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return;
      final decoded = json.decode(resp.body) as Map<String, dynamic>;
      final rawBadges = decoded['badges'];
      final badges =
          rawBadges is List
              ? rawBadges.map((b) => b.toString()).toList()
              : authData.badges;
      final updated = AuthData(
        accessKey: authData.accessKey,
        userId: authData.userId,
        displayName:
            decoded['displayName'] as String? ??
            decoded['name'] as String? ??
            authData.displayName,
        avatarUrl:
            decoded['avatarUrl'] as String? ??
            decoded['pfp'] as String? ??
            authData.avatarUrl,
        badges: badges,
        ageVerified:
            decoded['ageVerified'] as bool? ??
            fallbackAgeVerified ??
            authData.ageVerified,
      );
      if (updated != authData) {
        await _storage.saveAuthData(updated, secondary: isSecondary);
      }
    } catch (_) {}
  }

  Future<bool> _needsToAcceptTOS(AuthData authData) async {
    final cacheKey = '${authData.userId}:${authData.accessKey}';
    final now = DateTime.now();
    final lastAccepted = _tosAcceptedCache[cacheKey];
    if (lastAccepted != null &&
        now.difference(lastAccepted) < const Duration(minutes: 5)) {
      return false;
    }
    return _inFlightTos.putIfAbsent(cacheKey, () async {
      try {
        final resp = await http
            .get(
              Uri.parse(_tosStatusEndpoint),
              headers: {'Authorization': 'Bearer ${authData.accessKey}'},
            )
            .timeout(const Duration(seconds: 10));
        if (resp.statusCode == 200) {
          final decoded = json.decode(resp.body) as Map<String, dynamic>;
          final needs = decoded['needsToAccept'] == true;
          if (!needs) {
            _tosAcceptedCache[cacheKey] = now;
          } else {
            _tosAcceptedCache.remove(cacheKey);
          }
          return needs;
        }
      } catch (_) {
      } finally {
        _inFlightTos.remove(cacheKey);
      }
      return false;
    });
  }

  Future<void> _uploadPhoto({
    required String webpPath,
    required String originalPath,
    required PhotoMetadata photoMetadata,
    required ConfigModel config,
    required bool isResonite,
    required AuthData? uploadAuth,
    required AuthData? primaryAuth,
    required AuthData? secondaryAuth,
  }) async {
    bool ok = false;
    String? uploadedUrl;

    try {
      if (uploadAuth == null) {
        _recordEvent(
          'upload',
          'No authentication data found for ${isResonite ? "Resonite" : "VRChat"}. Please log in.',
          photoPath: originalPath,
        );
        return;
      }

      final isSecondary =
          secondaryAuth != null && secondaryAuth.userId == uploadAuth.userId;
      final checks = await Future.wait([
        _checkVerification(uploadAuth, isSecondary: isSecondary),
        _needsToAcceptTOS(uploadAuth),
      ]);
      if (!checks[0]) {
        _recordEvent(
          'upload',
          'Account ${uploadAuth.displayName ?? uploadAuth.userId} is not verified. Please verify your account in the Account tab',
          photoPath: originalPath,
        );
        return;
      }

      if (checks[1]) {
        _recordEvent(
          'upload',
          'You need to accept the Terms of Service before uploading photos.',
          photoPath: originalPath,
        );
        return;
      }

      if (isResonite) {
        if (photoMetadata.takenById != null &&
            photoMetadata.takenById != uploadAuth.userId) {
          _recordEvent(
            'upload',
            'Photo taken by ${photoMetadata.takenById}, but logged in as ${uploadAuth.userId}. Skipping upload.',
            photoPath: originalPath,
          );
          return;
        }
        if (photoMetadata.cameraManufacturer == null ||
            photoMetadata.cameraManufacturer!.isEmpty) {
          _recordEvent(
            'upload',
            'Resonite screenshot detected (no CameraManufacturer metadata). Skipping upload.',
            photoPath: originalPath,
          );
          return;
        }
      }

      final metadataBase64 = base64.encode(
        utf8.encode(json.encode(photoMetadata.toJson())),
      );

      final uploadType =
          path.extension(webpPath).toLowerCase() == '.avif' ? 'avif' : 'webp';
      final res = await _client.upload(
        filePath: webpPath,
        userId: uploadAuth.userId,
        accessKey: uploadAuth.accessKey,
        metadataBase64: metadataBase64,
        type: uploadType,
      );

      if (res.statusCode != 200) {
        _recordEvent(
          'upload',
          'Upload failed with status ${res.statusCode}: ${res.body}',
          photoPath: originalPath,
        );
        return;
      }

      final galleryUrl = res.body;
      final updatedMeta = photoMetadata.copyWith(galleryUrl: galleryUrl);
      await _storage.savePhotoMetadata(updatedMeta, primaryAuth: primaryAuth);

      ok = true;
      uploadedUrl = galleryUrl;

      _recordEvent(
        'success',
        'Photo uploaded successfully',
        photoPath: originalPath,
      );
      _emitEvent('photoUploaded', {'path': originalPath, 'url': galleryUrl});
    } catch (e) {
      _recordEvent(
        'upload',
        'Network error during upload: $e',
        photoPath: originalPath,
      );
    } finally {
      await _tryDelete(webpPath);
      _batch.end(
        ok: ok,
        url: uploadedUrl,
        onChime:
            config.soundEnabled
                ? () => unawaited(_platform.playUploadSound(config.soundVolume))
                : null,
        onCopy:
            config.autoCopyGalleryUrl
                ? (url) {
                  unawaited(_platform.copyToClipboard(url));
                  _recordEvent(
                    'info',
                    'Gallery URL copied to clipboard',
                    photoPath: originalPath,
                  );
                }
                : null,
        onIdle: _trimWhenIdle,
      );
    }
  }

  Future<void> _tryDelete(String filePath) async {
    try {
      final f = File(filePath);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
