/// The banner on top of every page that sends Android web players to the app
/// in Google Play, because this web version will be stopped. It wraps the whole
/// app (from `MaterialApp.builder`), so it shows over the matches, the home
/// page, the leaderboards, the account and every other page, only in an Android
/// browser: never in the native app, on an iPhone or on a computer, and only in
/// the countries where the app is in Google Play. The cross hides it for an
/// hour and a half on this browser; it then comes back by itself, even if the
/// app stays open, until the player uses the Google Play app instead. "I have
/// the app" hides it for seven days, for a player who keeps the web version on
/// purpose, for a second account say.
/// When the browser says the app is already installed (Chrome on Android,
/// through the manifest and assetlinks.json) the banner does not show at all.
/// Opening the store is the player's tap, so no page ever redirects them, and
/// it opens the Google Play app straight on the app's page, not a browser tab.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/platform/android_browser.dart';
import '../../core/platform/device_time_zone.dart';
import '../../core/platform/installed_play_app.dart';
import '../../core/platform/play_store_launch.dart';
import '../../core/platform/play_store_regions.dart';

/// True when this page runs in an Android browser; overridden in tests.
final Provider<bool> androidBrowserProvider = Provider<bool>(
  (ref) => isAndroidBrowser,
);

/// True when the player is in a country where the app is in Google Play, read
/// from the device's time zone (its language region when the zone is
/// unreadable); overridden in tests. Everywhere else the web version simply
/// keeps working and no banner is shown.
final Provider<bool> playStoreRegionProvider = Provider<bool>((ref) {
  final List<String> regions = WidgetsBinding
      .instance
      .platformDispatcher
      .locales
      .map((Locale locale) => locale.countryCode)
      .whereType<String>()
      .toList();
  return isPlayStoreRegion(timeZone: readDeviceTimeZone(), regions: regions);
});

/// Whether this player should see the banner at all: in an Android browser, in
/// a country served by Google Play.
final Provider<bool> playBannerEligibleProvider = Provider<bool>(
  (ref) =>
      ref.watch(androidBrowserProvider) && ref.watch(playStoreRegionProvider),
);

/// The app's id in Google Play.
const String playStoreAppId = 'app.nukhbaa';

/// Asks the browser whether the Play app is installed on this device;
/// overridden in tests. Never throws: when the browser cannot say, false.
final Provider<Future<bool> Function(String appId)> playAppInstalledProvider =
    Provider<Future<bool> Function(String appId)>((ref) => isPlayAppInstalled);

/// Opens the Google Play app on the app's own page, never a browser tab;
/// overridden in tests.
final Provider<void Function(String appId)> playStoreOpenerProvider =
    Provider<void Function(String appId)>((ref) => openPlayStoreApp);

/// When the player last closed the banner, and when they last said they have
/// the app, on this browser.
abstract interface class PlayBannerSnoozeStore {
  /// The moment the cross was last used, or null when never (or unreadable).
  Future<DateTime?> read();

  /// Remembers that the cross was used at [at].
  Future<void> write(DateTime at);

  /// The moment "I have the app" was last used, or null when never.
  Future<DateTime?> readHaveApp();

  /// Remembers that "I have the app" was used at [at].
  Future<void> writeHaveApp(DateTime at);
}

/// [PlayBannerSnoozeStore] over the platform's secure storage. Never throws: a
/// storage that fails only means the banner may show again sooner.
final class SecurePlayBannerSnoozeStore implements PlayBannerSnoozeStore {
  /// Creates the store over [storage].
  const SecurePlayBannerSnoozeStore({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const String _closedKey = 'nukhba.playBannerClosedAt';
  static const String _haveAppKey = 'nukhba.playBannerHaveAppAt';
  final FlutterSecureStorage _storage;

  Future<DateTime?> _read(String key) async {
    try {
      final String? raw = await _storage.read(key: key);
      return raw == null ? null : DateTime.tryParse(raw);
    } on Object {
      return null;
    }
  }

  Future<void> _write(String key, DateTime at) async {
    try {
      await _storage.write(key: key, value: at.toUtc().toIso8601String());
    } on Object {
      // The banner shows again sooner; nothing else depends on it.
    }
  }

  @override
  Future<DateTime?> read() => _read(_closedKey);

  @override
  Future<void> write(DateTime at) => _write(_closedKey, at);

  @override
  Future<DateTime?> readHaveApp() => _read(_haveAppKey);

  @override
  Future<void> writeHaveApp(DateTime at) => _write(_haveAppKey, at);
}

/// [PlayBannerSnoozeStore] in memory, for tests.
final class InMemoryPlayBannerSnoozeStore implements PlayBannerSnoozeStore {
  /// Creates the store holding [at] and [haveAppAt].
  InMemoryPlayBannerSnoozeStore([this.at, this.haveAppAt]);

  /// The moment the cross was used.
  DateTime? at;

  /// The moment "I have the app" was used.
  DateTime? haveAppAt;

  @override
  Future<DateTime?> read() async => at;

  @override
  Future<void> write(DateTime at) async {
    this.at = at;
  }

  @override
  Future<DateTime?> readHaveApp() async => haveAppAt;

  @override
  Future<void> writeHaveApp(DateTime at) async {
    haveAppAt = at;
  }
}

/// Where the moments the banner was closed or dismissed are remembered.
final Provider<PlayBannerSnoozeStore> playBannerSnoozeStoreProvider =
    Provider<PlayBannerSnoozeStore>(
      (ref) => const SecurePlayBannerSnoozeStore(),
    );

/// How long the cross hides the banner: an hour and a half.
const Duration playBannerEvery = Duration(minutes: 90);

/// How long "I have the app" hides the banner.
const Duration playBannerHaveAppFor = Duration(days: 7);

/// Puts the banner above [child], the whole app, pushing the app down while
/// the banner shows so it never covers a page's own header.
class PlayStoreBannerHost extends ConsumerStatefulWidget {
  /// Creates the host around [child].
  const PlayStoreBannerHost({required this.child, super.key});

  /// The app.
  final Widget child;

  @override
  ConsumerState<PlayStoreBannerHost> createState() =>
      _PlayStoreBannerHostState();
}

class _PlayStoreBannerHostState extends ConsumerState<PlayStoreBannerHost>
    with WidgetsBindingObserver {
  /// Hidden until the stored moment is read, so the banner never flashes.
  bool _hidden = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (ref.read(playBannerEligibleProvider)) unawaited(_sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A page left in the background may have missed the hour; look again.
    if (state == AppLifecycleState.resumed &&
        ref.read(playBannerEligibleProvider)) {
      unawaited(_sync());
    }
  }

  /// Hides the banner for seven days after "I have the app"; otherwise shows
  /// it when the player has not closed it in the last hour and a half, and
  /// hides it until that time ends when they have.
  Future<void> _sync() async {
    final PlayBannerSnoozeStore store = ref.read(playBannerSnoozeStoreProvider);
    final DateTime? haveAppAt = await store.readHaveApp();
    final DateTime? closedAt = await store.read();
    final bool installed = await ref.read(playAppInstalledProvider)(
      playStoreAppId,
    );
    if (!mounted) return;
    _timer?.cancel();
    if (installed) {
      setState(() => _hidden = true);
      return;
    }
    final DateTime now = DateTime.now().toUtc();
    if (haveAppAt != null) {
      final Duration since = now.difference(haveAppAt.toUtc());
      if (!since.isNegative && since < playBannerHaveAppFor) {
        setState(() => _hidden = true);
        return;
      }
    }
    final Duration left = closedAt == null
        ? Duration.zero
        : playBannerEvery - now.difference(closedAt.toUtc());
    if (left <= Duration.zero || left > playBannerEvery) {
      setState(() => _hidden = false);
      return;
    }
    setState(() => _hidden = true);
    _timer = Timer(left, _show);
  }

  void _show() {
    if (mounted) setState(() => _hidden = false);
  }

  void _close() {
    _timer?.cancel();
    setState(() => _hidden = true);
    _timer = Timer(playBannerEvery, _show);
    unawaited(
      ref.read(playBannerSnoozeStoreProvider).write(DateTime.now().toUtc()),
    );
  }

  /// "I have the app": hidden for seven days. No timer: a page is rarely left
  /// open that long, so the next start or return to the page looks again.
  void _haveApp() {
    _timer?.cancel();
    setState(() => _hidden = true);
    unawaited(
      ref
          .read(playBannerSnoozeStoreProvider)
          .writeHaveApp(DateTime.now().toUtc()),
    );
  }

  // Synchronous on purpose: the browser only opens another app from the tap.
  void _open() => ref.read(playStoreOpenerProvider)(playStoreAppId);

  Widget _banner(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = Theme.of(context).textTheme;
    final double top = MediaQuery.of(context).padding.top;
    return Material(
      key: const Key('playBanner'),
      color: tokens.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: tokens.primary)),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            top + AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.system_update_rounded, color: tokens.primaryText),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'سيتم إيقاف هذه النسخة قريبًا. حدِّث التطبيق من Google Play.',
                      key: const Key('playBanner.message'),
                      style: text.bodyMedium?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextButton(
                      key: const Key('playBanner.haveApp'),
                      onPressed: _haveApp,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        alignment: AlignmentDirectional.centerStart,
                      ),
                      child: const Text('لدي التطبيق'),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const Key('playBanner.open'),
                onPressed: _open,
                child: const Text('حدِّث'),
              ),
              // No tooltip: this sits above the app's Navigator, which is the
              // only Overlay, so a tooltip would have nowhere to show.
              Semantics(
                label: 'إغلاق',
                button: true,
                child: IconButton(
                  key: const Key('playBanner.close'),
                  onPressed: _close,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(playBannerEligibleProvider)) return widget.child;
    final bool showing = !_hidden;
    // The app keeps the same place in the tree whether the banner shows or
    // not, so closing it never rebuilds the pages underneath.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showing) _banner(context) else const SizedBox.shrink(),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: showing,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
