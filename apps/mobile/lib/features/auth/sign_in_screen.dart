library;

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import '../../core/auth/biometric_unlock.dart';
import '../../core/auth/google_id_token_source.dart';
import '../../core/auth/google_web_redirect.dart';
import '../../core/auth/remembered_password.dart';
import '../../core/design/app_radius.dart';
import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/app_text_field.dart';
import '../../l10n/app_localizations.dart';
import '../update/update_gate.dart';
import 'app_lock.dart';
import 'google_continue_button.dart';
import 'password_reset_screen.dart';
import 'rules_screen.dart';
import 'session_controller.dart';
import 'session_state.dart';
import 'widgets/account_menu.dart';

/// The brand logo shown in the sign-in header (declared in pubspec.yaml).
const String kBrandLogoAsset = 'assets/branding/nukhbaa_logo.png';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  // NKsgn03a: signing in only; a new account is made by Google.
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  /// "تذكرني": keep the password on this phone after signing in.
  bool _remember = false;

  /// The password this phone keeps for the typed e-mail, if any.
  String? _savedPassword;

  /// Whether that kept password is shown under the field.
  bool _showSaved = false;

  /// The e-mail [_savedPassword] was looked up for.
  String _lookedUp = '';

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_onEmailChanged);
  }

  /// Looks up the password this phone keeps for the typed e-mail; one kept
  /// ticks "تذكرني", as it was left.
  Future<void> _onEmailChanged() async {
    final String email = rememberedEmailKey(_emailController.text);
    if (email == _lookedUp) return;
    _lookedUp = email;
    final String? saved = email.isEmpty
        ? null
        : await ref.read(rememberedPasswordStoreProvider).passwordFor(email);
    if (!mounted || _lookedUp != email) return;
    setState(() {
      _savedPassword = saved;
      _remember = saved != null;
      _showSaved = false;
    });
  }

  /// The "تذكرني" box: with a password kept for this e-mail, the first tap
  /// shows it (after the fingerprint, when the phone has one) and fills the
  /// field; otherwise it ticks or unticks the box.
  Future<void> _onRememberTap() async {
    final String? saved = _savedPassword;
    if (saved != null && !_showSaved) {
      final BiometricAuthenticator fingerprint = ref.read(
        biometricAuthenticatorProvider,
      );
      if (await fingerprint.isAvailable() &&
          !await fingerprint.authenticate(
            reason: 'ضع بصمتك لإظهار كلمة المرور',
          )) {
        return;
      }
      if (!mounted) return;
      setState(() {
        _passwordController.text = saved;
        _showSaved = true;
        _remember = true;
      });
      return;
    }
    setState(() {
      _remember = !_remember;
      if (!_remember) _showSaved = false;
    });
  }

  @override
  void dispose() {
    _emailController.removeListener(_onEmailChanged);
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit(SessionState current) {
    if (current is SessionAuthenticating) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    unawaited(
      ref
          .read(sessionControllerProvider.notifier)
          .signInWithCredentials(
            email: _emailController.text.trim(),
            password: _passwordController.text,
            remember: _remember,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<SessionState> asyncSession = ref.watch(
      sessionControllerProvider,
    );
    final SessionState session = asyncSession.value ?? const SessionUnknown();
    final bool inFlight =
        asyncSession.isLoading || session is SessionAuthenticating;
    final AppError? failure = session is SessionFailed ? session.error : null;
    // Android only: set by UpdateGate at launch, before sign-in. Shown here
    // too, so a player who cannot sign in (a forgotten password, a fix not
    // yet installed) can still update.
    final LatestBuildDto? update = ref.watch(pendingUpdateProvider);
    // An account still waiting for its email confirmation is not a mistake:
    // the line reads as news rather than an error (audit M-01).
    final bool awaitingConfirmation = failure?.code == _confirmationRequired;

    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: tokens.backgroundGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.xxl,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSizes.maxFormWidth,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _Header(),
                    const SizedBox(height: AppSpacing.xxl),
                    if (update != null) ...[
                      AccountMenuCard(
                        children: [
                          AccountMenuRow(
                            key: const Key('signIn.update'),
                            icon: Icons.system_update_outlined,
                            title: 'يتوفر تحديث جديد',
                            subtitle: 'اضغط لتحديث التطبيق الآن',
                            trailing: const Badge(),
                            onTap: () =>
                                unawaited(installUpdate(context, ref, update)),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: AppRadius.brXxl,
                        border: Border.all(color: tokens.border),
                        boxShadow: tokens.shadowLg,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.signIn,
                              key: const Key('signIn.title'),
                              textAlign: TextAlign.center,
                              style: text.headlineSmall?.copyWith(
                                color: tokens.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              l10n.signInSubtitle,
                              textAlign: TextAlign.center,
                              style: text.bodyMedium?.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            if (failure != null) ...[
                              _ErrorBanner(
                                key: Key(
                                  awaitingConfirmation
                                      ? 'signIn.infoBanner'
                                      : 'signIn.errorBanner',
                                ),
                                message: ErrorPresenter.message(failure),
                                info: awaitingConfirmation,
                              ),
                              const SizedBox(height: AppSpacing.lg),
                            ],
                            AppTextField(
                              fieldKey: const Key('signIn.emailField'),
                              controller: _emailController,
                              enabled: !inFlight,
                              label: l10n.email,
                              hint: l10n.emailHint,
                              prefixIcon: Icons.mail_outline,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              validator: (String? value) =>
                                  (value == null || value.trim().isEmpty)
                                  ? l10n.emailRequired
                                  : (isWellFormedEmail(value)
                                        ? null
                                        : l10n.emailInvalid),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            AppTextField(
                              fieldKey: const Key('signIn.passwordField'),
                              controller: _passwordController,
                              enabled: !inFlight,
                              obscure: true,
                              label: l10n.password,
                              prefixIcon: Icons.lock_outline,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submit(session),
                              // Signing in accepts any length, so an older,
                              // shorter password still works (L-01).
                              validator: (String? value) =>
                                  (value == null || value.trim().isEmpty)
                                  ? l10n.passwordRequired
                                  : null,
                            ),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: _RememberBox(
                                checked: _remember,
                                enabled: !inFlight,
                                label: l10n.rememberMe,
                                onTap: () => unawaited(_onRememberTap()),
                              ),
                            ),
                            if (_savedPassword != null && !_showSaved)
                              Text(
                                l10n.rememberShowPassword,
                                key: const Key('signIn.rememberHint'),
                                style: text.bodySmall?.copyWith(
                                  color: tokens.textMuted,
                                ),
                              ),
                            if (_showSaved && _savedPassword != null)
                              Text(
                                l10n.rememberedPassword(_savedPassword!),
                                key: const Key('signIn.savedPassword'),
                                style: text.bodySmall?.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                key: const Key('signIn.forgotPassword'),
                                onPressed: inFlight
                                    ? null
                                    : () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => PasswordResetScreen(
                                              initialEmail: _emailController
                                                  .text
                                                  .trim(),
                                            ),
                                          ),
                                        );
                                      },
                                child: Text(l10n.forgotPassword),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            const SizedBox(height: AppSpacing.xl),
                            AppButton(
                              key: const Key('signIn.submit'),
                              label: l10n.signIn,
                              loading: inFlight,
                              onPressed: inFlight
                                  ? null
                                  : () => _submit(session),
                            ),
                            if (ref.watch(fingerprintSignInProvider).value ??
                                false) ...[
                              const SizedBox(height: AppSpacing.md),
                              FilledButton.tonalIcon(
                                key: const Key('signIn.fingerprint'),
                                onPressed: inFlight
                                    ? null
                                    : () => unawaited(
                                        ref
                                            .read(
                                              sessionControllerProvider
                                                  .notifier,
                                            )
                                            .signInWithFingerprint()
                                            .whenComplete(() {
                                              if (mounted) {
                                                ref.invalidate(
                                                  fingerprintSignInProvider,
                                                );
                                              }
                                            }),
                                      ),
                                icon: const Icon(Icons.fingerprint_rounded),
                                label: const Text('الدخول بالبصمة'),
                              ),
                            ],
                            if (ref
                                    .watch(googleIdTokenSourceProvider)
                                    .isSupported ||
                                ref.watch(googleWebRedirectProvider) !=
                                    null) ...[
                              const SizedBox(height: AppSpacing.lg),
                              Text(
                                l10n.signInNewAccountHint,
                                key: const Key('signIn.newAccountHint'),
                                textAlign: TextAlign.center,
                                style: text.bodySmall?.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              GoogleContinueButton(
                                key: const Key('signIn.google'),
                                onPressed: inFlight
                                    ? null
                                    : () => unawaited(
                                        ref
                                            .read(
                                              sessionControllerProvider
                                                  .notifier,
                                            )
                                            .signInWithGoogle(),
                                      ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.sm),
                            TextButton(
                              key: const Key('signIn.rules'),
                              onPressed: inFlight
                                  ? null
                                  : () => unawaited(
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const RulesScreen(),
                                        ),
                                      ),
                                    ),
                              child: Text(l10n.rulesTitle),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The small "تذكرني" box at the lower corner of the password field.
class _RememberBox extends StatelessWidget {
  const _RememberBox({
    required this.checked,
    required this.enabled,
    required this.label,
    required this.onTap,
  });

  final bool checked;
  final bool enabled;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // One target, at least 48 px high, that says whether it is ticked.
    return Semantics(
      checked: checked,
      child: InkWell(
        key: const Key('signIn.remember'),
        onTap: enabled ? onTap : null,
        borderRadius: AppRadius.brButton,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.minTouchTarget,
            minWidth: AppSizes.minTouchTarget,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                checked
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: AppSizes.iconMd,
                color: checked ? tokens.primary : tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Column(
      children: [
        Container(
          key: const Key('signIn.brandLogo'),
          height: AppSizes.brandMark,
          width: AppSizes.brandMark,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: AppRadius.brXl,
            boxShadow: tokens.shadowMd,
          ),
          child: Image.asset(
            kBrandLogoAsset,
            fit: BoxFit.cover,
            semanticLabel: l10n.appTitle,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          l10n.appTitle,
          style: text.headlineMedium?.copyWith(
            color: tokens.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.tagline,
          style: text.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      ],
    );
  }
}

/// The code the server answers a new account awaiting its email
/// confirmation with.
const String _confirmationRequired = 'auth.confirmation_required';

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({super.key, required this.message, this.info = false});
  final String message;

  /// News, not a mistake: drawn in the success colours (audit M-01).
  final bool info;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    final Color tone = info ? tokens.success : tokens.error;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: info ? tokens.successContainer : tokens.errorContainer,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: tone.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            info ? Icons.mark_email_read_outlined : Icons.error_outline_rounded,
            color: tone,
            size: AppSizes.iconMd,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: text.bodySmall?.copyWith(color: tokens.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
