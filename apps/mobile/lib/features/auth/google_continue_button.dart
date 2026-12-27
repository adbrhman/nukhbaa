/// The app's "Continue with Google" button, drawn like the one Google renders
/// on the web (NKgac01): the coloured G, and the last account's name and
/// e-mail when this phone has one.
library;

import 'package:flutter/material.dart';

import '../../core/auth/remembered_google_account.dart';
import '../../core/design/app_radius.dart';
import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';

/// Google's brand colours; the same in both themes, as on the web.
const Color _blue = Color(0xFF1A73E8);
const Color _onBlue = Color(0xFFFFFFFF);
const Color _avatar = Color(0xFF9C27B0);

class GoogleContinueButton extends StatelessWidget {
  const GoogleContinueButton({
    required this.account,
    required this.onPressed,
    super.key,
  });

  /// The last account that signed in with Google here, if any.
  final RememberedGoogleAccount? account;

  /// Null while a sign-in is running.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final RememberedGoogleAccount? known = account;
    final TextStyle? title = text.titleSmall?.copyWith(color: _onBlue);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Material(
        color: _blue,
        borderRadius: AppRadius.brXs,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.controlMd),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs / 2),
              // Right to left whatever the locale: the G sits on the left.
              child: Row(
                textDirection: TextDirection.rtl,
                children: [
                  if (known != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    CircleAvatar(
                      radius: AppSizes.iconSm,
                      backgroundColor: _avatar,
                      child: Text(
                        known.name.characters.first.toUpperCase(),
                        textScaler: TextScaler.noScaling,
                        style: title,
                      ),
                    ),
                  ],
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: known == null
                        ? Text(
                            'المتابعة بحساب Google',
                            textAlign: TextAlign.center,
                            style: title,
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            textDirection: TextDirection.rtl,
                            children: [
                              Text(
                                'المواصلة باسم ${known.name}',
                                textDirection: TextDirection.rtl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: title,
                              ),
                              Row(
                                textDirection: TextDirection.rtl,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      known.email,
                                      textDirection: TextDirection.ltr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodySmall?.copyWith(
                                        color: _onBlue,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: AppSizes.iconXs,
                                    color: _onBlue,
                                  ),
                                ],
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    width: AppSizes.controlSm,
                    height: AppSizes.controlSm,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: _onBlue,
                      borderRadius: AppRadius.brXs,
                    ),
                    child: const CustomPaint(
                      size: Size.square(AppSizes.iconMd),
                      painter: _GoogleMark(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The four-colour G, from Google's 48x48 sign-in artwork.
class _GoogleMark extends CustomPainter {
  const _GoogleMark();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    final Paint paint = Paint()..isAntiAlias = true;
    canvas.drawPath(
      Path()
        ..moveTo(24, 9.5)
        ..cubicTo(27.54, 9.5, 30.71, 10.72, 33.21, 13.1)
        ..lineTo(40.06, 6.25)
        ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
        ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
        ..lineTo(10.54, 19.41)
        ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5)
        ..close(),
      paint..color = const Color(0xFFEA4335),
    );
    canvas.drawPath(
      Path()
        ..moveTo(46.98, 24.55)
        ..cubicTo(46.98, 22.98, 46.83, 21.46, 46.6, 20)
        ..lineTo(24, 20)
        ..lineTo(24, 29.02)
        ..lineTo(36.94, 29.02)
        ..cubicTo(36.36, 31.98, 34.68, 34.5, 32.16, 36.2)
        ..lineTo(39.89, 42.2)
        ..cubicTo(44.4, 38.02, 46.98, 31.84, 46.98, 24.55)
        ..close(),
      paint..color = const Color(0xFF4285F4),
    );
    canvas.drawPath(
      Path()
        ..moveTo(10.53, 28.59)
        ..cubicTo(10.05, 27.14, 9.77, 25.6, 9.77, 24)
        ..cubicTo(9.77, 22.4, 10.04, 20.86, 10.53, 19.41)
        ..lineTo(2.55, 13.22)
        ..cubicTo(0.92, 16.46, 0, 20.12, 0, 24)
        ..cubicTo(0, 27.88, 0.92, 31.54, 2.56, 34.78)
        ..lineTo(10.53, 28.59)
        ..close(),
      paint..color = const Color(0xFFFBBC05),
    );
    canvas.drawPath(
      Path()
        ..moveTo(24, 48)
        ..cubicTo(30.48, 48, 35.93, 45.87, 39.89, 42.19)
        ..lineTo(32.16, 36.19)
        ..cubicTo(30.01, 37.64, 27.24, 38.49, 24, 38.49)
        ..cubicTo(17.74, 38.49, 12.43, 34.27, 10.53, 28.58)
        ..lineTo(2.55, 34.77)
        ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48)
        ..close(),
      paint..color = const Color(0xFF34A853),
    );
  }

  @override
  bool shouldRepaint(_GoogleMark oldDelegate) => false;
}
