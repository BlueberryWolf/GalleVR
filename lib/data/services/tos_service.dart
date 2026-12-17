import 'dart:convert';
import 'dart:developer' as developer;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/verification_models.dart';
import 'vrchat_service.dart';

class TOSService {
  final VRChatService _vrchatService;

  static bool? _cachedNeedsToAcceptTOS;
  static DateTime? _lastTOSCheck;
  static Future<bool>? _inFlightCheck;

  static const String _lastAcceptedVersionKey = 'last_accepted_tos_version';
  static const String _lastAcceptedDateKey = 'last_accepted_tos_date';

  static const String _tosStatusEndpoint =
      'https://api.gallevr.app/vrchat/tos/status';
  static const String _tosAcceptEndpoint =
      'https://api.gallevr.app/vrchat/tos/accept';
  static const String _tosContentEndpoint =
      'https://api.gallevr.app/vrchat/tos';

  TOSService({VRChatService? vrchatService})
    : _vrchatService = vrchatService ?? VRChatService();

  Future<bool> needsToAcceptTOS({bool forceRefresh = false}) async {
    try {
      final authData = await _vrchatService.loadAuthData();
      if (authData == null) {
        return false;
      }

      final now = DateTime.now();
      if (!forceRefresh &&
          _cachedNeedsToAcceptTOS == false &&
          _lastTOSCheck != null &&
          now.difference(_lastTOSCheck!) < const Duration(minutes: 5)) {
        developer.log(
          'Using cached TOS acceptance status: $_cachedNeedsToAcceptTOS',
          name: 'TOSService',
        );
        return _cachedNeedsToAcceptTOS!;
      }

      if (!forceRefresh && _inFlightCheck != null) {
        return await _inFlightCheck!;
      }

      final future = _getTOSStatus(authData).then((statusResponse) {
        final needsToAccept = statusResponse['needsToAccept'] ?? false;
        if (needsToAccept == false) {
          _cachedNeedsToAcceptTOS = false;
          _lastTOSCheck = now;
        } else {
          _cachedNeedsToAcceptTOS = null;
          _lastTOSCheck = null;
        }
        return needsToAccept as bool;
      });
      _inFlightCheck = future;
      try {
        return await future;
      } finally {
        if (identical(_inFlightCheck, future)) _inFlightCheck = null;
      }
    } catch (e) {
      developer.log('Error checking TOS status: $e', name: 'TOSService');
      _cachedNeedsToAcceptTOS = null;
      _lastTOSCheck = null;
      return false;
    }
  }

  Future<Map<String, dynamic>> getTOSContent() async {
    try {
      final response = await http.get(Uri.parse(_tosContentEndpoint));

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('Failed to load TOS content: ${response.statusCode}');
      }
    } catch (e) {
      developer.log('Error fetching TOS content: $e', name: 'TOSService');
      return {
        'content': {
          'message': 'Unable to load Terms of Service. Please try again later.',
        },
        'lastModified': DateTime.now().toIso8601String(),
      };
    }
  }

  Future<bool> acceptTOS() async {
    _cachedNeedsToAcceptTOS = null;
    _lastTOSCheck = null;

    try {
      final authData = await _vrchatService.loadAuthData();
      if (authData == null) {
        throw Exception('No authentication data found');
      }

      final response = await http.post(
        Uri.parse(_tosAcceptEndpoint),
        headers: {
          'Authorization': 'Bearer ${authData.accessKey}',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final result = json.decode(response.body);

        await _saveAcceptedVersion(result['version']);

        return true;
      } else {
        throw Exception('Failed to accept TOS: ${response.statusCode}');
      }
    } catch (e) {
      developer.log('Error accepting TOS: $e', name: 'TOSService');
      return false;
    }
  }

  Future<Map<String, dynamic>> _getTOSStatus(AuthData authData) async {
    final response = await http.get(
      Uri.parse(_tosStatusEndpoint),
      headers: {'Authorization': 'Bearer ${authData.accessKey}'},
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to check TOS status: ${response.statusCode}');
    }
  }

  Future<void> _saveAcceptedVersion(int version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastAcceptedVersionKey, version);
      await prefs.setString(
        _lastAcceptedDateKey,
        DateTime.now().toIso8601String(),
      );

      developer.log('Saved accepted TOS version: $version', name: 'TOSService');
    } catch (e) {
      developer.log(
        'Error saving accepted TOS version: $e',
        name: 'TOSService',
      );
    }
  }

  Future<int> getLastAcceptedVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_lastAcceptedVersionKey) ?? 0;
    } catch (e) {
      developer.log(
        'Error getting last accepted TOS version: $e',
        name: 'TOSService',
      );
      return 0;
    }
  }
}
