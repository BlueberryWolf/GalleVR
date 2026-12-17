import 'dart:async';
import 'dart:io';
import 'dart:developer' as developer;

import 'screenshot_utils.dart';

class PhotoDirWatcher {
  final String _directory;
  final bool Function(String filePath) _matchesFile;
  final StreamController<String> _photoController =
      StreamController<String>.broadcast();

  StreamSubscription<FileSystemEvent>? _rootSubscription;
  final Map<String, StreamSubscription<FileSystemEvent>> _subdirSubscriptions =
      {};
  final Set<String> _seenFiles = {};

  PhotoDirWatcher(
    this._directory, {
    required bool Function(String filePath) matchesFile,
  }) : _matchesFile = matchesFile;

  Stream<String> get photoStream => _photoController.stream;

  Future<void> startWatching() async {
    await stopWatching();

    final root = Directory(_directory);
    if (!await root.exists()) {
      developer.log(
        'PhotoDirWatcher: directory does not exist: $_directory',
        name: 'PhotoDirWatcher',
      );
      return;
    }

    final recursiveRoot = Platform.isWindows;
    if (!recursiveRoot) {
      await for (final entity in root.list(followLinks: false)) {
        if (entity is Directory) {
          await _watchSubdir(entity.path);
        }
      }
    }

    _rootSubscription = root
        .watch(
          events: FileSystemEvent.create | FileSystemEvent.move,
          recursive: recursiveRoot,
        )
        .listen(
          (event) async {
            final eventPath =
                event is FileSystemMoveEvent
                    ? (event.destination ?? event.path)
                    : event.path;
            if (event is FileSystemCreateEvent &&
                FileSystemEntity.isDirectorySync(eventPath)) {
              if (recursiveRoot) {
                await _scanNewDir(eventPath);
              } else {
                await _watchSubdir(eventPath, scanExisting: true);
              }
            } else {
              _onFileEvent(eventPath);
            }
          },
          onError: (e) {
            developer.log(
              'PhotoDirWatcher: root watcher error ($_directory): $e',
              name: 'PhotoDirWatcher',
            );
          },
        );

    developer.log(
      recursiveRoot
          ? 'PhotoDirWatcher: watching $_directory (recursive)'
          : 'PhotoDirWatcher: watching $_directory + ${_subdirSubscriptions.length} subdirs',
      name: 'PhotoDirWatcher',
    );
  }

  Future<void> _scanNewDir(String dirPath) async {
    final found = await _scanDirForPhotos(dirPath);
    if (!found) {
      await Future.delayed(const Duration(milliseconds: 250));
      if (_rootSubscription != null) {
        await _scanDirForPhotos(dirPath);
      }
    }
  }

  Future<void> _watchSubdir(String dirPath, {bool scanExisting = false}) async {
    final key = ScreenshotUtils.normalizePathKey(dirPath);
    if (_subdirSubscriptions.containsKey(key)) return;
    try {
      final sub = Directory(dirPath)
          .watch(events: FileSystemEvent.create | FileSystemEvent.move)
          .listen(
            (event) {
              final eventPath =
                  event is FileSystemMoveEvent
                      ? (event.destination ?? event.path)
                      : event.path;
              _onFileEvent(eventPath);
            },
            onError: (e) {
              developer.log(
                'PhotoDirWatcher: subdir watcher error ($dirPath): $e',
                name: 'PhotoDirWatcher',
              );
            },
          );
      _subdirSubscriptions[key] = sub;

      if (scanExisting) {
        final found = await _scanDirForPhotos(dirPath);
        if (!found) {
          await Future.delayed(const Duration(milliseconds: 250));
          if (_subdirSubscriptions.containsKey(key)) {
            await _scanDirForPhotos(dirPath);
          }
        }
      }
    } catch (e) {
      developer.log(
        'PhotoDirWatcher: failed to watch subdir $dirPath: $e',
        name: 'PhotoDirWatcher',
      );
    }
  }

  Future<bool> _scanDirForPhotos(String dirPath) async {
    var foundAny = false;
    try {
      final dir = Directory(dirPath);
      if (!await dir.exists()) return false;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File && _matchesFile(entity.path)) {
          foundAny = true;
          _onFileEvent(entity.path);
        }
      }
    } catch (_) {}
    return foundAny;
  }

  void _onFileEvent(String filePath) {
    if (!_matchesFile(filePath)) return;
    final key = ScreenshotUtils.normalizePathKey(filePath);
    if (_seenFiles.contains(key)) return;
    if (_seenFiles.length >= 500) {
      _seenFiles.remove(_seenFiles.first);
    }
    _seenFiles.add(key);
    _photoController.add(filePath);
  }

  Future<void> stopWatching() async {
    await _rootSubscription?.cancel();
    _rootSubscription = null;
    for (final sub in _subdirSubscriptions.values) {
      await sub.cancel();
    }
    _subdirSubscriptions.clear();
    _seenFiles.clear();
  }

  void dispose() {
    stopWatching();
    _photoController.close();
  }
}
