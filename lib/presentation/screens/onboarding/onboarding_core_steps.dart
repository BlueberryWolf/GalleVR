part of '../onboarding_screen.dart';

extension _OnboardingCoreSteps on _OnboardingScreenState {
  Widget _buildWelcomeStep(Size size, bool isSmallScreen) {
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

              FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.2),
                    end: Offset.zero,
                  ).animate(_slideAnimation),
                  child: Center(
                    child: Image.asset(
                      'assets/images/logo.png',
                      height: 120,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),

              SizedBox(height: size.height * 0.04),

              FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.2),
                    end: Offset.zero,
                  ).animate(_slideAnimation),
                  child: Column(
                    children: [
                      Text(
                        'Welcome to GalleVR',
                        style: Theme.of(
                          context,
                        ).textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: -1.0,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Your VR photos, organized and accessible',
                        style: TextStyle(
                          fontSize: 16,
                          color: AppTheme.secondaryTextColor,
                          height: 1.5,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),

              SizedBox(height: size.height * 0.05),

              FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.3),
                    end: Offset.zero,
                  ).animate(_slideAnimation),
                  child: AppCard(
                    child: Column(
                      children: [
                        _buildFeatureRow(
                          icon: Icons.photo_library_rounded,
                          iconColor: AppTheme.iconPhotos,
                          title: 'Organize Your VR Memories',
                          description:
                              'GalleVR automatically sorts your VRChat photos by world, friends, and more.',
                        ),
                        const Divider(
                          height: 1,
                          color: AppTheme.cardBorderColor,
                        ),
                        _buildFeatureRow(
                          icon: Icons.search_rounded,
                          iconColor: AppTheme.iconFeed,
                          title: 'Find Photos Instantly',
                          description:
                              'No more endless scrolling through folders with VR controllers.',
                        ),
                        const Divider(
                          height: 1,
                          color: AppTheme.cardBorderColor,
                        ),
                        _buildFeatureRow(
                          icon: Icons.shield_rounded,
                          iconColor: AppTheme.iconPlayers,
                          title: 'Private & Secure',
                          description:
                              'Your photos stay private unless you choose to share them.',
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              SizedBox(height: size.height * 0.05),

              FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.3),
                    end: Offset.zero,
                  ).animate(_slideAnimation),
                  child: TintedButton(
                    onPressed: _nextStep,
                    label: 'Get Started',
                    appendIcon: Icons.arrow_forward_rounded,
                    color: _brandPurple,
                    width: double.infinity,
                    height: 48,
                  ),
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionsStep(Size size, bool isSmallScreen) {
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
                'Storage Permissions',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: size.height * 0.04),

              _buildPermissionsCard(),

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
                      onPressed: _permissionsGranted ? _nextStep : null,
                      label: 'Next',
                      color: _brandPurple,
                      height: 48,
                      loading: _isLoading,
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

  Widget _buildConnectionStep(Size size, bool isSmallScreen) {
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
                'Unlock the Full Experience',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'GalleVR is your personal and social VR hub',
                style: TextStyle(
                  fontSize: 16,
                  color: AppTheme.secondaryTextColor,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: size.height * 0.05),

              AppCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.public_rounded,
                          color: _brandPurple,
                          size: 24,
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Web & Social Features',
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
                      'Linking your VRChat account unlocks the core GalleVR experience:',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: AppTheme.secondaryTextColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildBenefitItem(
                      'Private by Default: You control your photos',
                    ),
                    _buildBenefitItem(
                      'Social Feed: See what your friends are up to',
                    ),
                    _buildBenefitItem(
                      'Profiles: Showcase your favorite VR moments',
                    ),
                    _buildBenefitItem(
                      'Advanced Sorting: By world, friends, and more',
                    ),
                    _buildBenefitItem(
                      'Access Anywhere: Browse gallery anywhere',
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Ready to link your VRChat account?',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Note: Linking will NOT automatically sync existing photos. Your gallery remains 100% private until shared.',
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: AppTheme.secondaryTextColor,
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: size.height * 0.05),

              TintedButton(
                onPressed: _proceedToWebConnection,
                label: 'Link VRChat Account',
                appendIcon: Icons.link_rounded,
                color: _brandPurple,
                width: double.infinity,
                height: 48,
              ),

              const SizedBox(height: 12),

              TintedButton.neutral(
                onPressed: _previousStep,
                label: 'Back',
                width: double.infinity,
                height: 48,
              ),

              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                height: 44,
                child: TextButton(
                  onPressed: _showSkipConnectionDialog,
                  child: const Text('Continue without Linking'),
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBenefitItem(String text, {Color? iconColor}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            color: iconColor ?? _brandPurple,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppTheme.bodyTextColor,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppTheme.secondaryTextColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinishStep(Size size, bool isSmallScreen) {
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
              SizedBox(height: size.height * 0.1),
              const Icon(
                Icons.check_rounded,
                color: AppTheme.successColor,
                size: 56,
              ),
              const SizedBox(height: 20),
              Text(
                'Setup Complete!',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              const Text(
                'You\'re all set to start using GalleVR. Your VR memories are ready to be organized.',
                style: TextStyle(
                  fontSize: 16,
                  color: AppTheme.secondaryTextColor,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              if (!_isVRChatLoggingEnabled && !Platform.isWindows) ...[
                const SizedBox(height: 24),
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
                          'World detection and tagging are disabled because logging is off.',
                          style: TextStyle(
                            color: AppTheme.bodyTextColor,
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: size.height * 0.08),
              TintedButton(
                onPressed: _finishOnboarding,
                label:
                    _wantsToLinkAccount
                        ? 'Link Account & Start'
                        : 'Start Using GalleVR',
                appendIcon: Icons.arrow_forward_rounded,
                color: _brandPurple,
                width: double.infinity,
                height: 48,
              ),
              const SizedBox(height: 14),
              TextButton(
                onPressed: _previousStep,
                child: const Text('Back to Review Settings'),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomSwitchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppTheme.cardBorderColor)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onChanged != null ? () => onChanged(!value) : null,
          hoverColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppTheme.textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppTheme.secondaryTextColor,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                AppSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
