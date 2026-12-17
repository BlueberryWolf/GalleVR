part of '../onboarding_screen.dart';

extension _OnboardingSetupSteps on _OnboardingScreenState {
  Widget _buildVRChatLoggingStep(Size size, bool isSmallScreen) {
    return _buildStepContainer(
      SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isSmallScreen ? 24 : 40,
            vertical: 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(height: size.height * 0.05),

              Text(
                'VRChat Logging',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: size.height * 0.04),

              _buildLoggingCard(),

              if (!_isVRChatLoggingEnabled) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.tint(AppTheme.warningColor, 0.10),
                    borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                    border: Border.all(
                      color: AppTheme.warningColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: AppTheme.warningColor,
                        size: 20,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'VRChat full logging is required to process and organize your photos. Please enable it to continue.',
                          style: TextStyle(
                            color: AppTheme.bodyTextColor,
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              SizedBox(height: size.height * 0.05),

              Row(
                children: [
                  Expanded(
                    child: TintedButton.neutral(
                      onPressed: _previousStep,
                      label: 'Back',
                      height: 48,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child:
                        _isVRChatLoggingEnabled
                            ? TintedButton(
                              onPressed: _nextStep,
                              label: 'Next',
                              color: _brandPurple,
                              height: 48,
                            )
                            : TintedButton.neutral(
                              onPressed: _showSkipLoggingDialog,
                              label: 'Skip Logging',
                              height: 48,
                            ),
                  ),
                ],
              ),
              if (!_isVRChatLoggingEnabled) ...[
                const SizedBox(height: 12),
                const Text(
                  'Full logging is recommended for photo tagging',
                  style: TextStyle(
                    color: AppTheme.secondaryTextColor,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoggingCard() {
    final accentColor =
        _isVRChatLoggingEnabled ? AppTheme.successColor : _brandPurple;

    return AppCard(
      padding: const EdgeInsets.all(24),
      accent: _isVRChatLoggingEnabled ? AppTheme.successColor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isVRChatLoggingEnabled
                    ? Icons.check_circle_rounded
                    : Icons.settings_rounded,
                color: accentColor,
                size: 24,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'VRChat Full Logging',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Without VRChat full logging enabled, GalleVR cannot process your photos or extract metadata like world names and player lists.',
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppTheme.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 14),
          _buildBenefitItem(
            'Required for automatic world name detection',
            iconColor: accentColor,
          ),
          _buildBenefitItem(
            'Required for player tagging in photos',
            iconColor: accentColor,
          ),
          _buildBenefitItem(
            'Required for enhanced search capabilities',
            iconColor: accentColor,
          ),
          const SizedBox(height: 20),
          if (!_isVRChatLoggingEnabled)
            TintedButton(
              onPressed: _isEnablingLogging ? null : _enableVRChatLogging,
              label: 'Enable Full Logging',
              color: _brandPurple,
              width: double.infinity,
              height: 44,
              loading: _isEnablingLogging,
            )
          else if (_isVRChatRunning && _justEnabledLogging)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      color: AppTheme.successColor,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Full logging enabled',
                      style: TextStyle(
                        color: AppTheme.successColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.tint(AppTheme.warningColor, 0.10),
                    borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                    border: Border.all(
                      color: AppTheme.warningColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: AppTheme.warningColor,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'VRChat is running. Please restart the game for logging to take effect.',
                          style: TextStyle(
                            color: AppTheme.bodyTextColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            const Row(
              children: [
                Icon(Icons.check_circle_outline, color: AppTheme.successColor),
                SizedBox(width: 8),
                Text(
                  'Full logging enabled',
                  style: TextStyle(
                    color: AppTheme.successColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildWindowsSettingsStep(Size size, bool isSmallScreen) {
    return _buildStepContainer(
      SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isSmallScreen ? 24 : 40,
            vertical: 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(height: size.height * 0.05),

              Text(
                'Windows Settings',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: size.height * 0.04),

              _buildWindowsSettingsCard(),

              SizedBox(height: size.height * 0.05),

              Row(
                children: [
                  Expanded(
                    child: TintedButton.neutral(
                      onPressed: _previousStep,
                      label: 'Back',
                      height: 48,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TintedButton(
                      onPressed: _nextStep,
                      label: 'Next',
                      color: _brandPurple,
                      height: 48,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWindowsSettingsCard() {
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.settings_rounded, color: _brandPurple, size: 24),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Application Behavior',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Configure how GalleVR behaves on your Windows system:',
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppTheme.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 16),

          _buildCustomSwitchRow(
            title: 'Minimize to System Tray',
            subtitle: 'Keep GalleVR running in the background when closed',
            value: _minimizeToTray,
            onChanged: (value) {
              _update(() {
                _minimizeToTray = value;
              });
            },
          ),

          _buildCustomSwitchRow(
            title: 'Start with Windows',
            subtitle: 'Automatically launch GalleVR on system startup',
            value: _startWithWindows,
            onChanged: (value) {
              _update(() {
                _startWithWindows = value;
              });
            },
          ),

          const SizedBox(height: 12),
          const Text(
            'Note: You can change these settings later in the app settings.',
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: AppTheme.secondaryTextColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsCard() {
    final accentColor =
        _permissionsGranted ? AppTheme.successColor : _brandPurple;

    return AppCard(
      padding: const EdgeInsets.all(24),
      accent: _permissionsGranted ? AppTheme.successColor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _permissionsGranted
                    ? Icons.check_circle_rounded
                    : Icons.folder_rounded,
                color: accentColor,
                size: 24,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Storage Permissions',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'GalleVR needs access to your photos and documents to organize your VRChat photos.',
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppTheme.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 20),
          if (!_permissionsGranted)
            TintedButton(
              onPressed: _isLoading ? null : _requestPermissions,
              label: 'Grant Permissions',
              color: _brandPurple,
              width: double.infinity,
              height: 44,
              loading: _isLoading,
            )
          else
            const Row(
              children: [
                Icon(Icons.check_circle_outline, color: AppTheme.successColor),
                SizedBox(width: 8),
                Text(
                  'Permissions granted',
                  style: TextStyle(
                    color: AppTheme.successColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildNonWindowsLoggingStep(Size size, bool isSmallScreen) {
    return _buildStepContainer(
      SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isSmallScreen ? 24 : 40,
            vertical: 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(height: size.height * 0.05),

              Text(
                'VRChat Logging',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: size.height * 0.04),

              _buildNonWindowsLoggingCard(),

              if (!_isLogsDirectoryAvailable && !_isCheckingLogsDirectory) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.tint(AppTheme.warningColor, 0.10),
                    borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                    border: Border.all(
                      color: AppTheme.warningColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: AppTheme.warningColor,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          Platform.isAndroid
                              ? 'VRChat logging is off. You must enable logging in VRChat settings first, and then restart VRChat for logging to take effect before you can continue.'
                              : 'Please enable VRChat full logging to continue setup.',
                          style: const TextStyle(
                            color: AppTheme.bodyTextColor,
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              SizedBox(height: size.height * 0.05),

              Row(
                children: [
                  Expanded(
                    child: TintedButton.neutral(
                      onPressed: _previousStep,
                      label: 'Back',
                      height: 48,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child:
                        _isLogsDirectoryAvailable
                            ? TintedButton(
                              onPressed: _nextStep,
                              label: 'Next',
                              color: _brandPurple,
                              height: 48,
                            )
                            : TintedButton.neutral(
                              onPressed: _showSkipLoggingDialog,
                              label: 'Skip Logging',
                              height: 48,
                            ),
                  ),
                ],
              ),

              if (!_isLogsDirectoryAvailable && !_isCheckingLogsDirectory) ...[
                const SizedBox(height: 12),
                const Text(
                  'Full logging is recommended for photo tagging',
                  style: TextStyle(
                    color: AppTheme.secondaryTextColor,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNonWindowsLoggingCard() {
    final accentColor =
        _isLogsDirectoryAvailable ? AppTheme.successColor : _brandPurple;

    return AppCard(
      padding: const EdgeInsets.all(24),
      accent: _isLogsDirectoryAvailable ? AppTheme.successColor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isLogsDirectoryAvailable
                    ? Icons.check_circle_rounded
                    : _isCheckingLogsDirectory
                    ? Icons.refresh_rounded
                    : Icons.settings_rounded,
                color: accentColor,
                size: 24,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'VRChat Full Logging',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'GalleVR needs VRChat\'s full logging enabled to extract detailed information about photos.',
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppTheme.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 12),
          _buildBenefitItem(
            'Enables automatic world name detection',
            iconColor: accentColor,
          ),
          _buildBenefitItem(
            'Enables player tagging in photos',
            iconColor: accentColor,
          ),
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceBase,
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              border: Border.all(color: AppTheme.cardBorderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: _brandPurple,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Manual Setup Required',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'To enable full logging in VRChat:',
                  style: TextStyle(
                    color: AppTheme.bodyTextColor,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                _buildInstructionStep(1, 'Open VRChat & go to Settings'),
                _buildInstructionStep(2, 'Navigate to the Debug tab'),
                _buildInstructionStep(3, 'Set Logging to "Full"'),
                _buildInstructionStep(4, 'Restart VRChat'),
                const SizedBox(height: 12),
                TintedButton(
                  onPressed:
                      _isCheckingLogsDirectory ? null : _recheckLogsDirectory,
                  label: 'Check Again',
                  color: _brandPurple,
                  width: double.infinity,
                  dense: true,
                  loading: _isCheckingLogsDirectory,
                ),
              ],
            ),
          ),

          if (_isLogsDirectoryAvailable)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: AppTheme.successColor,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Full logging detected',
                    style: TextStyle(
                      color: AppTheme.successColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInstructionStep(int step, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$step.',
              style: const TextStyle(
                color: _brandPurple,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppTheme.bodyTextColor,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
