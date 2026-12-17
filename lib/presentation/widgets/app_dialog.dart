import 'dart:ui';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'tinted_button.dart';

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x99000000),
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, __) => builder(context),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: const Cubic(0.16, 1, 0.3, 1),
        reverseCurve: Curves.easeOut,
      );
      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 10 * curved.value,
          sigmaY: 10 * curved.value,
        ),
        child: FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String? subMessage,
  IconData? icon,
  Color iconColor = AppTheme.brandPurple,
  String confirmLabel = 'Confirm',
  String? cancelLabel = 'Cancel',
  Color confirmColor = AppTheme.brandPurple,
  bool barrierDismissible = true,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder:
        (context) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(24),
                decoration: AppTheme.modalDecoration,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: iconColor, size: 24),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              color: AppTheme.textColor,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      message,
                      style: const TextStyle(
                        color: AppTheme.bodyTextColor,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    if (subMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        subMessage,
                        style: const TextStyle(
                          color: AppTheme.secondaryTextColor,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (cancelLabel != null) ...[
                          TintedButton.neutral(
                            onPressed: () => Navigator.of(context).pop(false),
                            label: cancelLabel,
                            dense: true,
                          ),
                          const SizedBox(width: 10),
                        ],
                        TintedButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          label: confirmLabel,
                          color: confirmColor,
                          dense: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
  );

  return result ?? false;
}
