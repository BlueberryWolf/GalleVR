import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/app_theme.dart';
import 'tinted_button.dart';

class BlurrableQrCode extends StatefulWidget {
  final String revealedData;
  final String blurredData;
  final double size;
  final bool initiallyRevealed;
  final Function(bool isRevealed)? onVisibilityChanged;

  const BlurrableQrCode({
    super.key,
    required this.revealedData,
    required this.blurredData,
    this.size = 200,
    this.initiallyRevealed = false,
    this.onVisibilityChanged,
  });

  @override
  State<BlurrableQrCode> createState() => _BlurrableQrCodeState();
}

class _BlurrableQrCodeState extends State<BlurrableQrCode> {
  late bool _isRevealed;

  @override
  void initState() {
    super.initState();
    _isRevealed = widget.initiallyRevealed;
  }

  void _toggleVisibility() {
    setState(() {
      _isRevealed = !_isRevealed;
    });

    widget.onVisibilityChanged?.call(_isRevealed);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppTheme.radiusControl),
            boxShadow: const [
              BoxShadow(
                color: Color(0x4D000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.all(10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusTag),
            child: Stack(
              alignment: Alignment.center,
              children: [
                QrImageView(
                  data: widget.revealedData,
                  version: QrVersions.auto,
                  size: widget.size,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Colors.black,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Colors.black,
                  ),
                  backgroundColor: Colors.white,
                ),
                if (!_isRevealed)
                  BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      width: widget.size,
                      height: widget.size,
                      color: Colors.white.withValues(alpha: 0.1),
                      child: Center(
                        child: ElevatedButton.icon(
                          onPressed: _toggleVisibility,
                          icon: const Icon(
                            Icons.visibility_rounded,
                            size: 18,
                          ),
                          label: const Text('Reveal QR Code'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xE616161E),
                            foregroundColor: Colors.white,
                            side: const BorderSide(
                              color: AppTheme.buttonBorderColor,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppTheme.radiusControl,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: const Cubic(0.16, 1, 0.3, 1),
          child:
              _isRevealed
                  ? Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: TintedButton.neutral(
                      onPressed: _toggleVisibility,
                      icon: Icons.visibility_off_rounded,
                      label: 'Hide QR Code',
                      dense: true,
                    ),
                  )
                  : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
