library;

import 'dart:async';

import 'package:flutter/material.dart';
import '../design/app_motion.dart';

/// A block that grows and shrinks as it folds; a device that asks for less
/// motion gets the new size at once.
class AppFoldSize extends StatelessWidget {
  const AppFoldSize({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          duration: AppMotion.expand,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: child,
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
