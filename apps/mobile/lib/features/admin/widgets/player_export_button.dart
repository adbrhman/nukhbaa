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
/// format (defaults: الكل and Excel); the file lands in the temporary
/// directory and leaves through `share_plus`.
final class PlayerExportButton extends ConsumerStatefulWidget {
  const PlayerExportButton({super.key, required this.userId});

  /// The player's USER id, the key the admin tools pick players by.
  final String userId;

  @override
  ConsumerState<PlayerExportButton> createState() => _PlayerExportButtonState();
}

final class _PlayerExportButtonState extends ConsumerState<PlayerExportButton> {
  bool _busy = false;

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
    final picked = await showModalBottomSheet<({String scope, String format})>(
      context: context,
      builder: (sheetContext) => _ExportSheet(l10n: l10n),
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(adminApiProvider);
    final result = await api.exportPlayerDetails(
      widget.userId,
      scope: picked.scope,
      format: picked.format,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result is! Ok<Uint8List?> || result.value == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.adminPlayerExportFailed)),
      );
      return;
    }
    final ext = picked.format;
    final stamp = DateTime.now().toUtc();
    final name =
        'nukhbaa-player-${widget.userId.substring(0, 8)}-'
        '${picked.scope}-'
        '${stamp.year}${stamp.month.toString().padLeft(2, '0')}'
        '${stamp.day.toString().padLeft(2, '0')}.$ext';
    await _deliver(messenger, l10n, result.value!, name, ext);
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
  final picked = await showModalBottomSheet<({String scope, String format})>(
    context: context,
    builder: (sheetContext) => _ExportSheet(l10n: l10n),
  );
  if (picked == null) return;
  final result = await container
      .read(adminApiProvider)
      .exportPlayerDetails(
        id,
        scope: picked.scope,
        format: picked.format,
        byParticipant: byParticipant,
      );
  if (result is! Ok<Uint8List?> || result.value == null) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.adminPlayerExportFailed)),
    );
    return;
  }
  final stamp = DateTime.now().toUtc();
  final short = id.length < 8 ? id : id.substring(0, 8);
  final name =
      'nukhbaa-player-$short-${picked.scope}-'
      '${stamp.year}${stamp.month.toString().padLeft(2, '0')}'
      '${stamp.day.toString().padLeft(2, '0')}.${picked.format}';
  await _deliver(messenger, l10n, result.value!, name, picked.format);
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

/// The scope and the format, one pick each (NK429). A tap on a scope
/// pops with the default format; a tap on a format pops with the default
/// scope -- one tap is enough for the common ask.
final class _ExportSheet extends StatelessWidget {
  const _ExportSheet({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    Widget scopeTile(String value, String label) => ListTile(
      key: Key('admin.playerExport.scope.$value'),
      title: Text(label),
      onTap: () => Navigator.of(context).pop((scope: value, format: 'xlsx')),
    );
    Widget formatTile(String value, String label) => ListTile(
      key: Key('admin.playerExport.format.$value'),
      title: Text(label),
      onTap: () => Navigator.of(context).pop((scope: 'all', format: value)),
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
            formatTile('xlsx', l10n.adminPlayerExportFormatExcel),
            formatTile('pdf', l10n.adminPlayerExportFormatPdf),
          ],
        ),
      ),
    );
  }
}
