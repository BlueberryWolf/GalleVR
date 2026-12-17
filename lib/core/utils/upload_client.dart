import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

class Semaphore {
  final int maxConcurrent;
  int _active = 0;
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();

  Semaphore(this.maxConcurrent) : assert(maxConcurrent > 0);

  Future<T> run<T>(Future<T> Function() fn) async {
    if (_active >= maxConcurrent) {
      final c = Completer<void>();
      _waiters.addLast(c);
      await c.future;
    }
    _active++;
    try {
      return await fn();
    } finally {
      _active--;
      if (_waiters.isNotEmpty) {
        _waiters.removeFirst().complete();
      }
    }
  }
}

class UploadClient {
  HttpClient? _http;

  HttpClient _client() {
    return _http ??=
        HttpClient()
          ..maxConnectionsPerHost = 4
          ..idleTimeout = const Duration(seconds: 20)
          ..connectionTimeout = const Duration(seconds: 15);
  }

  Future<({int statusCode, String body})> upload({
    required String filePath,
    required String userId,
    required String accessKey,
    required String metadataBase64,
    String type = 'webp',
  }) async {
    final uri = Uri.parse(
      'https://api.gallevr.app/vrchat/photo/upload?user=${Uri.encodeComponent(userId)}&type=$type',
    );
    final file = File(filePath);
    final length = await file.length();

    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final req = await _client().postUrl(uri);
        req.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/octet-stream',
        );
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessKey');
        req.headers.set('metadata', metadataBase64);
        req.contentLength = length;

        await req.addStream(file.openRead());
        final resp = await req.close().timeout(const Duration(seconds: 30));
        final body = (await utf8.decodeStream(resp)).trim();
        return (statusCode: resp.statusCode, body: body);
      } on HttpException {
        if (attempt == 1) rethrow;
      } on SocketException {
        if (attempt == 1) rethrow;
      }
    }

    throw StateError('Unreachable');
  }
}

class UploadBatch {
  static const _cooldown = Duration(milliseconds: 1500);
  static const _settle = Duration(milliseconds: 1200);
  static const _idleDelay = Duration(seconds: 2);

  int _active = 0;
  int _done = 0;
  String? _lastUrl;
  DateTime? _lastChime;

  Timer? _settleTimer;
  Timer? _idleTimer;

  void Function()? _onChime;
  void Function(String url)? _onCopy;
  void Function()? _onIdle;

  void begin() {
    _active++;
    _settleTimer?.cancel();
    _idleTimer?.cancel();
  }

  void end({
    bool ok = false,
    String? url,
    void Function()? onChime,
    void Function(String url)? onCopy,
    void Function()? onIdle,
  }) {
    if (_active > 0) _active--;
    if (onIdle != null) _onIdle = onIdle;

    if (ok) {
      _done++;
      if (url != null && url.isNotEmpty) _lastUrl = url;
      if (onChime != null) _onChime = onChime;
      if (onCopy != null) _onCopy = onCopy;
    }

    if (_active > 0) return;

    if (_done == 0) {
      _scheduleIdle();
      return;
    }

    final now = DateTime.now();
    final isolated =
        _done == 1 &&
        (_lastChime == null || now.difference(_lastChime!) >= _cooldown);

    if (isolated) {
      _flush();
    } else {
      _settleTimer?.cancel();
      _settleTimer = Timer(_settle, () {
        if (_active == 0) _flush();
      });
    }
  }

  void _flush() {
    final chime = _onChime;
    final copy = _onCopy;
    final url = _lastUrl;

    _done = 0;
    _lastUrl = null;
    _onChime = null;
    _onCopy = null;
    _lastChime = DateTime.now();

    chime?.call();
    if (url != null && url.isNotEmpty) {
      copy?.call(url);
    }
    _scheduleIdle();
  }

  void _scheduleIdle() {
    if (_onIdle == null) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleDelay, () {
      if (_active == 0) {
        final cb = _onIdle;
        _onIdle = null;
        cb?.call();
      }
    });
  }
}
