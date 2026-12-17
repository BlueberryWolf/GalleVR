part of 'vrchat_service.dart';

class VrcCurrentUser {
  final String id;
  final String displayName;
  final String statusDescription;

  const VrcCurrentUser({
    required this.id,
    required this.displayName,
    required this.statusDescription,
  });

  factory VrcCurrentUser.fromJson(Map<String, dynamic> json) {
    return VrcCurrentUser(
      id: json['id'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      statusDescription: json['statusDescription'] as String? ?? '',
    );
  }
}

class VrcLimitedUserFriend {
  final String id;
  final String displayName;

  const VrcLimitedUserFriend({required this.id, required this.displayName});

  factory VrcLimitedUserFriend.fromJson(Map<String, dynamic> json) {
    return VrcLimitedUserFriend(
      id: json['id'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
    );
  }
}

class _VrcHttpResponse {
  final int statusCode;
  final dynamic data;
  final String? error;

  const _VrcHttpResponse({
    required this.statusCode,
    this.data,
    this.error,
  });

  bool get isOk => statusCode >= 200 && statusCode < 300;
}

class _VrchatApiClient {
  static const String _baseUrl = 'https://api.vrchat.cloud/api/1';

  final String userAgent;
  final io.HttpClient _httpClient;
  final Map<String, io.Cookie> _cookies = {};

  VrcCurrentUser? currentUser;
  List<String> _pendingTwoFactorTypes = const [];
  String? _pendingUsername;

  _VrchatApiClient({required this.userAgent})
    : _httpClient =
          io.HttpClient()
            ..connectionTimeout = const Duration(seconds: 5)
            ..userAgent = userAgent;

  bool get hasActiveSession => _cookies.isNotEmpty;

  bool get hasPendingTwoFactor =>
      _pendingTwoFactorTypes.isNotEmpty && _cookies.containsKey('auth');

  List<String> get pendingTwoFactorTypes =>
      List.unmodifiable(_pendingTwoFactorTypes);

  bool isPendingTwoFactorFor(String username) =>
      hasPendingTwoFactor &&
      _pendingUsername != null &&
      _pendingUsername!.toLowerCase() == username.trim().toLowerCase();

  void clearCookies() {
    _cookies.clear();
    currentUser = null;
    _pendingTwoFactorTypes = const [];
    _pendingUsername = null;
  }

  Future<_VrcHttpResponse> _request(
    String method,
    String path, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Object? jsonBody,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl$path',
    ).replace(queryParameters: queryParameters);

    final req = await _httpClient
        .openUrl(method, uri)
        .timeout(const Duration(seconds: 10));
    req.headers.set(io.HttpHeaders.userAgentHeader, userAgent);
    req.headers.set(io.HttpHeaders.acceptHeader, 'application/json');

    if (_cookies.isNotEmpty) {
      req.headers.set(
        io.HttpHeaders.cookieHeader,
        _cookies.values.map((c) => '${c.name}=${c.value}').join('; '),
      );
    }

    headers?.forEach((k, v) => req.headers.set(k, v));

    if (jsonBody != null) {
      final payload = utf8.encode(json.encode(jsonBody));
      req.headers.contentType = io.ContentType.json;
      req.contentLength = payload.length;
      req.add(payload);
    }

    final res = await req.close().timeout(const Duration(seconds: 10));

    final now = DateTime.now();
    for (final cookie in res.cookies) {
      final isExpired =
          cookie.value.isEmpty ||
          cookie.maxAge == 0 ||
          (cookie.expires != null && cookie.expires!.isBefore(now));
      if (isExpired) {
        _cookies.remove(cookie.name);
      } else {
        _cookies[cookie.name] = cookie;
      }
    }

    final rawBody = await res.transform(utf8.decoder).join();
    dynamic decoded;
    if (rawBody.isNotEmpty) {
      try {
        decoded = json.decode(rawBody);
      } catch (_) {
        decoded = rawBody;
      }
    }

    String? errorMsg;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic> && err['message'] != null) {
          errorMsg = err['message'].toString();
        } else {
          errorMsg = decoded.toString();
        }
      } else {
        errorMsg = 'HTTP ${res.statusCode}: $rawBody';
      }
    }

    return _VrcHttpResponse(
      statusCode: res.statusCode,
      data: decoded,
      error: errorMsg,
    );
  }

  Future<({bool requiresTwoFactor, List<String> twoFactorTypes, String? failure})>
  login({String? username, String? password}) async {
    final headers = <String, String>{};
    if (username != null && password != null) {
      final trimmedUsername = username.trim();
      final encodedUsername = Uri.encodeComponent(trimmedUsername);
      final encodedPassword = Uri.encodeComponent(password);
      final authorization = base64.encode(
        utf8.encode('$encodedUsername:$encodedPassword'),
      );
      headers[io.HttpHeaders.authorizationHeader] = 'Basic $authorization';
    }

    final res = await _request('GET', '/auth/user', headers: headers);
    final data = res.data;

    if (data is Map<String, dynamic> && data['requiresTwoFactorAuth'] is List) {
      final types =
          (data['requiresTwoFactorAuth'] as List)
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList();
      if (types.isNotEmpty) {
        _pendingTwoFactorTypes = types;
        if (username != null) {
          _pendingUsername = username.trim();
        }
        return (
          requiresTwoFactor: true,
          twoFactorTypes: types,
          failure: null,
        );
      }
    }

    if (!res.isOk || data is! Map<String, dynamic>) {
      return (
        requiresTwoFactor: false,
        twoFactorTypes: const <String>[],
        failure: res.error ?? 'Authentication failed (${res.statusCode})',
      );
    }

    currentUser = VrcCurrentUser.fromJson(data);
    _pendingTwoFactorTypes = const [];
    _pendingUsername = null;
    return (
      requiresTwoFactor: false,
      twoFactorTypes: const <String>[],
      failure: null,
    );
  }

  Future<String?> verify2fa(String code) async {
    final trimmedCode = code.trim();
    final compactCode = trimmedCode.replaceAll(RegExp(r'\s+'), '');
    final lowerTypes =
        _pendingTwoFactorTypes.map((e) => e.toLowerCase()).toList();

    final bool hasEmailOtp = lowerTypes.contains('emailotp');
    final bool hasTotp = lowerTypes.contains('totp');
    final bool hasRecoveryOtp = lowerTypes.contains('otp');
    final bool isSixDigits = RegExp(r'^\d{6}$').hasMatch(compactCode);

    final String endpoint;
    final String payloadCode;
    if (hasEmailOtp && !hasTotp) {
      endpoint = '/auth/twofactorauth/emailotp/verify';
      payloadCode = compactCode;
    } else if (hasRecoveryOtp && !isSixDigits) {
      endpoint = '/auth/twofactorauth/otp/verify';
      payloadCode = trimmedCode;
    } else {
      endpoint = '/auth/twofactorauth/totp/verify';
      payloadCode = compactCode;
    }

    final res = await _request('POST', endpoint, jsonBody: {'code': payloadCode});
    if (!res.isOk) {
      return res.error ?? '2FA verification failed (${res.statusCode})';
    }
    if (res.data is! Map<String, dynamic> || res.data['verified'] != true) {
      return 'Invalid 2FA code';
    }

    final loginRes = await login();
    if (loginRes.failure != null) {
      return loginRes.failure;
    }
    if (loginRes.requiresTwoFactor) {
      return 'Additional two-factor verification required';
    }
    return null;
  }

  Future<bool> logout() async {
    if (!hasActiveSession) {
      clearCookies();
      return true;
    }
    try {
      final res = await _request('PUT', '/logout');
      return res.isOk;
    } finally {
      clearCookies();
    }
  }

  Future<List<VrcLimitedUserFriend>> getFriends() async {
    final res = await _request(
      'GET',
      '/auth/user/friends',
      queryParameters: {'n': '60'},
    );
    if (!res.isOk || res.data is! List) {
      throw Exception('Failed to get friends: ${res.error ?? res.statusCode}');
    }
    return (res.data as List)
        .whereType<Map<String, dynamic>>()
        .map(VrcLimitedUserFriend.fromJson)
        .toList();
  }

  Future<bool> getFriendStatus(String userId) async {
    final res = await _request('GET', '/user/$userId/friendStatus');
    if (res.isOk && res.data is Map<String, dynamic>) {
      return res.data['isFriend'] == true;
    }
    return false;
  }

  Future<void> sendFriendRequest(String userId) async {
    await _request('POST', '/user/$userId/friendRequest');
  }

  Future<bool> updateUserStatusDescription(
    String userId,
    String statusDescription,
  ) async {
    final res = await _request(
      'PUT',
      '/users/$userId',
      jsonBody: {'statusDescription': statusDescription},
    );
    if (res.isOk && res.data is Map<String, dynamic>) {
      currentUser = VrcCurrentUser.fromJson(res.data as Map<String, dynamic>);
      return true;
    }
    return res.isOk;
  }
}
