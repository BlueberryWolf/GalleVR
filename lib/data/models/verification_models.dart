import 'package:equatable/equatable.dart';

enum VerificationMethod {
  automatic,

  manual,

  pairCode,
}

enum VerificationStatus { notVerified, inProgress, verified, failed }

class VerificationResponse extends Equatable {
  final String token;

  final String accessKey;

  final String userId;

  final bool ageVerified;

  const VerificationResponse({
    required this.token,
    required this.accessKey,
    required this.userId,
    this.ageVerified = false,
  });

  factory VerificationResponse.fromJson(Map<String, dynamic> json) {
    return VerificationResponse(
      token: json['token'] as String,
      accessKey: json['accessKey'] as String,
      userId: json['userId'] as String,
      ageVerified: json['ageVerified'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'token': token,
      'accessKey': accessKey,
      'userId': userId,
      'ageVerified': ageVerified,
    };
  }

  @override
  List<Object?> get props => [token, accessKey, userId, ageVerified];
}

class AuthData extends Equatable {
  final String accessKey;

  final String userId;

  final bool ageVerified;

  final List<String> badges;

  final String? displayName;
  final String? avatarUrl;

  const AuthData({
    required this.accessKey,
    required this.userId,
    this.ageVerified = false,
    this.badges = const [],
    this.displayName,
    this.avatarUrl,
  });

  factory AuthData.fromJson(Map<String, dynamic> json) {
    return AuthData(
      accessKey: json['accessKey'] as String,
      userId: json['userId'] as String,
      ageVerified: json['ageVerified'] as bool? ?? false,
      badges:
          (json['badges'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      displayName: json['displayName'] as String? ?? json['name'] as String?,
      avatarUrl: json['avatarUrl'] as String? ?? json['pfp'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'accessKey': accessKey,
      'userId': userId,
      'ageVerified': ageVerified,
      'badges': badges,
      'displayName': displayName,
      'avatarUrl': avatarUrl,
    };
  }

  @override
  List<Object?> get props => [
    accessKey,
    userId,
    ageVerified,
    badges,
    displayName,
    avatarUrl,
  ];

  bool get isResonite => userId.startsWith('U-');
  bool get isVRChat => !isResonite;

  static AuthData? pickForPlatform({
    required bool isResonite,
    AuthData? primary,
    AuthData? secondary,
  }) {
    bool matches(AuthData? a) => a != null && a.isResonite == isResonite;
    if (matches(primary)) return primary;
    if (matches(secondary)) return secondary;
    return null;
  }

  SupporterTier get supporterTier {
    final lowerBadges = badges.map((b) => b.toLowerCase()).toList();

    if (lowerBadges.contains('mega_supporter') ||
        lowerBadges.contains('mega supporter')) {
      return SupporterTier.megaSupporter;
    }

    if (lowerBadges.contains('super_supporter') ||
        lowerBadges.contains('super supporter')) {
      return SupporterTier.superSupporter;
    }

    if (lowerBadges.contains('supporter') || lowerBadges.contains('donator')) {
      return SupporterTier.supporter;
    }

    return SupporterTier.none;
  }

  bool get isEditor {
    final lowerBadges = badges.map((b) => b.toLowerCase()).toList();
    return lowerBadges.contains('editor') ||
        lowerBadges.contains('admin') ||
        lowerBadges.contains('furality_team') ||
        lowerBadges.contains('owner');
  }
}

enum SupporterTier { none, supporter, superSupporter, megaSupporter }

extension SupporterTierExtension on SupporterTier {
  String get name {
    switch (this) {
      case SupporterTier.megaSupporter:
        return 'Mega Supporter';
      case SupporterTier.superSupporter:
        return 'Super Supporter';
      case SupporterTier.supporter:
        return 'Supporter';
      case SupporterTier.none:
        return 'Standard User';
    }
  }

  dynamic get color {
    switch (this) {
      case SupporterTier.megaSupporter:
        return 0xFFB884FC;
      case SupporterTier.superSupporter:
        return 0xFFFFD700;
      case SupporterTier.supporter:
        return 0xFF4CAF50;
      case SupporterTier.none:
        return null;
    }
  }
}

class VerificationResult extends Equatable {
  final bool success;

  final String? errorMessage;

  final AuthData? authData;

  final VerificationStatus status;

  final String? verificationToken;

  final bool ageVerified;

  const VerificationResult({
    required this.success,
    this.errorMessage,
    this.authData,
    required this.status,
    this.verificationToken,
    this.ageVerified = false,
  });

  factory VerificationResult.success(
    AuthData authData, {
    String? verificationToken,
  }) {
    return VerificationResult(
      success: true,
      authData: authData,
      status: VerificationStatus.verified,
      verificationToken: verificationToken,
      ageVerified: authData.ageVerified,
    );
  }

  factory VerificationResult.failure(String errorMessage) {
    return VerificationResult(
      success: false,
      errorMessage: errorMessage,
      status: VerificationStatus.failed,
    );
  }

  factory VerificationResult.inProgress() {
    return const VerificationResult(
      success: false,
      status: VerificationStatus.inProgress,
    );
  }

  @override
  List<Object?> get props => [
    success,
    errorMessage,
    authData,
    status,
    verificationToken,
    ageVerified,
  ];
}
