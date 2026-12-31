library;

import 'dart:async';

import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter/material.dart';
import '../design/app_motion.dart';

/// A figure whose digits roll to the new value. Still on first build and
/// when the system asks for reduced motion.
class AppRollingNumber extends StatelessWidget {
  const AppRollingNumber(this.value, {super.key, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Directionality(
    // Digits read left to right in Arabic too.
    textDirection: TextDirection.ltr,
    child: AnimatedFlipCounter(
      value: value,
      textStyle: style,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.lazy,
      curve: AppMotion.emphasizedOut,
    ),
  );
}

/// A copy button that answers with a check where the finger is.
class AppCopyButton extends StatefulWidget {
  const AppCopyButton({
    super.key,
    required this.onCopy,
    required this.tooltip,
    required this.color,
  });

  final Future<void> Function() onCopy;
  final String tooltip;
  final Color color;

  @override
  State<AppCopyButton> createState() => _AppCopyButtonState();
}

class _AppCopyButtonState extends State<AppCopyButton> {
  Timer? _reset;
  bool _copied = false;

  Future<void> _copy() async {
    await widget.onCopy();
    if (!mounted) return;
    _reset?.cancel();
    setState(() => _copied = true);
    _reset = Timer(const Duration(milliseconds: 1500), () {
      setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: widget.tooltip,
    onPressed: _copy,
    icon: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.fast,
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: Icon(
        _copied ? Icons.check_rounded : Icons.copy_outlined,
        key: ValueKey<bool>(_copied),
        color: widget.color,
      ),
    ),
  );
}

/// Shrinks its child slightly while it is held. [builder] hands the callback
/// to the child's InkWell.onHighlightChanged.
class AppPressScale extends StatefulWidget {
  const AppPressScale({super.key, required this.builder});

  final Widget Function(ValueChanged<bool> onHighlight) builder;

  @override
  State<AppPressScale> createState() => _AppPressScaleState();
}

class _AppPressScaleState extends State<AppPressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _down && !MediaQuery.disableAnimationsOf(context) ? 0.97 : 1,
    duration: AppMotion.instant,
    curve: AppMotion.emphasizedOut,
    child: widget.builder((down) => setState(() => _down = down)),
  );
}
