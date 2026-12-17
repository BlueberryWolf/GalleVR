part of '../verification_screen.dart';

extension _VerificationViews on _VerificationScreenState {
  Widget _buildPlatformPickerView(bool isWide) {
    final cards = [
      _buildPickerTile(
        title: 'Instant Link Code',
        description: '6-digit code from the website',
        icon: Icons.flash_on_rounded,
        color: AppTheme.primaryColor,
        isGrid: isWide,
        onTap: () {
          _update(() {
            _selectedMethod = VerificationMethod.pairCode;
            _activePlatform = 'vrchat';
            _errorMessage = '';
          });
        },
      ),
      _buildPickerTile(
        title: 'VRChat',
        imageAsset: 'assets/images/VRChat_logo.png',
        color: AppTheme.brandPurpleDeep,
        isGrid: isWide,
        onTap: () {
          _update(() {
            _activePlatform = 'vrchat';
            _errorMessage = '';
          });
        },
      ),
      _buildPickerTile(
        title: 'Resonite',
        imageAsset: 'assets/images/resonite_logo.png',
        color: AppTheme.resoniteColor,
        isGrid: isWide,
        onTap: () {
          _stopManualPolling();
          _update(() {
            _activePlatform = 'resonite';
            _selectedMethod = VerificationMethod.manual;
            _manualVerificationStep = 0;
            _lookedUpAccount = null;
            _errorMessage = '';
          });
        },
      ),
    ];

    return Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          'Primary Platform',
          textAlign: isWide ? TextAlign.center : TextAlign.left,
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 28),
        if (isWide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 16),
                Expanded(child: cards[1]),
                const SizedBox(width: 16),
                Expanded(child: cards[2]),
              ],
            ),
          )
        else
          Column(
            children: [
              cards[0],
              const SizedBox(height: 14),
              cards[1],
              const SizedBox(height: 14),
              cards[2],
            ],
          ),
      ],
    );
  }

  Widget _buildMethodSelectionLanding(bool isWide) {
    final cards = [
      _buildPickerTile(
        title: 'Automatic Verification',
        description: 'Sign in once and verify your status automatically',
        icon: Icons.verified_user_rounded,
        color: AppTheme.brandPurpleDeep,
        isGrid: isWide,
        onTap: () {
          _update(() {
            _selectedMethod = VerificationMethod.automatic;
            _errorMessage = '';
          });
        },
      ),
      _buildPickerTile(
        title: 'Manual Verification',
        description: 'Add a verification code to your VRChat status yourself',
        icon: Icons.edit_note_rounded,
        color: AppTheme.accentPink,
        isGrid: isWide,
        onTap: () {
          _stopManualPolling();
          _update(() {
            _selectedMethod = VerificationMethod.manual;
            _manualVerificationStep = 0;
            _lookedUpAccount = null;
            _errorMessage = '';
          });
        },
      ),
    ];

    return Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          'Link VRChat',
          textAlign: isWide ? TextAlign.center : TextAlign.left,
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 28),
        if (isWide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 16),
                Expanded(child: cards[1]),
              ],
            ),
          )
        else
          Column(children: [cards[0], const SizedBox(height: 14), cards[1]]),
      ],
    );
  }

  Widget _buildPickerTile({
    required String title,
    String? description,
    IconData? icon,
    String? imageAsset,
    required Color color,
    required bool isGrid,
    required VoidCallback onTap,
  }) {
    if (!isGrid) {
      return _buildActionCard(
        title: title,
        description: description,
        icon: icon,
        imageAsset: imageAsset,
        color: color,
        onTap: onTap,
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        hoverColor: AppTheme.cardHoverColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            color: AppTheme.cardBackgroundColor,
            border: Border.all(color: AppTheme.cardBorderColor),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: Center(
                    child:
                        imageAsset != null
                            ? Image.asset(
                              imageAsset,
                              width: 52,
                              height: 52,
                              fit: BoxFit.contain,
                            )
                            : Icon(
                              icon ?? Icons.flash_on_rounded,
                              size: 42,
                              color: color,
                            ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                if (description != null && description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    description,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.secondaryTextColor,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPairCodeVerificationView() {
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.flash_on_rounded,
                color: AppTheme.brandPurple,
                size: 24,
              ),
              SizedBox(width: 12),
              Text(
                'Instant Pair Code',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Enter the 6-digit code shown on the website.',
            style: TextStyle(
              fontSize: 14,
              color: AppTheme.secondaryTextColor,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),

          if (_errorMessage.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppTheme.tint(AppTheme.errorColor, 0.12),
                border: Border.all(
                  color: AppTheme.errorColor.withValues(alpha: 0.35),
                ),
                borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppTheme.errorTextColor,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _errorMessage,
                      style: const TextStyle(
                        color: AppTheme.errorTextColor,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          TextField(
            controller: _pairCodeController,
            decoration: const InputDecoration(
              labelText: '6-Digit Code',
              prefixIcon: Icon(Icons.key_rounded),
              hintText: '123456',
            ),
            style: const TextStyle(
              fontSize: 20,
              letterSpacing: 4,
              fontWeight: FontWeight.w700,
            ),
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onChanged: (val) {
              if (val.length == 6) {
                FocusScope.of(context).unfocus();
                _submitPairCode();
              }
            },
          ),
          const SizedBox(height: 20),

          TintedButton(
            onPressed: _isLoading ? null : _submitPairCode,
            label: 'Pair Now',
            color: AppTheme.brandPurple,
            width: double.infinity,
            height: 48,
            loading: _isLoading,
          ),

          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: () {
                _update(() {
                  _selectedMethod = null;
                  _errorMessage = '';
                });
              },
              child: const Text(
                'Go Back',
                style: TextStyle(color: AppTheme.secondaryTextColor),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard({
    required String title,
    String? description,
    IconData? icon,
    String? imageAsset,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        hoverColor: AppTheme.cardHoverColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            color: AppTheme.cardBackgroundColor,
            border: Border.all(color: AppTheme.cardBorderColor),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child:
                        imageAsset != null
                            ? imageAsset.endsWith('.svg')
                                ? Icon(
                                  Icons.hub_rounded,
                                  size: 28,
                                  color: color,
                                )
                                : Image.asset(
                                  imageAsset,
                                  width: 36,
                                  height: 36,
                                  fit: BoxFit.contain,
                                )
                            : Icon(
                              icon ?? Icons.flash_on_rounded,
                              size: 28,
                              color: color,
                            ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      if (description != null && description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.secondaryTextColor,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppTheme.secondaryTextColor,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAutomaticVerificationView() {
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.verified_user_rounded,
                color: AppTheme.brandPurple,
                size: 24,
              ),
              SizedBox(width: 12),
              Text(
                'Automatic Verification',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _usernameController,
            decoration: const InputDecoration(
              labelText: 'Username or Email',
              prefixIcon: Icon(Icons.person_rounded),
            ),
            enabled: !_isLoading,
            onChanged: (_) {
              if (_showTotpField) {
                _update(() {
                  _showTotpField = false;
                  _twoFactorTypes = const [];
                  _totpController.clear();
                });
              }
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passwordController,
            decoration: const InputDecoration(
              labelText: 'Password',
              prefixIcon: Icon(Icons.lock_rounded),
            ),
            obscureText: true,
            enabled: !_isLoading,
            onChanged: (_) {
              if (_showTotpField) {
                _update(() {
                  _showTotpField = false;
                  _twoFactorTypes = const [];
                  _totpController.clear();
                });
              }
            },
          ),
          if (!_isAgeVerified) ...[
            const SizedBox(height: 20),
            const Divider(color: AppTheme.cardBorderColor),
            const SizedBox(height: 12),
            const Text(
              'Age Verification',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'You must be at least 13 years old. Please enter your date of birth:',
              style: TextStyle(
                color: AppTheme.secondaryTextColor,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 14),
            InkWell(
              mouseCursor: SystemMouseCursors.click,
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              onTap: _isLoading ? null : _showDatePicker,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceBase,
                  border: Border.all(color: AppTheme.buttonBorderColor),
                  borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 18,
                      color: AppTheme.secondaryTextColor,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _selectedDate != null
                          ? '${_selectedDate!.month}/${_selectedDate!.day}/${_selectedDate!.year}'
                          : 'Select Date',
                      style: TextStyle(
                        color:
                            _selectedDate != null
                                ? Colors.white
                                : AppTheme.secondaryTextColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_selectedDate != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    _isOver13() ? Icons.check_circle : Icons.error,
                    color:
                        _isOver13()
                            ? AppTheme.successColor
                            : AppTheme.errorTextColor,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _isOver13() ? 'Age verified' : 'Must be at least 13',
                    style: TextStyle(
                      color:
                          _isOver13()
                              ? AppTheme.successColor
                              : AppTheme.errorTextColor,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ],
          if (_showTotpField) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _totpController,
              decoration: InputDecoration(
                labelText:
                    _twoFactorTypes
                                .map((e) => e.toLowerCase())
                                .contains('emailotp') &&
                            !_twoFactorTypes
                                .map((e) => e.toLowerCase())
                                .contains('totp')
                        ? 'Email 2FA Code'
                        : 'Authenticator 2FA Code',
                hintText:
                    _twoFactorTypes
                                .map((e) => e.toLowerCase())
                                .contains('emailotp') &&
                            !_twoFactorTypes
                                .map((e) => e.toLowerCase())
                                .contains('totp')
                        ? '6-digit code from your email'
                        : '6-digit code or recovery code',
                prefixIcon: const Icon(Icons.security_rounded),
              ),
              keyboardType:
                  _twoFactorTypes
                          .map((e) => e.toLowerCase())
                          .contains('otp')
                      ? TextInputType.text
                      : TextInputType.number,
              enabled: !_isLoading,
            ),
          ],
          if (_errorMessage.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.tint(AppTheme.errorColor, 0.12),
                borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                border: Border.all(
                  color: AppTheme.errorColor.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                _errorMessage.split('\n').first,
                style: const TextStyle(
                  color: AppTheme.errorTextColor,
                  fontSize: 13,
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          TintedButton(
            onPressed:
                _isLoading
                    ? null
                    : () {
                      if (!_isAgeVerified) {
                        if (_selectedDate == null || !_isOver13()) {
                          _update(() {
                            _errorMessage =
                                'Please complete age verification first.';
                          });
                          return;
                        }
                        _update(() {
                          _isAgeVerified = true;
                        });
                      }
                      _login();
                    },
            label: _showTotpField ? 'Verify Code' : 'Sign In',
            color: AppTheme.brandPurple,
            icon: Icons.login_rounded,
            width: double.infinity,
            height: 48,
            loading: _isLoading,
          ),
        ],
      ),
    );
  }

  Widget _buildVerifiedView() {
    final displayName =
        _lookedUpAccount?['displayName'] ??
        _vrchatService.currentUser?.displayName ??
        _authData?.displayName ??
        'User';

    final avatarUrl = _lookedUpAccount?['avatarUrl'] ?? _authData?.avatarUrl;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 700;

        final avatarWidget = AvatarCircle(
          imageUrl: avatarUrl,
          size: isWide ? 100 : 76,
          color: AppTheme.successColor,
          fallbackIcon: Icons.verified_user_rounded,
        );

        final nameAndStatus = Column(
          crossAxisAlignment:
              isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            Text(
              displayName,
              textAlign: isWide ? TextAlign.left : TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: isWide ? 24 : 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
          ],
        );

        final actions = Column(
          crossAxisAlignment:
              isWide ? CrossAxisAlignment.end : CrossAxisAlignment.center,
          children: [
            _buildModernButton(
              onPressed: () {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => const HomeScreen()),
                  (route) => false,
                );
              },
              icon: Icons.dashboard_customize_rounded,
              label: 'Go to Dashboard',
              color: AppTheme.brandPurple,
            ),
          ],
        );

        final profileBanner = AppCard(
          padding: EdgeInsets.all(isWide ? 28 : 20),
          child:
              isWide
                  ? Row(
                    children: [
                      avatarWidget,
                      const SizedBox(width: 24),
                      Expanded(child: nameAndStatus),
                      actions,
                    ],
                  )
                  : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      avatarWidget,
                      const SizedBox(height: 12),
                      nameAndStatus,
                      const SizedBox(height: 20),
                      actions,
                    ],
                  ),
        );

        final qrCard = AppCard(
          padding: EdgeInsets.all(isWide ? 32 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.qr_code_scanner_rounded,
                    color: AppTheme.brandPurple,
                    size: 24,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Mobile Access',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              BlurrableQrCode(
                revealedData: _galleryUrl,
                blurredData:
                    'https://i.redd.it/zch4bwo7q4zb1.gif', // secret message for sillies who try to unblur someone's QR code >:3
                initiallyRevealed: false,
                onVisibilityChanged: (_) {},
                size: 200,
              ),
            ],
          ),
        );

        final isTwoColumn = constraints.maxWidth >= 900;
        final horizontalPad =
            isWide
                ? ((constraints.maxWidth - 1200) / 2).clamp(
                  28.0,
                  double.infinity,
                )
                : 16.0;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPad,
            vertical: isWide ? 24 : 16,
          ),
          child:
              isTwoColumn
                  ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: profileBanner),
                      const SizedBox(width: 24),
                      SizedBox(width: 340, child: qrCard),
                    ],
                  )
                  : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [profileBanner, const SizedBox(height: 24), qrCard],
                  ),
        );
      },
    );
  }

  Widget _buildModernButton({
    required VoidCallback? onPressed,
    required String label,
    required Color color,
    required IconData icon,
  }) {
    return TintedButton(
      onPressed: onPressed,
      label: label,
      color: color,
      icon: icon,
    );
  }
}
