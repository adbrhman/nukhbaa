import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared/shared.dart';

import '../../../core/platform/file_download.dart';
import '../../../core/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/session_controller.dart';
import '../screens/sections/hidden_accounts_section.dart'
    show isOwnerAdminSession;

/// The owner's export button (NK429): one player a request, the owner
/// seat alone -- a non-owner session sees nothing, and the route still
/// refuses him server-side. A bottom sheet picks the scope and the
/// month, then one button builds the PDF (435: Excel left the sheet); the
/// file lands in the temporary
/// directory and leaves through `share_plus`.
final class PlayerExportButton extends ConsumerStatefulWidget {
  const PlayerExportButton({super.key, required this.userId, this.now});

  /// The player's USER id, the key the admin tools pick players by.
  final String userId;

  /// The day the month list is built from; null reads the device clock.
  /// A test fixes it, as `RiyadhDayTurnover` does (436).
  final DateTime? now;

  @override
  ConsumerState<PlayerExportButton> createState() => _PlayerExportButtonState();
}

final class _PlayerExportButtonState extends ConsumerState<PlayerExportButton> {
  bool _busy = false;

  DateTime _now() => widget.now ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!isOwnerAdminSession(ref.watch(sessionControllerProvider).value)) {
      return const SizedBox.shrink();
    }
    return ElevatedButton(
      key: const Key('admin.playerExport.button'),
      onPressed: _busy ? null : _export,
      child: _busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(l10n.adminPlayerExportButton),
    );
  }

  Future<void> _export() async {
    final l10n = AppLocalizations.of(context);
    final picked = await showModalBottomSheet<_ExportPick>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _ExportSheet(l10n: l10n, now: _now()),
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(adminApiProvider);
    final result = await api.exportPlayerDetails(
      widget.userId,
      scope: picked.scope,
      format: 'pdf',
      month: _monthWire(picked.month),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result is! Ok<Uint8List?> || result.value == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.adminPlayerExportFailed)),
      );
      return;
    }
    final name = _exportFileName(widget.userId, picked.scope, picked.month);
    await _deliver(messenger, l10n, result.value!, name, 'pdf');
  }
}

/// Exports one player from the player menu (NK430, script 430b): the same
/// sheet and file as [PlayerExportButton], keyed by the id the screen has.
/// [byParticipant] is true for a season-participant id (the boards) and
/// false for an account id (a league's members). The caller gates on the
/// owner session; the route refuses anyone else.
Future<void> exportPlayerFile(
  BuildContext context, {
  required ProviderContainer container,
  required String id,
  required bool byParticipant,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  if (_menuExportRunning) {
    _sayPreparing(messenger, l10n);
    return;
  }
  final picked = await showModalBottomSheet<_ExportPick>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _ExportSheet(l10n: l10n, now: DateTime.now()),
  );
  if (picked == null) return;
  if (_menuExportRunning) {
    _sayPreparing(messenger, l10n);
    return;
  }
  final Result<Uint8List?> result = await _runMenuExport(
    messenger,
    l10n,
    () => container
        .read(adminApiProvider)
        .exportPlayerDetails(
          id,
          scope: picked.scope,
          format: 'pdf',
          byParticipant: byParticipant,
          month: _monthWire(picked.month),
        ),
  );
  if (result is! Ok<Uint8List?> || result.value == null) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.adminPlayerExportFailed)),
    );
    return;
  }
  final name = _exportFileName(id, picked.scope, picked.month);
  await _deliver(messenger, l10n, result.value!, name, 'pdf');
}

/// True while one export started from a player menu is in flight. The
/// server builds one PDF at a time, so a second tap would only queue behind
/// the first and wait twice as long (tmo10a).
bool _menuExportRunning = false;

void _sayPreparing(ScaffoldMessengerState messenger, AppLocalizations l10n) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l10n.adminPlayerExportPreparing),
        duration: const Duration(minutes: 3),
      ),
    );
}

/// Runs [run] with the "preparing" message up and the running flag set;
/// both are cleared whatever [run] does, so one failure never blocks the
/// next export.
Future<Result<Uint8List?>> _runMenuExport(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  Future<Result<Uint8List?>> Function() run,
) async {
  _menuExportRunning = true;
  _sayPreparing(messenger, l10n);
  try {
    return await run();
  } finally {
    _menuExportRunning = false;
    messenger.hideCurrentSnackBar();
  }
}

const String _xlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Delivers the exported file and tells the owner what happened (NK429c).
/// Off the web the share sheet takes it at once. On the web the browser's
/// share sheet refuses Excel (only audio, image, PDF, video and text files
/// pass), so Excel is saved by the browser. A PDF waits behind a share
/// button: the browser grants a share only to a fresh tap, and the request
/// has long outlived the first one. Never a throw.
Future<void> _deliver(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  Uint8List bytes,
  String name,
  String format,
) async {
  final mime = format == 'pdf' ? 'application/pdf' : _xlsxMime;
  void say(String text, {SnackBarAction? action}) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: action,
          duration: Duration(seconds: action == null ? 4 : 20),
        ),
      );
  }

  void saveInBrowser() => say(
    saveFileInBrowser(bytes, name, mime)
        ? l10n.adminPlayerExportDownloaded
        : l10n.adminPlayerExportFailed,
  );

  Future<void> shareThenSave() async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mime, name: name)],
          fileNameOverrides: [name],
        ),
      );
      say(l10n.adminPlayerExportDone);
    } on Object catch (error) {
      debugPrint('player export share: $error');
      saveInBrowser();
    }
  }

  if (!kIsWeb) {
    await shareThenSave();
    return;
  }
  if (format != 'pdf') {
    saveInBrowser();
    return;
  }
  say(
    l10n.adminPlayerExportReady,
    action: SnackBarAction(
      label: l10n.shareHitShareButton,
      onPressed: shareThenSave,
    ),
  );
}

/// The owner's pick (435): the scope and the month (null = every month).
typedef _ExportPick = ({String scope, DateTime? month});

/// The wire form of a month, `2026-12`; null stays null.
String? _monthWire(DateTime? month) => month == null
    ? null
    : '${month.year}-${month.month.toString().padLeft(2, '0')}';

/// The file's name: the player, the scope, the month when one was picked,
/// then the day it was made.
String _exportFileName(String id, String scope, DateTime? month) {
  final stamp = DateTime.now().toUtc();
  final short = id.length < 8 ? id : id.substring(0, 8);
  final picked = month == null ? '' : '${_monthWire(month)}-';
  return 'nukhbaa-player-$short-$scope-$picked'
      '${stamp.year}${stamp.month.toString().padLeft(2, '0')}'
      '${stamp.day.toString().padLeft(2, '0')}.pdf';
}

const List<String> _exportMonthNames = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// The scope and the month, picked on one sheet (435), then one button:
/// the file is always a PDF. A tap on a scope or a month only picks; the
/// «تصدير PDF» button closes the sheet with the pick. The months offered
/// are this month and the eleven before it, and «كل الأشهر».
final class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.l10n, required this.now});

  final AppLocalizations l10n;

  /// The day the sheet opens on; this month is the first pick.
  final DateTime now;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

final class _ExportSheetState extends State<_ExportSheet> {
  String _scope = 'all';
  late DateTime? _month = DateTime.utc(widget.now.year, widget.now.month);

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final months = <DateTime>[
      for (var i = 0; i < 12; i++)
        DateTime.utc(widget.now.year, widget.now.month - i),
    ];
    Widget scopeTile(String value, String label) => ListTile(
      key: Key('admin.playerExport.scope.$value'),
      title: Text(label),
      selected: _scope == value,
      trailing: _scope == value ? const Icon(Icons.check) : null,
      onTap: () => setState(() => _scope = value),
    );
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.adminPlayerExportSheetTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            scopeTile('all', l10n.adminPlayerExportScopeAll),
            scopeTile('h2h', l10n.adminPlayerExportScopeH2h),
            scopeTile('monthly', l10n.adminPlayerExportScopeMonthly),
            scopeTile('friends', l10n.adminPlayerExportScopeFriends),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                'الشهر',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const Key('admin.playerExport.month.all'),
                    label: const Text('كل الأشهر'),
                    selected: _month == null,
                    onSelected: (_) => setState(() => _month = null),
                  ),
                  for (final m in months)
                    ChoiceChip(
                      key: Key(
                        'admin.playerExport.month.'
                        '${m.year}-${m.month.toString().padLeft(2, '0')}',
                      ),
                      label: Text(
                        '${_exportMonthNames[m.month - 1]} ${m.year}',
                      ),
                      selected: _month == m,
                      onSelected: (_) => setState(() => _month = m),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                key: const Key('admin.playerExport.confirm'),
                onPressed: () =>
                    Navigator.of(context).pop((scope: _scope, month: _month)),
                child: const Text('تصدير PDF'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
