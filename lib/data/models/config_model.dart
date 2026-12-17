import 'dart:io';

class ConfigModel {
  static String get defaultUploadFormat =>
      (Platform.isWindows || Platform.isLinux) ? 'avif' : 'webp';
  final bool soundEnabled;

  final double soundVolume;

  final String photosDirectory;

  final String logsDirectory;

  final String resonitePhotosDirectory;

  final bool uploadEnabled;

  final bool minimizeToTray;

  final bool startWithWindows;

  final bool autoCopyGalleryUrl;

  final bool autoUpdateEnabled;

  final String uploadFormat;

  final String uploadQuality;

  ConfigModel({
    this.soundEnabled = true,
    this.soundVolume = 0.5,
    this.photosDirectory = '',
    this.logsDirectory = '',
    this.resonitePhotosDirectory = '',
    this.uploadEnabled = true,
    this.minimizeToTray = true,
    this.startWithWindows = false,
    this.autoCopyGalleryUrl = false,
    this.autoUpdateEnabled = false,
    String? uploadFormat,
    this.uploadQuality = 'balanced',
  }) : uploadFormat = uploadFormat ?? defaultUploadFormat;

  factory ConfigModel.fromJson(Map<String, dynamic> json) {
    final rawFormat = json['uploadFormat'] as String?;
    final rawQuality = json['uploadQuality'] as String?;
    return ConfigModel(
      soundEnabled: json['soundEnabled'] ?? true,
      soundVolume: (json['soundVolume'] ?? 0.5).toDouble(),
      photosDirectory: json['photosDirectory'] ?? '',
      logsDirectory: json['logsDirectory'] ?? '',
      resonitePhotosDirectory: json['resonitePhotosDirectory'] ?? '',
      uploadEnabled: json['uploadEnabled'] ?? true,
      minimizeToTray: json['minimizeToTray'] ?? true,
      startWithWindows: json['startWithWindows'] ?? false,
      autoCopyGalleryUrl: json['autoCopyGalleryUrl'] ?? false,
      autoUpdateEnabled: json['autoUpdateEnabled'] ?? false,
      uploadFormat:
          (rawFormat == 'avif' || rawFormat == 'webp')
              ? rawFormat!
              : defaultUploadFormat,
      uploadQuality:
          (rawQuality == 'fast' ||
                  rawQuality == 'balanced' ||
                  rawQuality == 'best')
              ? rawQuality!
              : 'balanced',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'soundEnabled': soundEnabled,
      'soundVolume': soundVolume,
      'photosDirectory': photosDirectory,
      'logsDirectory': logsDirectory,
      'resonitePhotosDirectory': resonitePhotosDirectory,
      'uploadEnabled': uploadEnabled,
      'minimizeToTray': minimizeToTray,
      'startWithWindows': startWithWindows,
      'autoCopyGalleryUrl': autoCopyGalleryUrl,
      'autoUpdateEnabled': autoUpdateEnabled,
      'uploadFormat': uploadFormat,
      'uploadQuality': uploadQuality,
    };
  }

  ConfigModel copyWith({
    bool? soundEnabled,
    double? soundVolume,
    String? photosDirectory,
    String? logsDirectory,
    String? resonitePhotosDirectory,
    bool? uploadEnabled,
    bool? minimizeToTray,
    bool? startWithWindows,
    bool? autoCopyGalleryUrl,
    bool? autoUpdateEnabled,
    String? uploadFormat,
    String? uploadQuality,
  }) {
    return ConfigModel(
      soundEnabled: soundEnabled ?? this.soundEnabled,
      soundVolume: soundVolume ?? this.soundVolume,
      photosDirectory: photosDirectory ?? this.photosDirectory,
      logsDirectory: logsDirectory ?? this.logsDirectory,
      resonitePhotosDirectory:
          resonitePhotosDirectory ?? this.resonitePhotosDirectory,
      uploadEnabled: uploadEnabled ?? this.uploadEnabled,
      minimizeToTray: minimizeToTray ?? this.minimizeToTray,
      startWithWindows: startWithWindows ?? this.startWithWindows,
      autoCopyGalleryUrl: autoCopyGalleryUrl ?? this.autoCopyGalleryUrl,
      autoUpdateEnabled: autoUpdateEnabled ?? this.autoUpdateEnabled,
      uploadFormat: uploadFormat ?? this.uploadFormat,
      uploadQuality: uploadQuality ?? this.uploadQuality,
    );
  }
}
