library;

import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import '../../core/auth/biometric_unlock.dart';
import '../../core/auth/google_id_token_source.dart';
import '../../core/auth/google_web_button.dart';
import '../../core/auth/remembered_password.dart';
import '../../core/design/app_radius.dart';
import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_motion.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/app_text_field.dart';
import '../../l10n/app_localizations.dart';
import '../update/update_gate.dart';
import 'app_lock.dart';
import 'consent_box.dart';
import 'google_web_sign_in.dart';
import 'name_setup_screen.dart' show isTwoPartDisplayName;
import 'session_controller.dart';
import 'password_reset_screen.dart';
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
  final TextEditingController _nameController = TextEditingController();

  /// The second of the two name fields (2026-11-03): the real family
  /// name, or the father's name.
  final TextEditingController _familyController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  bool _isRegister = false;

  /// The sign-up consent (rules, privacy, 18+); asked before an account
  /// is created, so before any content exists (script 224).
  bool _consent = false;
  String? _consentError;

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
    final String? saved = email.isEmpty || kIsWeb
        ? null
        : await ref.read(rememberedPasswordStoreProvider).passwordFor(email);
    if (!mounted || _lookedUp != email) return;
    setState(() {
      _savedPassword = saved;
      _remember = saved != null;
      _showSaved = false;
    });
  }

  /// The "تذكرني" box: on the sign-in tab, with a password kept for this
  /// e-mail, the first tap shows it (after the fingerprint, when the phone
  /// has one) and fills the field; otherwise it ticks or unticks the box.
  Future<void> _onRememberTap() async {
    final String? saved = _savedPassword;
    if (!_isRegister && saved != null && !_showSaved) {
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
    _nameController.dispose();
    _familyController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _submit(SessionState current) {
    if (current is SessionAuthenticating) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isRegister && !_consent) {
      setState(() => _consentError = consentRequiredMessage);
      return;
    }
    unawaited(
      _isRegister
          ? ref
                .read(sessionControllerProvider.notifier)
                .register(
                  displayName:
                      '${_nameController.text.trim()} '
                      '${_familyController.text.trim()}',
                  email: _emailController.text.trim(),
                  password: _passwordController.text,
                  remember: _remember && !kIsWeb,
                )
          : ref
                .read(sessionControllerProvider.notifier)
                .signInWithCredentials(
                  email: _emailController.text.trim(),
                  password: _passwordController.text,
                  remember: _remember && !kIsWeb,
                ),
    );
  }

  void _setMode(bool toRegister) {
    if (_isRegister == toRegister) return;
    ref.read(sessionControllerProvider.notifier).clearFailure();
    _confirmPasswordController.clear();
    _nameController.clear();
    _familyController.clear();
    setState(() {
      _isRegister = toRegister;
      _showSaved = false;
      _consent = false;
      _consentError = null;
    });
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
    // A new account waiting for its email confirmation is not a mistake:
    // the form moves to signing in, with the email kept, and the line reads
    // as news rather than an error (audit M-01).
    final bool awaitingConfirmation = failure?.code == _confirmationRequired;
    ref.listen<AsyncValue<SessionState>>(sessionControllerProvider, (_, next) {
      final SessionState? state = next.value;
      if (_isRegister &&
          state is SessionFailed &&
          state.error.code == _confirmationRequired) {
        _passwordController.clear();
        _confirmPasswordController.clear();
        setState(() => _isRegister = false);
      }
    });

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
                            _AuthModeTabs(
                              isRegister: _isRegister,
                              enabled: !inFlight,
                              onChanged: _setMode,
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            Text(
                              _isRegister ? l10n.registerTitle : l10n.signIn,
                              key: const Key('signIn.title'),
                              textAlign: TextAlign.center,
                              style: text.headlineSmall?.copyWith(
                                color: tokens.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              _isRegister
                                  ? l10n.signUpSubtitle
                                  : l10n.signInSubtitle,
                              textAlign: TextAlign.center,
                              style: text.bodyMedium?.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            if (_isRegister) ...[
                              const _RulesBox(),
                              const SizedBox(height: AppSpacing.xl),
                            ],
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
                            if (_isRegister) ...[
                              // Two fields, the real first name and the real
                              // family name (2026-11-03); the server checks
                              // the joined name.
                              AppTextField(
                                fieldKey: const Key('signIn.nameField'),
                                controller: _nameController,
                                enabled: !inFlight,
                                label: l10n.firstName,
                                hint: l10n.firstNameHint,
                                prefixIcon: Icons.person_outline,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.givenName],
                                validator: (String? value) =>
                                    (value == null || value.trim().isEmpty)
                                    ? l10n.firstNameRequired
                                    : null,
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              AppTextField(
                                fieldKey: const Key('signIn.familyNameField'),
                                controller: _familyController,
                                enabled: !inFlight,
                                label: l10n.familyName,
                                hint: l10n.familyNameHint,
                                prefixIcon: Icons.badge_outlined,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.familyName],
                                validator: (String? value) =>
                                    (value == null || value.trim().isEmpty)
                                    ? l10n.familyNameRequired
                                    : !isTwoPartDisplayName(
                                        '${_nameController.text} $value',
                                      )
                                    ? l10n.displayNameTwoPart
                                    : null,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                l10n.realNameNote,
                                key: const Key('signIn.realNameNote'),
                                style: text.bodySmall?.copyWith(
                                  color: tokens.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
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
                              textInputAction: _isRegister
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              autofillHints: [
                                _isRegister
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              onFieldSubmitted: _isRegister
                                  ? null
                                  : (_) => _submit(session),
                              // A new password is 8 characters, as on the
                              // reset screen; signing in accepts any, so an
                              // older, shorter password still works (L-01).
                              validator: (String? value) =>
                                  (value == null || value.trim().isEmpty)
                                  ? l10n.passwordRequired
                                  : (_isRegister && value.length < 8)
                                  ? l10n.passwordTooShort
                                  : null,
                            ),
                            if (!kIsWeb)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: _RememberBox(
                                  checked: _remember,
                                  enabled: !inFlight,
                                  label: l10n.rememberMe,
                                  onTap: () => unawaited(_onRememberTap()),
                                ),
                              ),
                            if (!_isRegister) ...[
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
                                              builder: (_) =>
                                                  PasswordResetScreen(
                                                    initialEmail:
                                                        _emailController.text
                                                            .trim(),
                                                  ),
                                            ),
                                          );
                                        },
                                  child: Text(l10n.forgotPassword),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            if (_isRegister) ...[
                              const SizedBox(height: AppSpacing.lg),
                              AppTextField(
                                fieldKey: const Key(
                                  'signIn.confirmPasswordField',
                                ),
                                controller: _confirmPasswordController,
                                enabled: !inFlight,
                                obscure: true,
                                label: l10n.confirmPassword,
                                prefixIcon: Icons.lock_outline,
                                textInputAction: TextInputAction.done,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                onFieldSubmitted: (_) => _submit(session),
                                validator: (String? value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return l10n.confirmPasswordRequired;
                                  }
                                  if (value != _passwordController.text) {
                                    return l10n.passwordMismatch;
                                  }
                                  return null;
                                },
                              ),
                            ],
                            if (_isRegister) ...[
                              const SizedBox(height: AppSpacing.md),
                              ConsentBox(
                                checked: _consent,
                                enabled: !inFlight,
                                errorText: _consentError,
                                onChanged: (bool value) => setState(() {
                                  _consent = value;
                                  if (value) _consentError = null;
                                }),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.xl),
                            AppButton(
                              key: const Key('signIn.submit'),
                              label: _isRegister
                                  ? l10n.createAccount
                                  : l10n.signIn,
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
                                .isSupported) ...[
                              const SizedBox(height: AppSpacing.md),
                              OutlinedButton.icon(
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
                                icon: const Icon(
                                  Icons.g_mobiledata_rounded,
                                  size: AppSizes.iconXl,
                                ),
                                label: const Text('المتابعة بحساب Google'),
                              ),
                            ],
                            // NKgsw01: the web build's own Google button.
                            if (ref.watch(googleWebButtonProvider)
                                case final GoogleWebButton webGoogle) ...[
                              const SizedBox(height: AppSpacing.md),
                              GoogleWebSignInButton(
                                key: const Key('signIn.googleWeb'),
                                button: webGoogle,
                              ),
                            ],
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

/// Segmented دخول/تسجيل switcher replacing the old link-style toggle button.
/// Ported from the legacy `.auth-tabs` markup; colors come entirely from
/// [AppTokens] so the new app's palette is unaffected.
class _AuthModeTabs extends StatelessWidget {
  const _AuthModeTabs({
    required this.isRegister,
    required this.enabled,
    required this.onChanged,
  });

  final bool isRegister;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // No fixed height: the tabs set it, 48 at least (UI-35). The 46px
    // container left them 40 tall inside its padding and border.
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs / 2),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _AuthModeTab(
              fieldKey: const Key('signIn.tabLogin'),
              label: AppLocalizations.of(context).authTabSignIn,
              selected: !isRegister,
              enabled: enabled,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _AuthModeTab(
              fieldKey: const Key('signIn.tabRegister'),
              label: AppLocalizations.of(context).authTabRegister,
              selected: isRegister,
              enabled: enabled,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthModeTab extends StatelessWidget {
  const _AuthModeTab({
    required this.fieldKey,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final Key fieldKey;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    return Material(
      key: fieldKey,
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppRadius.brSm,
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: AppMotion.tabSwitch,
          curve: AppMotion.standardCurve,
          alignment: Alignment.center,
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          decoration: BoxDecoration(
            color: selected ? tokens.primary : Colors.transparent,
            borderRadius: AppRadius.brSm,
          ),
          child: Text(
            label,
            style: text.labelLarge?.copyWith(
              color: selected ? tokens.onPrimary : tokens.textSecondary,
              fontWeight: FontWeight.w600,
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

/// "كيف تلعب؟" explainer shown on the register tab — ported from the legacy
/// `.rules-box` markup with the platform's current scoring copy.
class _RulesBox extends StatelessWidget {
  const _RulesBox();

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.checklist_rtl_rounded,
                size: AppSizes.iconMd,
                color: tokens.textPrimary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                l10n.rulesTitle,
                style: text.titleSmall?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.rulesTagline,
            style: text.bodySmall?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          _RuleItem(
            icon: Icons.sports_soccer_rounded,
            iconColor: tokens.textSecondary,
            label: l10n.rulesPredictMajorLeagues,
          ),
          const SizedBox(height: AppSpacing.sm),
          _RuleItem(
            icon: Icons.check_circle_rounded,
            iconColor: tokens.primary,
            label: l10n.rulesCorrectPrediction,
          ),
          const SizedBox(height: AppSpacing.sm),
          _RuleItem(
            icon: Icons.cancel_rounded,
            iconColor: tokens.textMuted,
            label: l10n.rulesWrongPrediction,
          ),
          const SizedBox(height: AppSpacing.sm),
          _RuleItem(
            icon: Icons.star_rounded,
            iconColor: tokens.gold,
            label: l10n.rulesDoubleMatch,
          ),
          const SizedBox(height: AppSpacing.sm),
          _RuleItem(
            icon: Icons.workspace_premium_rounded,
            iconColor: tokens.gold,
            label: l10n.rulesSoloExact,
          ),
          const SizedBox(height: AppSpacing.sm),
          _RuleItem(
            icon: Icons.sports_score_rounded,
            iconColor: tokens.textSecondary,
            label: l10n.rulesKnockout,
          ),
        ],
      ),
    );
  }
}

class _RuleItem extends StatelessWidget {
  const _RuleItem({
    required this.icon,
    required this.iconColor,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: AppSizes.iconSm, color: iconColor),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: text.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
        ),
      ],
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
