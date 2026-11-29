/// The home page's card that sends Android web players to the app in Google
/// Play. It shows only in an Android browser, never in the native app, on an
/// iPhone or on a computer. "Later" hides it for two weeks on this browser;
/// opening the store is the player's tap, so no page ever redirects them.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/design/app_radius.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/platform/android_browser.dart';
import 'update_gate.dart';

/// True when this page runs in an Android browser; overridden in tests.
final Provider<bool> androidBrowserProvider = Provider<bool>(
  (ref) => isAndroidBrowser,
);

/// When the player last chose "later" on the card, on this browser.
abstract interface class PlayCardLaterStore {
  /// The moment, or null when never (or unreadable).
  Future<DateTime?> read();

  /// Remembers [at].
  Future<void> write(DateTime at);
}

/// [PlayCardLaterStore] over the platform's secure storage. Never throws: a
/// storage that fails only means the card may show again.
final class SecurePlayCardLaterStore implements PlayCardLaterStore {
  /// Creates the store over [storage].
  const SecurePlayCardLaterStore({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const String _key = 'nukhba.playCardLaterAt';
  final FlutterSecureStorage _storage;

  @override
  Future<DateTime?> read() async {
    try {
      final String? raw = await _storage.read(key: _key);
      return raw == null ? null : DateTime.tryParse(raw);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(DateTime at) async {
    try {
      await _storage.write(key: _key, value: at.toUtc().toIso8601String());
    } on Object {
      // The card shows again next time; nothing else depends on it.
    }
  }
}

/// [PlayCardLaterStore] in memory, for tests.
final class InMemoryPlayCardLaterStore implements PlayCardLaterStore {
  /// Creates the store holding [at].
  InMemoryPlayCardLaterStore([this.at]);

  /// The stored moment.
  DateTime? at;

  @override
  Future<DateTime?> read() async => at;

  @override
  Future<void> write(DateTime at) async {
    this.at = at;
  }
}

/// Where "later" is remembered.
final Provider<PlayCardLaterStore> playCardLaterStoreProvider =
    Provider<PlayCardLaterStore>((ref) => const SecurePlayCardLaterStore());

/// How long "later" hides the card.
const Duration playCardLaterFor = Duration(days: 14);

/// The card.
class PlayStoreCard extends ConsumerStatefulWidget {
  /// Creates the card.
  const PlayStoreCard({super.key});

  @override
  ConsumerState<PlayStoreCard> createState() => _PlayStoreCardState();
}

class _PlayStoreCardState extends ConsumerState<PlayStoreCard> {
  bool _later = false;

  @override
  void initState() {
    super.initState();
    unawaited(_recallLater());
  }

  /// Hides the card when "later" was chosen less than two weeks ago.
  Future<void> _recallLater() async {
    final DateTime? at = await ref.read(playCardLaterStoreProvider).read();
    if (!mounted || at == null) return;
    if (DateTime.now().toUtc().difference(at.toUtc()) < playCardLaterFor) {
      setState(() => _later = true);
    }
  }

  void _postpone() {
    setState(() => _later = true);
    unawaited(
      ref.read(playCardLaterStoreProvider).write(DateTime.now().toUtc()),
    );
  }

  Future<void> _open() async {
    await ref.read(storeOpenerProvider)(Uri.parse(playStoreListing));
  }

  @override
  Widget build(BuildContext context) {
    if (_later || !ref.watch(androidBrowserProvider)) {
      return const SizedBox.shrink();
    }
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Container(
        key: const Key('home.playStore'),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: AppRadius.brCard,
          border: Border.all(color: tokens.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.download_outlined, color: tokens.primaryText),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'نُخبة الآن على Google Play',
                    style: text.titleMedium?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'ثبّت التطبيق على جهازك لتصلك تذكيرات المباريات.',
              key: const Key('home.playStore.message'),
              style: text.bodyMedium?.copyWith(color: tokens.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton(
                    key: const Key('home.playStore.open'),
                    onPressed: _open,
                    child: const Text('حمّل من Google Play'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton(
                    key: const Key('home.playStore.later'),
                    onPressed: _postpone,
                    child: const Text('لاحقاً'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
