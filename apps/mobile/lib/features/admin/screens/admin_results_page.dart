/// «النتائج» في تبويب المباريات (adm05bb): «بانتظار النتيجة» ثم «المحتسبة».
/// الضغط على مباراة منتظرة يفتح ورقة النتيجة؛ ونموذج التسجيل الكامل (أي مباراة،
/// التصحيح، تقرير التوقعات) خلف زر «تسجيل النتائج يدويًا».
library;

// NKadm05bb_01
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/ui/app_button.dart';
import '../admin_providers.dart';
import '../widgets/admin_awaiting_results.dart';
import '../widgets/admin_live_score_corrections.dart';
import '../widgets/admin_result_sheet.dart';
import 'sections/admin_counted_fixtures_section.dart';
import 'sections/results_scoring_section.dart';

class AdminResultsPage extends ConsumerWidget {
  const AdminResultsPage({super.key});

  Future<void> _enterResult(
    BuildContext context,
    WidgetRef ref,
    CurrentMonthFixtureItemDto item,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? done = await showAdminResultSheet(context, item);
    // The counts may have been read between the record and the score.
    if (context.mounted) ref.invalidate(adminCountedFixturesProvider);
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
  }

  Future<void> _openManual(BuildContext context, WidgetRef ref) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => Scaffold(
          key: const Key('admin.results.manualPage'),
          backgroundColor: context.tokens.background,
          appBar: AppBar(title: const Text('تسجيل النتائج')),
          body: const SafeArea(child: ResultsScoringSection()),
        ),
      ),
    );
    if (context.mounted) ref.invalidate(adminCountedFixturesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminCountedFixturesSection(
      key: const Key('admin.results.page'),
      leading: <Widget>[
        const AdminLiveScoreCorrections(),
        AdminAwaitingResults(
          subtitle: 'اضغط مباراة لإدخال نتيجتها',
          onPick: (CurrentMonthFixtureItemDto item) =>
              _enterResult(context, ref, item),
        ),
        AppButton(
          key: const Key('admin.results.manual'),
          label: 'تسجيل النتائج يدويًا',
          icon: Icons.edit_note_rounded,
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.medium,
          onPressed: () => _openManual(context, ref),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}
