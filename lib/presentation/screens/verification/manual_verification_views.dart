part of '../verification_screen.dart';

extension _ManualVerificationViews on _VerificationScreenState {
  Widget _buildManualVerificationView() {
    final isResonite = _activePlatform == 'resonite';
    final accentColor =
        isResonite ? AppTheme.resoniteColor : AppTheme.primaryColor;

    return AppCard(
      padding: const EdgeInsets.all(24),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) {
          final slide = Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: slide, child: child),
          );
        },
        child: KeyedSubtree(
          key: ValueKey(_manualVerificationStep),
          child: switch (_manualVerificationStep) {
            0 => _buildManualFindAccountStep(isResonite, accentColor),
            1 => _buildManualConfirmStep(accentColor),
            2 => _buildManualVerifyStep(isResonite, accentColor),
            _ => _buildManualSuccessStep(),
          },
        ),
      ),
    );
  }

  Widget _buildManualFindAccountStep(bool isResonite, Color accentColor) {
    final canSearch = _usernameController.text.trim().isNotEmpty && !_isLookingUp;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Image.asset(
            isResonite
                ? 'assets/images/resonite_logo.png'
                : 'assets/images/VRChat_logo.png',
            width: 48,
            height: 48,
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          widget.isLinkMode ? 'Link Account' : 'Sign In',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isResonite
              ? 'Enter your Resonite display name.'
              : 'Enter your VRChat username to continue.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.secondaryTextColor,
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _usernameController,
          decoration: InputDecoration(
            hintText: isResonite ? 'e.g. BlueberryWolf' : 'VRChat Username',
          ),
          enabled: !_isLookingUp,
          textInputAction: TextInputAction.search,
          onChanged: (_) => _update(() {}),
          onSubmitted: (_) => _performAccountLookup(),
        ),
        if (_errorMessage.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.tint(AppTheme.errorColor, 0.12),
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              border: Border.all(
                color: AppTheme.errorColor.withValues(alpha: 0.30),
              ),
            ),
            child: Text(
              _errorMessage.split('\n').first,
              style: const TextStyle(
                color: AppTheme.errorTextColor,
                fontSize: 12,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Material(
              color: AppTheme.buttonColor,
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              child: InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: _handleBackNavigation,
                hoverColor: AppTheme.buttonHoverColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                    border: Border.all(color: AppTheme.buttonBorderColor),
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    size: 20,
                    color: AppTheme.secondaryTextColor,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TintedButton(
                onPressed: canSearch ? _performAccountLookup : null,
                label: 'Find Account',
                color: accentColor,
                height: 48,
                loading: _isLookingUp,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildManualConfirmStep(Color accentColor) {
    final displayName =
        (_lookedUpAccount?['displayName'] as String?) ?? 'Unknown Account';
    final handle =
        (_lookedUpAccount?['username'] as String?) ??
        (_lookedUpAccount?['userId'] as String?) ??
        (_lookedUpAccount?['id'] as String?) ??
        '';
    final avatarUrl = _lookedUpAccount?['avatarUrl'] as String?;
    final canContinue =
        !_isLoading &&
        (_isAgeVerified || (_selectedDate != null && _isOver13()));

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Found you?',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.surfaceBase,
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            border: Border.all(color: AppTheme.cardBorderColor),
          ),
          child: Column(
            children: [
              AvatarCircle(
                imageUrl: avatarUrl,
                size: 80,
                color: accentColor,
              ),
              const SizedBox(height: 12),
              Text(
                displayName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              if (handle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '@$handle',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.secondaryTextColor,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!_isAgeVerified) ...[
          const SizedBox(height: 16),
          InkWell(
            mouseCursor: SystemMouseCursors.click,
            borderRadius: BorderRadius.circular(AppTheme.radiusControl),
            onTap: _isLoading ? null : _showDatePicker,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
                  Expanded(
                    child: Text(
                      _selectedDate != null
                          ? '${_selectedDate!.month}/${_selectedDate!.day}/${_selectedDate!.year}'
                          : 'Date of Birth (13+)',
                      style: TextStyle(
                        color:
                            _selectedDate != null
                                ? Colors.white
                                : AppTheme.secondaryTextColor,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (_selectedDate != null)
                    Icon(
                      _isOver13()
                          ? Icons.check_circle_rounded
                          : Icons.error_rounded,
                      color:
                          _isOver13()
                              ? AppTheme.successColor
                              : AppTheme.errorTextColor,
                      size: 18,
                    ),
                ],
              ),
            ),
          ),
        ],
        if (_errorMessage.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.tint(AppTheme.errorColor, 0.12),
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              border: Border.all(
                color: AppTheme.errorColor.withValues(alpha: 0.30),
              ),
            ),
            child: Text(
              _errorMessage.split('\n').first,
              style: const TextStyle(
                color: AppTheme.errorTextColor,
                fontSize: 12,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              flex: 1,
              child: TintedButton.neutral(
                onPressed:
                    _isLoading
                        ? null
                        : () {
                          _update(() {
                            _manualVerificationStep = 0;
                            _lookedUpAccount = null;
                            _errorMessage = '';
                          });
                        },
                label: 'Not me',
                height: 48,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TintedButton(
                onPressed: canContinue ? _startManualVerification : null,
                label: widget.isLinkMode ? 'Yes, Link' : 'Yes, Sign In',
                color: accentColor,
                height: 48,
                loading: _isLoading,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildManualVerifyStep(bool isResonite, Color accentColor) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Verify Identity',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isResonite
              ? 'Send a message containing the code below to the GalleVR bot in Resonite.'
              : 'Change your VRChat status to the code below so the system knows it\'s really you.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.secondaryTextColor,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        _buildCopyBox(value: _verificationToken),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: accentColor,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              isResonite
                  ? 'Waiting for message...'
                  : 'Waiting for status update...',
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.bodyTextColor,
              ),
            ),
          ],
        ),
        if (_friendCheckDone && !_isFriend) ...[
          const SizedBox(height: 14),
          Text(
            isResonite
                ? 'Add GalleVR as a friend in Resonite if you aren\'t friends yet.'
                : 'Accept the friend request from GalleVR in VRChat if you aren\'t friends yet.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.secondaryTextColor,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildManualSuccessStep() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.check_rounded,
            size: 44,
            color: AppTheme.successColor,
          ),
          const SizedBox(height: 14),
          Text(
            widget.isLinkMode ? 'Account Linked!' : 'Success!',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.isLinkMode
                ? 'Your accounts are now linked.'
                : 'You are signed in.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: AppTheme.secondaryTextColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCopyBox({required String value}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0x66000000),
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        border: Border.all(color: AppTheme.cardBorderColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
                fontSize: 20,
                letterSpacing: 1.4,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AppTheme.radiusControl),
            child: InkWell(
              mouseCursor: SystemMouseCursors.click,
              hoverColor: AppTheme.buttonHoverColor,
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                _copiedResetTimer?.cancel();
                _update(() => _tokenCopied = true);
                _copiedResetTimer = Timer(const Duration(seconds: 2), () {
                  if (mounted) {
                    _update(() => _tokenCopied = false);
                  }
                });
              },
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  _tokenCopied
                      ? Icons.check_rounded
                      : Icons.content_copy_rounded,
                  size: 18,
                  color:
                      _tokenCopied
                          ? AppTheme.successColor
                          : AppTheme.secondaryTextColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
