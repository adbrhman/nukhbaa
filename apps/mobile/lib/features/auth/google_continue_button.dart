/// The "Continue with Google" button, the same on Android and on the web
/// (NKgac02): the app's outlined button with the G on the right.
library;

import 'package:flutter/material.dart';

import '../../core/design/app_sizes.dart';

class GoogleContinueButton extends StatelessWidget {
  const GoogleContinueButton({required this.onPressed, super.key});

  /// Null while a sign-in is running.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // Right to left whatever the locale: the G sits on the right.
    return Directionality(
      textDirection: TextDirection.rtl,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.g_mobiledata_rounded, size: AppSizes.iconXl),
        label: const Text('المتابعة بحساب Google'),
      ),
    );
  }
}
