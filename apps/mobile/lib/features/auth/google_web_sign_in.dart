/// Google's web button on the sign-in form (NKgsw01).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/auth/google_web_button.dart';
import '../../core/design/app_tokens.dart';
import 'session_controller.dart';

/// Shows [button] once Google's script is in, and signs in with the token it
/// hands back.
class GoogleWebSignInButton extends ConsumerStatefulWidget {
  const GoogleWebSignInButton({required this.button, super.key});

  final GoogleWebButton button;

  @override
  ConsumerState<GoogleWebSignInButton> createState() =>
      _GoogleWebSignInButtonState();
}

class _GoogleWebSignInButtonState extends ConsumerState<GoogleWebSignInButton> {
  /// Room kept while the script loads, so the form does not jump.
  static const double _height = 44;

  /// The widths Google's button accepts.
  static const double _minWidth = 200;
  static const double _maxWidth = 400;

  late final StreamSubscription<Result<String>> _tokens;
  late final Future<Result<void>> _ready;

  @override
  void initState() {
    super.initState();
    _tokens = widget.button.idTokens.listen(_onToken);
    _ready = widget.button.prepare();
  }

  void _onToken(Result<String> picked) {
    final SessionController session = ref.read(
      sessionControllerProvider.notifier,
    );
    switch (picked) {
      case Ok<String>(:final value):
        unawaited(session.signInWithGoogleToken(value));
      case Err<String>(:final error):
        session.reportGoogleFailure(error);
    }
  }

  @override
  void dispose() {
    unawaited(_tokens.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Result<void>>(
      future: _ready,
      builder: (BuildContext context, AsyncSnapshot<Result<void>> snapshot) {
        final Result<void>? ready = snapshot.data;
        if (ready == null) return const SizedBox(height: _height);
        if (ready.isErr) {
          return Text(
            'تعذّر تحميل زر Google. حدّث الصفحة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.tokens.textSecondary),
          );
        }
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) => Center(
            child: widget.button.build(
              constraints.maxWidth.clamp(_minWidth, _maxWidth),
            ),
          ),
        );
      },
    );
  }
}
