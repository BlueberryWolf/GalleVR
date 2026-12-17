import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gallevr/presentation/screens/home_screen.dart';

import '../../data/models/verification_models.dart';
import '../../data/services/vrchat_service.dart';
import '../../data/services/tos_service.dart';
import '../../data/services/app_service_manager.dart';
import '../theme/app_theme.dart';
import '../widgets/blurrable_qr_code.dart';
import '../widgets/app_card.dart';
import '../widgets/avatar_circle.dart';
import '../widgets/tinted_button.dart';
import '../widgets/tos_modal.dart';
import 'onboarding_screen.dart';

part 'verification/verification_views.dart';
part 'verification/manual_verification_views.dart';

class VerificationScreen extends StatefulWidget {
  final String? initialPlatform;
  final bool isLinkMode;

  const VerificationScreen({
    super.key,
    this.initialPlatform,
    this.isLinkMode = false,
  });

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final VRChatService _vrchatService = VRChatService();
  final TOSService _tosService = TOSService();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _totpController = TextEditingController();
  final TextEditingController _pairCodeController = TextEditingController();

  bool _isLoading = false;
  bool _isVerified = false;
  bool _showTotpField = false;
  List<String> _twoFactorTypes = const [];
  bool _isAgeVerified = false;
  bool _showTOSModal = false;
  String _errorMessage = '';
  String _statusMessage = '';
  VerificationMethod? _selectedMethod;
  int _manualVerificationStep = 0;
  AuthData? _authData;
  String _galleryUrl = '';
  String _verificationToken = '';
  DateTime? _selectedDate;
  Map<String, dynamic>? _lookedUpAccount;
  bool _isLookingUp = false;
  String? _activePlatform;
  Timer? _pollTimer;
  bool _isPollInFlight = false;
  bool _isFriend = true;
  bool _friendCheckDone = false;
  bool _tokenCopied = false;
  Timer? _copiedResetTimer;

  @override
  void initState() {
    super.initState();
    _activePlatform = widget.initialPlatform;
    if (_activePlatform == 'resonite') {
      _selectedMethod = VerificationMethod.manual;
    }
    _initializeService();
  }

  @override
  void dispose() {
    _stopManualPolling();
    _copiedResetTimer?.cancel();
    _usernameController.dispose();
    _passwordController.dispose();
    _totpController.dispose();
    _pairCodeController.dispose();
    super.dispose();
  }

  void _stopManualPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _isPollInFlight = false;
  }

  Future<void> _initializeService() async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'Initializing...';
    });

    try {
      try {
        await _vrchatService.initialize();
      } catch (e) {
        developer.log(
          'Non-fatal error initializing VRChat client: $e',
          name: 'VerificationScreen',
        );
      }

      final isStoredAgeVerified = await _vrchatService.loadAgeVerified();
      if (isStoredAgeVerified) {
        setState(() {
          _isAgeVerified = true;
        });
        developer.log(
          'User is already age verified from storage',
          name: 'VerificationScreen',
        );
      }

      AuthData? authData;
      final primaryAuth = await _vrchatService.loadAuthData();
      final secondaryAuth = await _vrchatService.loadAuthDataSecondary();

      if (widget.isLinkMode && widget.initialPlatform != null) {
        final targetPlatform = widget.initialPlatform;
        if (targetPlatform == 'resonite') {
          if (primaryAuth != null && primaryAuth.userId.startsWith('U-')) {
            authData = primaryAuth;
          } else if (secondaryAuth != null &&
              secondaryAuth.userId.startsWith('U-')) {
            authData = secondaryAuth;
          }
        } else {
          if (primaryAuth != null && !primaryAuth.userId.startsWith('U-')) {
            authData = primaryAuth;
          } else if (secondaryAuth != null &&
              !secondaryAuth.userId.startsWith('U-')) {
            authData = secondaryAuth;
          }
        }
      } else {
        authData = primaryAuth ?? secondaryAuth;
      }

      if (authData != null) {
        if (authData.ageVerified && !_isAgeVerified) {
          setState(() {
            _isAgeVerified = true;
          });
          await _vrchatService.setAgeVerified(true);
        }

        setState(() {
          _statusMessage = 'Checking verification status...';
        });

        final isVerified = await _vrchatService.checkVerificationStatus(
          authData,
        );

        if (isVerified) {
          setState(() {
            _isVerified = true;
            _authData = authData;
            _galleryUrl = 'https://gallevr.app/?auth=${authData!.accessKey}';
          });

          await _checkTOSStatus();
        }
      }
    } catch (e) {
      developer.log(
        'Error initializing verification service: $e',
        name: 'VerificationScreen',
      );
    } finally {
      setState(() {
        _isLoading = false;
        _statusMessage = '';
      });
    }
  }

  Future<void> _login() async {
    if (_usernameController.text.isEmpty || _passwordController.text.isEmpty) {
      setState(() {
        _errorMessage = 'Please enter username and password';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _statusMessage = 'Logging in...';
    });

    try {
      if (_showTotpField && _totpController.text.isEmpty) {
        setState(() {
          _errorMessage = 'Please enter your 2FA code';
          _isLoading = false;
        });
        return;
      }

      final loginResult = await _vrchatService.login(
        username: _usernameController.text,
        password: _passwordController.text,
        totpCode: _showTotpField ? _totpController.text : null,
      );

      if (loginResult.success) {
        setState(() {
          _statusMessage = 'Verifying with VRChat...';
        });

        final verificationResult = await _vrchatService
            .startAutomaticVerification(
              ageVerified: _isAgeVerified,
              onProgress: (message) {
                setState(() {
                  _statusMessage = message;
                });
              },
            );

        if (verificationResult.success && verificationResult.authData != null) {
          await _vrchatService.saveAuthData(verificationResult.authData!);

          final isVerified = await _vrchatService.checkVerificationStatus(
            verificationResult.authData!,
          );

          if (isVerified) {
            await _markAsVerified(verificationResult.authData!);
          } else {
            await Future.delayed(const Duration(seconds: 2));
            final retryVerified = await _vrchatService.checkVerificationStatus(
              verificationResult.authData!,
            );

            if (retryVerified) {
              await _markAsVerified(verificationResult.authData!);
            } else {
              setState(() {
                _errorMessage =
                    'Verification status check failed. Please try logging out and verifying again.';
              });
            }
          }
        } else {
          setState(() {
            _errorMessage =
                verificationResult.errorMessage ?? 'Verification failed';
          });
        }
      } else if (loginResult.requiresTwoFactor) {
        final isEmail = loginResult.isEmailOtp;
        final wasAlreadyShowing = _showTotpField;
        setState(() {
          _showTotpField = true;
          _twoFactorTypes = loginResult.twoFactorTypes;
          _errorMessage =
              wasAlreadyShowing
                  ? (loginResult.errorMessage ?? 'Invalid 2FA code')
                  : isEmail
                  ? 'Enter the 6-digit code sent to your email'
                  : 'Enter the 6-digit code from your authenticator app';
        });
      } else {
        setState(() {
          _errorMessage = loginResult.errorMessage ?? 'Authentication failed';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
        _statusMessage = '';
      });
    }
  }

  Future<void> _submitPairCode() async {
    final code = _pairCodeController.text.replaceAll(RegExp(r'\s+'), '');
    if (code.length < 6) {
      setState(() {
        _errorMessage = 'Please enter the full 6-digit code.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _statusMessage = 'Pairing with device...';
    });

    try {
      final authData = await _vrchatService.pairWithCode(
        code,
        saveAsPrimary: !widget.isLinkMode,
      );

      if (authData != null) {
        await _markAsVerified(authData);
      } else {
        setState(() {
          _errorMessage =
              'Invalid or expired pairing code. Please check and try again.';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Connection error. Check internet and try again.';
      });
    } finally {
      setState(() {
        _isLoading = false;
        _statusMessage = '';
      });
    }
  }

  Future<void> _markAsVerified(AuthData baseAuth) async {
    AuthData finalAuth = baseAuth;
    try {
      final fetched = await _vrchatService.fetchMe(
        baseAuth,
        saveToStorage: false,
      );
      if (fetched != null) {
        finalAuth = fetched;
      }
    } catch (e) {
      developer.log(
        'Failed to fetch identity detail post-verifying: $e',
        name: 'VerificationScreen',
      );
    }

    final saved =
        widget.isLinkMode
            ? await _vrchatService.saveAuthDataSecondary(finalAuth)
            : await _vrchatService.saveAuthData(finalAuth);
    if (!saved) {
      if (mounted) {
        setState(() {
          if (_selectedMethod == VerificationMethod.manual) {
            _manualVerificationStep = 0;
          }
          _errorMessage =
              'Could not save your login locally. Check folder permissions or antivirus settings and try again.';
        });
      }
      return;
    }
    await AppServiceManager().refreshAuth();
    await _vrchatService.setAgeVerified(true);

    if (mounted) {
      setState(() {
        _isVerified = true;
        _authData = finalAuth;
        _galleryUrl = 'https://gallevr.app/?auth=${finalAuth.accessKey}';
      });
    }

    await _checkTOSStatus();
  }

  Future<void> _startManualVerification() async {
    if (_lookedUpAccount == null) return;

    if (!_isAgeVerified) {
      if (_selectedDate == null || !_isOver13()) {
        setState(() {
          _errorMessage = 'Please select your date of birth (must be 13+).';
        });
        return;
      }
      setState(() {
        _isAgeVerified = true;
      });
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final lookupId =
          (_lookedUpAccount?['id'] ??
                  _lookedUpAccount?['userId'] ??
                  _usernameController.text.trim())
              .toString();
      final verificationResult = await _vrchatService.startManualVerification(
        lookupId,
        ageVerified: _isAgeVerified,
      );

      if (verificationResult.success && verificationResult.authData != null) {
        if (widget.isLinkMode) {
          await _vrchatService.saveAuthDataSecondary(
            verificationResult.authData!,
          );
        } else {
          await _vrchatService.saveAuthData(verificationResult.authData!);
        }

        if (!mounted) return;
        setState(() {
          _manualVerificationStep = 2;
          _authData = verificationResult.authData;
          _verificationToken = verificationResult.verificationToken ?? '';
          _friendCheckDone = false;
          _isFriend = true;
        });

        _checkFriendStatusQuietly(lookupId);
        _startManualPolling(verificationResult.authData!);
      } else {
        setState(() {
          _errorMessage =
              verificationResult.errorMessage ??
              'Something went wrong starting verification. Try again.';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Something went wrong starting verification. Try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _statusMessage = '';
        });
      }
    }
  }

  Future<void> _checkFriendStatusQuietly(String lookupId) async {
    try {
      var id = lookupId;
      if (_activePlatform == 'resonite' && !id.startsWith('U-')) {
        id = 'U-$id';
      }
      final friend = await _vrchatService.checkFriendStatus(id);
      if (mounted) {
        setState(() {
          _isFriend = friend;
          _friendCheckDone = true;
        });
      }
    } catch (_) {}
  }

  void _startManualPolling(AuthData pendingAuth) {
    _stopManualPolling();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!mounted || _isPollInFlight) return;
      _isPollInFlight = true;
      try {
        final verified = await _vrchatService.checkVerificationStatus(
          pendingAuth,
          forceRefresh: true,
        );
        if (verified && mounted) {
          _stopManualPolling();
          setState(() {
            _manualVerificationStep = 3;
          });
          await Future.delayed(const Duration(milliseconds: 1200));
          if (mounted) {
            await _markAsVerified(pendingAuth);
          }
        }
      } catch (_) {
      } finally {
        _isPollInFlight = false;
      }
    });
  }

  Future<void> _performAccountLookup() async {
    final text = _usernameController.text.trim();
    if (text.isEmpty || _isLookingUp) return;

    setState(() {
      _isLookingUp = true;
      _errorMessage = '';
      _lookedUpAccount = null;
    });

    try {
      final platform = _activePlatform ?? 'vrchat';
      final account = await _vrchatService.lookupAccount(
        text,
        platform: platform,
      );
      if (!mounted) return;
      setState(() {
        _lookedUpAccount = account;
        if (account != null) {
          _manualVerificationStep = 1;
        } else {
          _errorMessage =
              platform == 'resonite'
                  ? 'No Resonite account found with that name. Check spelling and try again.'
                  : 'Could not find this VRChat user. Check spelling or use their User ID.';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage =
              _activePlatform == 'resonite'
                  ? 'No Resonite account found with that name. Check spelling and try again.'
                  : 'Could not find this VRChat user. Check spelling or use their User ID.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLookingUp = false;
        });
      }
    }
  }

  bool _isOver13() {
    if (_selectedDate == null) return false;

    final now = DateTime.now();
    final difference = now.difference(_selectedDate!);
    final age = difference.inDays ~/ 365;
    return age >= 13;
  }

  void _showDatePicker() async {
    final initialDate = DateTime.now().subtract(const Duration(days: 365 * 13));
    final firstDate = DateTime.now().subtract(const Duration(days: 365 * 100));
    final lastDate = DateTime.now();

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Select your date of birth',
      cancelText: 'Cancel',
      confirmText: 'Confirm',
    );

    if (pickedDate != null) {
      setState(() {
        _selectedDate = pickedDate;
        if (!_isOver13()) {
          _errorMessage = 'You must be at least 13 years old to use this app.';
        } else {
          _errorMessage = '';
        }
      });
    }
  }

  Future<void> _checkTOSStatus() async {
    try {
      final needsToAcceptTOS = await _tosService.needsToAcceptTOS();

      if (needsToAcceptTOS && mounted) {
        setState(() {
          _showTOSModal = true;
        });
      }
    } catch (e) {
      developer.log(
        'Error checking TOS status: $e',
        name: 'VerificationScreen',
      );
    }
  }

  void _handleTOSAccept() {
    setState(() {
      _showTOSModal = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Terms of Service accepted. You can now use the app.'),
      ),
    );
  }

  void _handleTOSDecline() {
    setState(() {
      _showTOSModal = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'You can still use the app, but some features may be limited.',
        ),
        duration: Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        toolbarHeight: 64,
        title: Text(
          _activePlatform == null
              ? 'Link Account'
              : _activePlatform == 'resonite'
              ? 'Resonite Verification'
              : 'VRChat Verification',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            letterSpacing: -0.4,
          ),
        ),
        backgroundColor: AppTheme.chromeColor,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.headerBorderColor),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _handleBackNavigation,
        ),
      ),
      body: Stack(
        children: [
          _isVerified
              ? _buildVerifiedView()
              : Stack(
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isPicker =
                          _activePlatform == null || _selectedMethod == null;
                      final isManual =
                          _selectedMethod == VerificationMethod.manual;
                      final double contentMaxWidth =
                          _activePlatform == null
                              ? 960
                              : _selectedMethod == null
                              ? 820
                              : isManual
                              ? 480
                              : 560;
                      return SingleChildScrollView(
                        padding: EdgeInsets.symmetric(
                          horizontal: constraints.maxWidth > 640 ? 32 : 16,
                          vertical: 24,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: (constraints.maxHeight - 48).clamp(
                              0.0,
                              double.infinity,
                            ),
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: contentMaxWidth,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_activePlatform == null)
                                    _buildPlatformPickerView(
                                      constraints.maxWidth > 720,
                                    )
                                  else if (_selectedMethod == null)
                                    _buildMethodSelectionLanding(
                                      constraints.maxWidth > 640,
                                    )
                                  else if (_selectedMethod ==
                                      VerificationMethod.pairCode)
                                    _buildPairCodeVerificationView()
                                  else if (_selectedMethod ==
                                      VerificationMethod.automatic)
                                    _buildAutomaticVerificationView()
                                  else
                                    _buildManualVerificationView(),
                                  if (isPicker) const SizedBox(height: 32),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  if (_isLoading &&
                      _selectedMethod != VerificationMethod.manual)
                    Container(
                      color: Colors.black.withValues(alpha: 0.6),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: AppTheme.modalDecoration,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(
                                color: AppTheme.brandPurple,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _statusMessage.isNotEmpty
                                    ? _statusMessage
                                    : 'Processing...',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppTheme.bodyTextColor,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),

          if (_showTOSModal)
            TOSModal(
              onAccept: _handleTOSAccept,
              onDecline: _handleTOSDecline,
              title: 'Terms of Service',
            ),
        ],
      ),
    );
  }

  void _handleBackNavigation() {
    _stopManualPolling();
    if (_selectedMethod == VerificationMethod.manual &&
        _manualVerificationStep > 0 &&
        _manualVerificationStep < 3) {
      setState(() {
        _manualVerificationStep = _manualVerificationStep == 2 ? 1 : 0;
        _errorMessage = '';
      });
      return;
    }

    if (_activePlatform == 'resonite' && _selectedMethod != null) {
      if (widget.initialPlatform == null) {
        setState(() {
          _selectedMethod = null;
          _activePlatform = null;
          _manualVerificationStep = 0;
          _lookedUpAccount = null;
          _errorMessage = '';
        });
      } else if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const OnboardingScreen()),
        );
      }
    } else if (_selectedMethod != null) {
      setState(() {
        _selectedMethod = null;
        _manualVerificationStep = 0;
        _lookedUpAccount = null;
        _errorMessage = '';
      });
    } else if (_activePlatform != null && widget.initialPlatform == null) {
      setState(() {
        _activePlatform = null;
      });
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const OnboardingScreen()),
      );
    }
  }

  void _update(VoidCallback fn) => setState(fn);
}
