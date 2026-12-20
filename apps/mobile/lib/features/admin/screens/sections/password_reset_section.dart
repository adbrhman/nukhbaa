/// قسم «كلمة المرور» في لوحة المالك (السكربت 439، طلب المالك 2026-12-20):
/// المالك وحده يضع كلمة مرور مؤقتة لأي حساب فقد كلمته ولم يستطع استعادتها.
///
/// الخادم يولّد الكلمة ويضعها عند مزوّد الدخول، وتظهر هنا مرة واحدة فقط
/// ولا تُحفظ في التطبيق ولا في أي سجل. يسلّمها المالك لصاحب الحساب على
/// انفراد، ويطلب منه تغييرها بعد أول دخول. حسابات مقاعد المالك لا تُعاد
/// كلمتها من هنا (يستعيدها صاحبها بالبريد).
///
/// التبويب لمقاعد المالك وحدها (`is_owner` من `GET /me`)، والخادم يجيب
/// غيرها بمسار غير موجود.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/design/app_typography.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/providers.dart';
import '../../../auth/session_controller.dart';
import '../../../auth/session_state.dart';
import '../../widgets/admin_ui_kit.dart';

String _name(UserSummaryDto user) =>
    user.displayName.isEmpty ? (user.email ?? user.id) : user.displayName;

/// The owner admin's "password" tab.
class PasswordResetSection extends ConsumerStatefulWidget {
  /// Creates the section.
  const PasswordResetSection({super.key});

  @override
  ConsumerState<PasswordResetSection> createState() =>
      _PasswordResetSectionState();
}

class _PasswordResetSectionState extends ConsumerState<PasswordResetSection> {
  final TextEditingController _search = TextEditingController();
  List<UserSummaryDto>? _found;
  bool _searching = false;
  String? _busyId;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final String query = _search.text.trim();
    if (query.isEmpty) {
      setState(() => _error = 'اكتب اسماً أو بريداً أولاً');
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    final Result<UserListDto> result = await ref
        .read(adminApiProvider)
        .listUsers(search: query, limit: 20);
    if (!mounted) return;
    setState(() {
      _searching = false;
      switch (result) {
        case Ok<UserListDto>(:final value):
          _found = value.users;
        case Err<UserListDto>(:final error):
          _error = ErrorPresenter.message(error);
      }
    });
  }

  Future<void> _reset(UserSummaryDto user) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        key: const Key('admin.password.confirm'),
        title: const Text('إعادة تعيين كلمة المرور'),
        content: Text(
          'ستُولَّد كلمة مرور مؤقتة جديدة لحساب «${_name(user)}»، وتتوقف '
          'كلمته الحالية عن العمل. تظهر الجديدة مرة واحدة فقط.',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('admin.password.cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('admin.password.go'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('إعادة التعيين'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busyId = user.id;
      _error = null;
    });
    final Result<OwnerPasswordResetDto> result = await ref
        .read(adminApiProvider)
        .resetAccountPassword(user.id);
    if (!mounted) return;
    setState(() => _busyId = null);
    switch (result) {
      case Ok<OwnerPasswordResetDto>(:final value):
        await _showPassword(user, value);
      case Err<OwnerPasswordResetDto>(:final error):
        setState(() => _error = ErrorPresenter.message(error));
    }
  }

  /// Shows the password once; it lives only in this dialog's widgets.
  Future<void> _showPassword(
    UserSummaryDto user,
    OwnerPasswordResetDto issued,
  ) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialog) => AlertDialog(
        key: const Key('admin.password.result'),
        title: const Text('كلمة المرور المؤقتة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(issued.email ?? _name(user)),
            const SizedBox(height: AppSpacing.sm),
            SelectableText(
              issued.password,
              key: const Key('admin.password.value'),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: AppFontSize.s22,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'تظهر مرة واحدة فقط. أرسلها لصاحب الحساب على انفراد، واطلب '
              'منه تغييرها بعد أول دخول. لا تستعملها لحساب آخر.',
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('admin.password.copy'),
            onPressed: () => unawaited(
              Clipboard.setData(ClipboardData(text: issued.password)),
            ),
            child: const Text('نسخ'),
          ),
          FilledButton(
            key: const Key('admin.password.done'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('تم'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // The owner never offers himself; the server refuses any owner seat.
    final String? me = switch (ref.watch(sessionControllerProvider).value) {
      SessionAuthenticated(:final user) => user.userId,
      _ => null,
    };
    final String? error = _error;
    final List<UserSummaryDto>? found = _found;
    return ListView(
      key: const Key('admin.password.list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: <Widget>[
        const AdminSectionHeader(
          title: 'استعادة كلمة المرور',
          subtitle:
              'للاعب الذي فقد كلمة مروره ولم يستطع استعادتها: ابحث عن '
              'حسابه وولّد له كلمة مؤقتة تسلّمها له على انفراد. هذا القسم '
              'لك وحدك، وحسابات المالك لا تُعاد كلمتها من هنا.',
        ),
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AdminTextField(
                key: const Key('admin.password.searchField'),
                controller: _search,
                hint: 'الاسم أو البريد',
                prefixIcon: Icons.search_rounded,
                enabled: !_searching,
              ),
              const SizedBox(height: AppSpacing.sm),
              AdminSecondaryButton(
                key: const Key('admin.password.search'),
                label: 'بحث',
                icon: Icons.search_rounded,
                loading: _searching,
                onPressed: _searching ? null : () => unawaited(_find()),
              ),
              if (error != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  error,
                  key: const Key('admin.password.error'),
                  style: TextStyle(color: tokens.errorText),
                ),
              ],
              if (found != null && found.isEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'لا يوجد لاعب بهذا الاسم أو البريد',
                  key: Key('admin.password.none'),
                ),
              ],
              for (final UserSummaryDto user
                  in found ?? const <UserSummaryDto>[])
                if (user.id != me)
                  _AccountRow(
                    key: Key('admin.password.found.${user.id}'),
                    user: user,
                    busy: _busyId == user.id,
                    onPressed: _busyId != null
                        ? null
                        : () => unawaited(_reset(user)),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    super.key,
    required this.user,
    required this.busy,
    required this.onPressed,
  });

  final UserSummaryDto user;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tokens.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              _name(user),
              style: context.text.bodyLarge?.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              user.email ?? user.id,
              style: context.text.bodySmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AdminPrimaryButton(
              key: Key('admin.password.reset.${user.id}'),
              label: 'إعادة تعيين كلمة المرور',
              icon: Icons.lock_reset_rounded,
              loading: busy,
              onPressed: onPressed,
            ),
          ],
        ),
      ),
    );
  }
}
