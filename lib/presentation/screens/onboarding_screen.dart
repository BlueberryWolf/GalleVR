import 'dart:io';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';
import '../widgets/app_switch.dart';
import '../../core/services/permission_service.dart';
import '../../core/services/vrchat_registry_service.dart';
import '../../core/platform/platform_service_factory.dart';
import '../../data/services/app_service_manager.dart';
import '../../data/services/vrchat_service.dart';
import 'home_screen.dart';
import 'verification_screen.dart';
import '../widgets/app_card.dart';
import '../widgets/app_dialog.dart';
import '../widgets/tinted_button.dart';

part 'onboarding/onboarding_core_steps.dart';
part 'onboarding/onboarding_setup_steps.dart';

const Color _brandPurple = AppTheme.brandPurple;

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final PermissionService _permissionService = PermissionService();
  final AppServiceManager _appServiceManager = AppServiceManager();
  final VRChatService _vrchatService = VRChatService();
  final VRChatRegistryService _vrchatRegistryService = VRChatRegistryService();
  final _platformService = PlatformServiceFactory.getPlatformService();

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _slideAnimation;

  bool _isLoading = false;
  bool _permissionsGranted = false;
  bool _isVRChatLoggingEnabled = false;
  bool _isEnablingLogging = false;
  bool _isVRChatRunning = false;
  bool _justEnabledLogging = false;

  bool _isLogsDirectoryAvailable = false;
  bool _isCheckingLogsDirectory = false;

  bool _wantsToLinkAccount = true;
  String? _selectedPlatform;

  bool _minimizeToTray = true;
  bool _startWithWindows = true;

  int _currentStep = 0;

  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
    );

    _slideAnimation = CurvedAnimation(
      parent: _animationController,
      curve: const Interval(0.2, 1.0, curve: Curves.easeOutCubic),
    );

    _animationController.forward();

    if (Platform.isAndroid) {
      _checkPermissions();
    } else {
      setState(() {
        _permissionsGranted = true;
      });
    }

    _initializeVRChatService();

    if (Platform.isWindows) {
      _checkVRChatLoggingStatus();
    } else {
      _checkLogsDirectoryAvailability();
    }

    _loadCurrentStep();
  }

  Future<void> _checkVRChatLoggingStatus() async {
    developer.log('Checking VRChat logging status', name: 'OnboardingScreen');

    try {
      final isEnabled = await _vrchatRegistryService.isFullLoggingEnabled();

      developer.log(
        'VRChat logging status: $isEnabled',
        name: 'OnboardingScreen',
      );

      if (mounted) {
        setState(() {
          _isVRChatLoggingEnabled = isEnabled;
        });
      }
    } catch (e) {
      developer.log(
        'Error checking VRChat logging status: $e',
        name: 'OnboardingScreen',
      );
    }
  }

  Future<void> _checkLogsDirectoryAvailability() async {
    if (Platform.isWindows) return;

    developer.log(
      'Checking VRChat logs directory and file content',
      name: 'OnboardingScreen',
    );

    setState(() {
      _isCheckingLogsDirectory = true;
    });

    try {
      final logsDirectory = await _platformService.getLogsDirectory();

      developer.log(
        'Logs directory path: $logsDirectory',
        name: 'OnboardingScreen',
      );

      bool hasValidLogs = false;

      if (logsDirectory.isNotEmpty) {
        final logsDir = Directory(logsDirectory);
        final exists = await logsDir.exists();

        developer.log(
          'Logs directory exists: $exists',
          name: 'OnboardingScreen',
        );

        if (exists) {
          hasValidLogs = await _checkForValidLogFiles(logsDir);
        }
      }

      if (mounted) {
        setState(() {
          _isLogsDirectoryAvailable = hasValidLogs;
          _isCheckingLogsDirectory = false;
        });
      }
    } catch (e) {
      developer.log(
        'Error checking logs directory availability: $e',
        name: 'OnboardingScreen',
      );

      if (mounted) {
        setState(() {
          _isLogsDirectoryAvailable = false;
          _isCheckingLogsDirectory = false;
        });
      }
    }
  }

  Future<bool> _checkForValidLogFiles(Directory logsDir) async {
    try {
      developer.log(
        'Checking for valid log files in: ${logsDir.path}',
        name: 'OnboardingScreen',
      );

      const logPattern = 'output_log_';
      bool foundValidLog = false;
      int totalLogFiles = 0;
      int emptyLogFiles = 0;

      await for (final entity in logsDir.list()) {
        if (entity is File) {
          final fileName = entity.path.split(Platform.pathSeparator).last;

          if (fileName.startsWith(logPattern) && fileName.endsWith('.txt')) {
            totalLogFiles++;

            try {
              final fileSize = await entity.length();
              developer.log(
                'Found log file: $fileName, size: $fileSize bytes',
                name: 'OnboardingScreen',
              );

              if (fileSize > 0) {
                final isRecent = await _isLogFileRecent(entity);
                if (isRecent) {
                  foundValidLog = true;
                  developer.log(
                    'Valid log file found: $fileName (size: $fileSize bytes)',
                    name: 'OnboardingScreen',
                  );
                  break;
                }
              } else {
                emptyLogFiles++;
                developer.log(
                  'Empty log file found: $fileName',
                  name: 'OnboardingScreen',
                );
              }
            } catch (e) {
              developer.log(
                'Error checking log file $fileName: $e',
                name: 'OnboardingScreen',
              );
            }
          }
        }
      }

      developer.log(
        'Log file summary - Total: $totalLogFiles, Empty: $emptyLogFiles, Valid: $foundValidLog',
        name: 'OnboardingScreen',
      );

      return foundValidLog;
    } catch (e) {
      developer.log(
        'Error checking for valid log files: $e',
        name: 'OnboardingScreen',
      );
      return false;
    }
  }

  Future<bool> _isLogFileRecent(File logFile) async {
    try {
      final now = DateTime.now();
      final fileModified = await logFile.lastModified();
      final isRecent = now.difference(fileModified).inDays < 7;

      developer.log(
        'Log file recency check - Recent: $isRecent, Modified: $fileModified',
        name: 'OnboardingScreen',
      );

      return isRecent;
    } catch (e) {
      developer.log(
        'Error checking log file recency: $e',
        name: 'OnboardingScreen',
      );
      return false;
    }
  }

  Future<void> _enableVRChatLogging() async {
    if (_isEnablingLogging) return;

    developer.log(
      'Enabling VRChat logging from onboarding screen',
      name: 'OnboardingScreen',
    );

    setState(() {
      _isEnablingLogging = true;
    });

    try {
      final success = await _vrchatRegistryService.enableFullLogging();

      developer.log(
        'VRChat logging enable result: $success',
        name: 'OnboardingScreen',
      );

      final isRunning = await _vrchatRegistryService.isVRChatRunning();

      developer.log(
        'VRChat running status: $isRunning',
        name: 'OnboardingScreen',
      );

      if (mounted) {
        setState(() {
          _isVRChatLoggingEnabled = success;
          _isEnablingLogging = false;
          _isVRChatRunning = isRunning;
          _justEnabledLogging = success;
        });
      }
    } catch (e) {
      developer.log(
        'Error enabling VRChat logging: $e',
        name: 'OnboardingScreen',
      );

      if (mounted) {
        setState(() {
          _isEnablingLogging = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _initializeVRChatService() async {
    try {
      await _vrchatService.initialize();
    } catch (e) {
      developer.log(
        'Error initializing VRChat service: $e',
        name: 'OnboardingScreen',
      );
    }
  }

  Future<void> _checkPermissions() async {
    if (Platform.isAndroid) {
      final hasPermissions = await _permissionService.checkStoragePermissions();
      if (mounted) {
        setState(() {
          _permissionsGranted = hasPermissions;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _permissionsGranted = true;
        });
      }
    }
  }

  Future<void> _loadCurrentStep() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedStep = prefs.getInt('onboarding_step') ?? 0;
      final savedPlatform = prefs.getString('onboarding_platform');
      if (mounted) {
        setState(() {
          _selectedPlatform = savedPlatform;
          if (savedStep > 0) {
            _currentStep = savedStep;
          }
        });
        if (savedStep > 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_pageController.hasClients) {
              _pageController.jumpToPage(savedStep);
            }
          });
        }
      }
    } catch (e) {
      developer.log(
        'Error loading saved onboarding step: $e',
        name: 'OnboardingScreen',
      );
    }
  }

  Future<void> _saveCurrentStep(int step) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('onboarding_step', step);
    } catch (e) {
      developer.log(
        'Error saving onboarding step: $e',
        name: 'OnboardingScreen',
      );
    }
  }

  Future<void> _requestPermissions() async {
    if (Platform.isAndroid) {
      setState(() {
        _isLoading = true;
      });

      final granted = await _permissionService.requestStoragePermissions(
        context,
      );

      if (mounted) {
        setState(() {
          _permissionsGranted = granted;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _permissionsGranted = true;
        });
      }
    }
  }

  void _nextStep() {
    final steps = _getSteps();
    final maxStep = steps.length - 1;
    if (_currentStep < maxStep) {
      setState(() {
        _currentStep++;
      });
      _pageController.animateToPage(
        _currentStep,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      setState(() {
        _currentStep--;
      });
      _pageController.animateToPage(
        _currentStep,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _proceedToWebConnection() async {
    setState(() {
      _wantsToLinkAccount = true;
    });
    _nextStep();
  }

  Future<void> _finishOnboarding() async {
    if (Platform.isWindows) {
      await _saveWindowsSettings();
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('onboarding_step');
    } catch (_) {}

    await _appServiceManager.markOnboardingComplete();

    if (mounted) {
      if (_wantsToLinkAccount) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder:
                (context) =>
                    VerificationScreen(initialPlatform: _selectedPlatform),
          ),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => const HomeScreen(initialTabIndex: 0),
          ),
        );
      }
    }
  }

  Future<void> _proceedToLocalOnly() async {
    setState(() {
      _wantsToLinkAccount = false;
    });
    _nextStep();
  }

  Future<void> _saveWindowsSettings() async {
    try {
      final currentConfig = _appServiceManager.config;
      if (currentConfig != null) {
        final updatedConfig = currentConfig.copyWith(
          minimizeToTray: _minimizeToTray,
          startWithWindows: _startWithWindows,
        );

        await _appServiceManager.updateConfig(updatedConfig);
        developer.log(
          'Windows settings saved during onboarding: minimizeToTray=$_minimizeToTray, startWithWindows=$_startWithWindows',
          name: 'OnboardingScreen',
        );
      }
    } catch (e) {
      developer.log(
        'Error saving Windows settings: $e',
        name: 'OnboardingScreen',
      );
    }
  }

  Widget _buildStepContainer(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxWidth = 640.0;
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: SafeArea(
        child: PageView(
          controller: _pageController,
          physics: const NeverScrollableScrollPhysics(),
          onPageChanged: (index) {
            setState(() {
              _currentStep = index;
            });
            _saveCurrentStep(index);
          },
          children: _getSteps(),
        ),
      ),
    );
  }

  List<Widget> _getSteps() {
    final size = MediaQuery.sizeOf(context);
    final isSmallScreen = size.width < 600;

    if (Platform.isAndroid) {
      return [
        _buildWelcomeStep(size, isSmallScreen),
        _buildConnectionStep(size, isSmallScreen),
        _buildPermissionsStep(size, isSmallScreen),
        _buildNonWindowsLoggingStep(size, isSmallScreen),
        _buildFinishStep(size, isSmallScreen),
      ];
    } else if (Platform.isWindows) {
      return [
        _buildWelcomeStep(size, isSmallScreen),
        _buildConnectionStep(size, isSmallScreen),
        _buildVRChatLoggingStep(size, isSmallScreen),
        _buildWindowsSettingsStep(size, isSmallScreen),
        _buildFinishStep(size, isSmallScreen),
      ];
    } else {
      return [
        _buildWelcomeStep(size, isSmallScreen),
        _buildConnectionStep(size, isSmallScreen),
        _buildNonWindowsLoggingStep(size, isSmallScreen),
        _buildFinishStep(size, isSmallScreen),
      ];
    }
  }

  Future<void> _recheckLogsDirectory() async {
    await _checkLogsDirectoryAvailability();
  }

  Future<void> _showSkipLoggingDialog() async {
    final shouldSkip = await showAppConfirmDialog(
      context: context,
      title: 'Skip Logging?',
      message:
          'Full logging is required to automatically detect world names and tag friends in your photos.',
      subMessage: 'Skip setup anyway?',
      icon: Icons.warning_amber_rounded,
      iconColor: AppTheme.warningColor,
      cancelLabel: 'Go Back',
      confirmLabel: 'Continue (Limited)',
      confirmColor: AppTheme.warningColor,
    );
    if (shouldSkip) _nextStep();
  }

  Future<void> _showSkipConnectionDialog() async {
    final shouldSkip = await showAppConfirmDialog(
      context: context,
      title: 'Skip Account Linking?',
      message:
          'Without linking, you lose access to Social Feeds, Profiles, and sync.',
      subMessage: 'Continue without linking?',
      icon: Icons.link_off_rounded,
      iconColor: AppTheme.warningColor,
      cancelLabel: 'Go Back',
      confirmLabel: 'Continue (Limited)',
      confirmColor: AppTheme.warningColor,
    );
    if (shouldSkip) await _proceedToLocalOnly();
  }

  void _update(VoidCallback fn) => setState(fn);
}
