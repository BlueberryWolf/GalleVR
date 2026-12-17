import 'dart:async';
import 'dart:io';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:path/path.dart' as path;
import 'dart:developer' as developer;

import '../../core/utils/photo_dir_watcher.dart';
import '../../core/utils/screenshot_utils.dart';
import '../models/config_model.dart';
import '../repositories/config_repository.dart';
import 'app_service_manager.dart';
import 'photo_event_service.dart';
import 'photo_watcher_task_handler.dart';

class PhotoWatcherService {
  final _photoStreamController = StreamController<String>.broadcast();

  Stream<String> get photoStream => _photoStreamController.stream;

  final Set<String> _handledPhotos = {};
  final Set<String> _pendingPaths = {};

  final List<PhotoDirWatcher> _vrcWatchers = [];
  final List<StreamSubscription<String>> _vrcSubs = [];
  StreamSubscription<String>? _resoniteDirWatcherSubscription;
  PhotoDirWatcher? _resoniteDirWatcher;

  bool _isForegroundServiceRunning = false;

  bool _useForegroundService = false;

  PhotoWatcherService() {
    FlutterForegroundTask.addTaskDataCallback(_onReceiveTaskData);
  }

  Future<void> _initForegroundTask() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'gallevr_photo_watcher',
        channelName: 'GalleVR Photo Watcher',
        channelDescription: 'Monitors for new VRChat photos',
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  Future<bool> _requestPermissions() async {
    final notificationPermission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notificationPermission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    if (Platform.isAndroid) {
      if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    }

    return true;
  }

  Future<bool> _startForegroundService(ConfigModel config) async {
    await _initForegroundTask();
    await _requestPermissions();

    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.updateService(
        notificationTitle: 'GalleVR Photo Watcher',
        notificationText: 'Watching VRChat logs for new screenshots',
      );

      FlutterForegroundTask.sendDataToTask({
        'action': 'updateConfig',
        'config': true,
      });

      _isForegroundServiceRunning = true;
      return true;
    } else {
      try {
        await FlutterForegroundTask.startService(
          notificationTitle: 'GalleVR Photo Watcher',
          notificationText: 'Watching VRChat logs for new screenshots',
          callback: startPhotoWatcherCallback,
        );

        _isForegroundServiceRunning = true;
        return true;
      } catch (e) {
        developer.log(
          'Error starting foreground service: $e',
          name: 'PhotoWatcherService',
        );
        _isForegroundServiceRunning = false;
        return false;
      }
    }
  }

  Future<bool> _stopForegroundService() async {
    try {
      await FlutterForegroundTask.stopService();
      _isForegroundServiceRunning = false;
      return true;
    } catch (e) {
      developer.log(
        'Error stopping foreground service: $e',
        name: 'PhotoWatcherService',
      );
      _isForegroundServiceRunning = false;
      return false;
    }
  }

  void _rememberHandledPhoto(String photoPath) {
    final key = ScreenshotUtils.normalizePathKey(photoPath);
    if (_handledPhotos.length >= 500) {
      _handledPhotos.remove(_handledPhotos.first);
    }
    _handledPhotos.add(key);
  }

  void _onReceiveTaskData(Object data) {
    if (data is Map<String, dynamic>) {
      if (data.containsKey('newPhoto')) {
        final photoPath = data['newPhoto'] as String;
        _rememberHandledPhoto(photoPath);
        _photoStreamController.add(photoPath);
        PhotoEventService().notifyPhotoAdded(photoPath);
      } else if (data['action'] == 'configAligned') {
        final newPhotosDir = data['photosDirectory'] as String;
        developer.log(
          'Received config alignment from background task: $newPhotosDir',
          name: 'PhotoWatcherService',
        );
        final currentConfig = AppServiceManager().config;
        if (currentConfig != null) {
          final updatedConfig = currentConfig.copyWith(
            photosDirectory: newPhotosDir,
          );
          ConfigRepository().saveConfig(updatedConfig).then((_) {
            AppServiceManager().updateConfig(updatedConfig);
          });
        }
      } else if (data.containsKey('error')) {
        final errorMessage = data['error'] as String;
        developer.log(
          'Error from background task: $errorMessage',
          name: 'PhotoWatcherService',
        );
        PhotoEventService().notifyError('watcher', errorMessage);
      } else if (data.containsKey('status')) {
        final statusMessage = data['status'] as String;
        developer.log(
          'Status from background task: $statusMessage',
          name: 'PhotoWatcherService',
        );
        PhotoEventService().notifyError('info', statusMessage);
      }
    }
  }

  Future<void> _stopLocalWatchers() async {
    await _resoniteDirWatcherSubscription?.cancel();
    _resoniteDirWatcherSubscription = null;
    await _resoniteDirWatcher?.stopWatching();
    _resoniteDirWatcher?.dispose();
    _resoniteDirWatcher = null;

    for (final sub in _vrcSubs) {
      await sub.cancel();
    }
    _vrcSubs.clear();
    for (final watcher in _vrcWatchers) {
      await watcher.stopWatching();
      watcher.dispose();
    }
    _vrcWatchers.clear();
  }

  Future<void> startWatching(ConfigModel config) async {
    developer.log(
      'Starting photo watcher service',
      name: 'PhotoWatcherService',
    );

    await _stopLocalWatchers();

    final resoniteDir = config.resonitePhotosDirectory;
    if (resoniteDir.isNotEmpty) {
      try {
        _resoniteDirWatcher = PhotoDirWatcher(
          resoniteDir,
          matchesFile: ScreenshotUtils.isResonitePhoto,
        );
        await _resoniteDirWatcher!.startWatching();
        _resoniteDirWatcherSubscription = _resoniteDirWatcher!.photoStream
            .listen((photoPath) => _handleResonitePhoto(photoPath, config));
        developer.log(
          'Resonite photo watcher started on: $resoniteDir',
          name: 'PhotoWatcherService',
        );
      } catch (e) {
        developer.log(
          'Failed to start Resonite dir watcher: $e',
          name: 'PhotoWatcherService',
        );
      }
    }

    if (Platform.isAndroid) {
      final logsDir = config.logsDirectory;
      if (logsDir.isNotEmpty && await Directory(logsDir).exists()) {
        _useForegroundService = true;
        final success = await _startForegroundService(config);
        if (!success) {
          const error = 'Failed to start foreground service';
          developer.log(error, name: 'PhotoWatcherService');
          PhotoEventService().notifyError('watcher', error);
        }
      }
      return;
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
      try {
        final photosDir = Directory(dirPath);
        if (!await photosDir.exists()) continue;
        final watcher = PhotoDirWatcher(
          dirPath,
          matchesFile: ScreenshotUtils.isVRChatScreenshot,
        );
        await watcher.startWatching();
        final sub = watcher.photoStream.listen(
          (photoPath) => unawaited(_handleVRChatPhoto(photoPath, config)),
          onError: (e) {
            developer.log(
              'Photos watcher error: $e',
              name: 'PhotoWatcherService',
            );
          },
        );
        _vrcWatchers.add(watcher);
        _vrcSubs.add(sub);
      } catch (e) {
        developer.log(
          'Failed to start VRChat photos watcher ($dirPath): $e',
          name: 'PhotoWatcherService',
        );
      }
    }
  }

  Future<void> stopWatching() async {
    developer.log(
      'Stopping photo watcher service',
      name: 'PhotoWatcherService',
    );

    if (_useForegroundService && _isForegroundServiceRunning) {
      await _stopForegroundService();
    }

    await _stopLocalWatchers();
  }

  Future<void> _handleVRChatPhoto(
    String screenshotPath,
    ConfigModel config,
  ) async {
    final finalPath = ScreenshotUtils.translatePlatformPath(
      screenshotPath,
      config.photosDirectory,
    );

    if (!ScreenshotUtils.isVRChatScreenshot(finalPath)) {
      return;
    }

    final key = ScreenshotUtils.normalizePathKey(finalPath);
    if (_handledPhotos.contains(key) || !_pendingPaths.add(key)) {
      return;
    }

    try {
      final file = File(finalPath);
      final ready = await ScreenshotUtils.waitForFileReady(file);

      if (!ready) {
        developer.log(
          'Screenshot file is not ready or does not exist: $finalPath',
          name: 'PhotoWatcherService',
        );
        return;
      }

      _rememberHandledPhoto(finalPath);

      developer.log(
        'New screenshot detected: $finalPath',
        name: 'PhotoWatcherService',
      );
      PhotoEventService().notifyError(
        'info',
        'New screenshot detected: ${path.basename(finalPath)}',
      );

      _photoStreamController.add(finalPath);
    } finally {
      _pendingPaths.remove(key);
    }
  }

  Future<void> _handleResonitePhoto(
    String photoPath,
    ConfigModel config,
  ) async {
    final key = ScreenshotUtils.normalizePathKey(photoPath);
    if (_handledPhotos.contains(key) || !_pendingPaths.add(key)) return;

    try {
      final file = File(photoPath);
      final ready = await ScreenshotUtils.waitForFileReady(file);
      if (!ready) return;

      _rememberHandledPhoto(photoPath);
      developer.log(
        'New Resonite screenshot detected: $photoPath',
        name: 'PhotoWatcherService',
      );
      PhotoEventService().notifyError(
        'info',
        'New Resonite screenshot detected: ${path.basename(photoPath)}',
      );
      _photoStreamController.add(photoPath);
    } finally {
      _pendingPaths.remove(key);
    }
  }

  Future<void> dispose() async {
    developer.log('Disposing PhotoWatcherService', name: 'PhotoWatcherService');

    try {
      developer.log('Stopping foreground service', name: 'PhotoWatcherService');
      await FlutterForegroundTask.stopService();
      _isForegroundServiceRunning = false;
    } catch (e) {
      developer.log(
        'Error stopping foreground service: $e',
        name: 'PhotoWatcherService',
      );
    }

    try {
      FlutterForegroundTask.removeTaskDataCallback(_onReceiveTaskData);
    } catch (e) {
      developer.log(
        'Error removing task data callback: $e',
        name: 'PhotoWatcherService',
      );
    }

    try {
      await _stopLocalWatchers();
    } catch (e) {
      developer.log(
        'Error cancelling watcher subscription: $e',
        name: 'PhotoWatcherService',
      );
    }

    try {
      await _photoStreamController.close();
    } catch (e) {
      developer.log(
        'Error closing photo stream controller: $e',
        name: 'PhotoWatcherService',
      );
    }

    developer.log('PhotoWatcherService disposed', name: 'PhotoWatcherService');
  }
}
