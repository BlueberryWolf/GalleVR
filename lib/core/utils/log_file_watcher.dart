import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:developer' as developer;
import 'package:path/path.dart' as path;

import 'screenshot_utils.dart';

class LogFileWatcher {
  static const String _logPattern = 'output_log_';
  static final RegExp _screenshotRegex = RegExp(
    r'\d{4}\.\d{2}\.\d{2} \d{2}:\d{2}:\d{2} \w+\s+-\s+\[VRC Camera\] Took screenshot to: (.+\.png)',
  );

  final String _logsDirectory;
  final StreamController<String> _screenshotController =
      StreamController<String>.broadcast();

  Timer? _fallbackTimer;
  String? _currentLogFile;
  DateTime? _currentLogFileModified;
  DateTime? _lastNewerLogCheck;
  int _lastPosition = 0;
  bool _isChecking = false;
  bool _recheckPending = false;
  bool _forceNewerScanPending = false;
  bool _isStopped = true;
  final Set<String> _processedScreenshots = <String>{};
  StreamSubscription<FileSystemEvent>? _logsWatcherSubscription;

  LogFileWatcher(this._logsDirectory);

  Stream<String> get screenshotStream => _screenshotController.stream;

  Future<void> startWatching() async {
    developer.log(
      'Starting log file watcher for directory: $_logsDirectory',
      name: 'LogFileWatcher',
    );

    await stopWatching();
    _isStopped = false;

    await _findCurrentLogFile();

    if (_currentLogFile != null) {
      developer.log(
        'Watching log file: $_currentLogFile',
        name: 'LogFileWatcher',
      );
    } else {
      developer.log(
        'No log file yet in $_logsDirectory, waiting for VRChat to create one',
        name: 'LogFileWatcher',
      );
    }

    await _attachDirWatcher();
    if (_logsWatcherSubscription == null) {
      _startFallbackTimer();
    }
  }

  void _startFallbackTimer() {
    if (_isStopped || _fallbackTimer != null) return;
    _fallbackTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => checkForUpdates(forceNewerLogScan: true),
    );
  }

  Future<void> _attachDirWatcher() async {
    if (_logsWatcherSubscription != null || _isStopped) return;
    try {
      final logsDir = Directory(_logsDirectory);
      if (await logsDir.exists()) {
        _logsWatcherSubscription = logsDir
            .watch(
              events:
                  FileSystemEvent.create |
                  FileSystemEvent.modify |
                  FileSystemEvent.move,
            )
            .listen(
              (event) {
                final eventPath =
                    event is FileSystemMoveEvent
                        ? (event.destination ?? event.path)
                        : event.path;
                final fileName = path.basename(eventPath);
                if (!fileName.startsWith(_logPattern)) return;

                if (_currentLogFile != null &&
                    ScreenshotUtils.normalizePathKey(eventPath) ==
                        ScreenshotUtils.normalizePathKey(_currentLogFile!)) {
                  checkForUpdates();
                } else {
                  checkForUpdates(forceNewerLogScan: true);
                }
              },
              onError: (e) {
                developer.log(
                  'Logs directory watcher error: $e',
                  name: 'LogFileWatcher',
                );
                _logsWatcherSubscription?.cancel();
                _logsWatcherSubscription = null;
                _startFallbackTimer();
              },
              onDone: () {
                _logsWatcherSubscription = null;
                _startFallbackTimer();
              },
            );
        _fallbackTimer?.cancel();
        _fallbackTimer = null;
        developer.log('Logs directory watcher active', name: 'LogFileWatcher');
      }
    } catch (e) {
      developer.log(
        'Logs directory watcher bypassed ($e)',
        name: 'LogFileWatcher',
      );
    }
  }

  Future<void> stopWatching() async {
    _isStopped = true;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    await _logsWatcherSubscription?.cancel();
    _logsWatcherSubscription = null;
    _currentLogFile = null;
    _currentLogFileModified = null;
    _lastNewerLogCheck = null;
    _lastPosition = 0;
    _recheckPending = false;
    _forceNewerScanPending = false;
    _processedScreenshots.clear();
    developer.log('Stopped log file watcher', name: 'LogFileWatcher');
  }

  void dispose() {
    stopWatching();
    _screenshotController.close();
  }

  Future<({File file, DateTime modified, int size})?> _findLatestLogEntry() async {
    final logsDir = Directory(_logsDirectory);
    if (!await logsDir.exists()) return null;

    File? latestLogFile;
    DateTime? latestModified;
    int latestSize = 0;

    await for (final entity in logsDir.list()) {
      if (entity is File) {
        final fileName = path.basename(entity.path);
        if (fileName.startsWith(_logPattern)) {
          final stat = await entity.stat();
          if (latestModified == null ||
              stat.modified.isAfter(latestModified) ||
              (stat.modified.isAtSameMomentAs(latestModified) &&
                  fileName.compareTo(path.basename(latestLogFile!.path)) > 0)) {
            latestModified = stat.modified;
            latestLogFile = entity;
            latestSize = stat.size;
          }
        }
      }
    }

    if (latestLogFile == null || latestModified == null) return null;
    return (file: latestLogFile, modified: latestModified, size: latestSize);
  }

  Future<void> _findCurrentLogFile() async {
    try {
      final latest = await _findLatestLogEntry();
      _lastNewerLogCheck = DateTime.now();
      if (latest != null) {
        _currentLogFile = latest.file.path;
        _currentLogFileModified = latest.modified;
        _lastPosition = latest.size;
        developer.log(
          'Found current log file: $_currentLogFile (size: $_lastPosition)',
          name: 'LogFileWatcher',
        );
      }
    } catch (e) {
      developer.log(
        'Error finding current log file: $e',
        name: 'LogFileWatcher',
      );
    }
  }

  Future<void> _switchToNewerLogIfNeeded() async {
    try {
      _lastNewerLogCheck = DateTime.now();
      final latest = await _findLatestLogEntry();
      if (latest == null) return;

      final isDifferentFile =
          _currentLogFile == null ||
          ScreenshotUtils.normalizePathKey(latest.file.path) !=
              ScreenshotUtils.normalizePathKey(_currentLogFile!);
      final isNewer =
          _currentLogFile == null ||
          _currentLogFileModified == null ||
          latest.modified.isAfter(_currentLogFileModified!);

      if (isDifferentFile && isNewer) {
        developer.log(
          'Switched to newer log file: ${latest.file.path}',
          name: 'LogFileWatcher',
        );
        _currentLogFile = latest.file.path;
        _currentLogFileModified = latest.modified;
        _lastPosition = 0;
      }
    } catch (e) {
      developer.log(
        'Error checking for newer log file: $e',
        name: 'LogFileWatcher',
      );
    }
  }

  Future<void> checkForUpdates({bool forceNewerLogScan = false}) async {
    if (_isStopped) return;
    if (_isChecking) {
      _recheckPending = true;
      if (forceNewerLogScan) _forceNewerScanPending = true;
      return;
    }

    _isChecking = true;
    var scanNewer = forceNewerLogScan;
    try {
      while (!_isStopped) {
        _recheckPending = false;
        _forceNewerScanPending = false;
        await _checkForUpdatesOnce(forceNewerLogScan: scanNewer);
        if (!_recheckPending) break;
        scanNewer = _forceNewerScanPending;
      }
    } finally {
      _isChecking = false;
    }
  }

  Future<void> _checkForUpdatesOnce({required bool forceNewerLogScan}) async {
    if (_logsWatcherSubscription == null) {
      await _attachDirWatcher();
    }

    final now = DateTime.now();
    if (forceNewerLogScan ||
        _currentLogFile == null ||
        _lastNewerLogCheck == null ||
        now.difference(_lastNewerLogCheck!) >= const Duration(seconds: 3)) {
      await _switchToNewerLogIfNeeded();
    }

    if (_currentLogFile == null) return;

    try {
      final logFile = File(_currentLogFile!);
      final stat = await logFile.stat();
      if (stat.type == FileSystemEntityType.notFound) {
        developer.log(
          'Log file no longer exists: $_currentLogFile',
          name: 'LogFileWatcher',
        );
        _currentLogFile = null;
        _currentLogFileModified = null;
        await _switchToNewerLogIfNeeded();
        if (_currentLogFile == null) return;
      }

      final activeFile = File(_currentLogFile!);
      final activeStat = await activeFile.stat();
      if (activeStat.type == FileSystemEntityType.notFound) return;

      final currentSize = activeStat.size;

      if (currentSize < _lastPosition) {
        developer.log(
          'Log file was truncated or replaced, restarting from beginning',
          name: 'LogFileWatcher',
        );
        _lastPosition = 0;
      }

      if (currentSize > _lastPosition) {
        RandomAccessFile? raf;
        late final List<int> newBytes;
        try {
          raf = await activeFile.open(mode: FileMode.read);
          await raf.setPosition(_lastPosition);
          newBytes = await raf.read(currentSize - _lastPosition);
        } finally {
          await raf?.close();
        }

        final lastNewline = newBytes.lastIndexOf(0x0A);
        if (lastNewline == -1) return;

        final completeBytes =
            lastNewline == newBytes.length - 1
                ? newBytes
                : newBytes.sublist(0, lastNewline + 1);
        _lastPosition += lastNewline + 1;
        _currentLogFileModified = activeStat.modified;

        final newContent = utf8.decode(completeBytes, allowMalformed: true);
        _processNewContent(newContent);
      }
    } catch (e) {
      developer.log(
        'Error checking for log updates: $e',
        name: 'LogFileWatcher',
      );
    }
  }

  void _processNewContent(String content) {
    final lines = content.split('\n');

    for (final line in lines) {
      final match = _screenshotRegex.firstMatch(line);
      if (match != null && match.groupCount >= 1) {
        final screenshotPath = match.group(1)?.trim();
        if (screenshotPath != null && screenshotPath.isNotEmpty) {
          final key = ScreenshotUtils.normalizePathKey(screenshotPath);
          if (!_processedScreenshots.contains(key)) {
            if (_processedScreenshots.length >= 500) {
              _processedScreenshots.remove(_processedScreenshots.first);
            }
            _processedScreenshots.add(key);
            developer.log(
              'Screenshot detected from log: $screenshotPath',
              name: 'LogFileWatcher',
            );
            _screenshotController.add(screenshotPath);
          }
        }
      }
    }
  }
}
