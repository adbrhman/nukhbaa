/// A banner ad above the bottom navigation (script 02, 2026-12-04).
///
/// Zero size until the SDK started and an ad loaded, so a player without ads
/// (web build, no Play services, no fill) sees the app unchanged.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../design/app_tokens.dart';
import 'ads_consent.dart';
import 'ads_diagnostics.dart';
import 'ads_reporting.dart';

/// The owner's own AdMob banner unit (script 03, 2026-12-04), a unit of the
/// AdMob app whose id the CI step writes to the manifest. Before it this was
/// Google's published SAMPLE unit (test ads only).
const String bannerUnitId = 'ca-app-pub-2242687232215802/4085444886';

class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({
    this.start = startAdsWithConsent,
    this.diagnostics,
    super.key,
  });

  /// Gathers consent where the law asks for it, starts the SDK and says
  /// whether ads may be requested. Replaced in tests.
  final Future<bool> Function() start;

  /// Told when the banner does not load; the shared one of this run when
  /// absent.
  final AdsDiagnostics? diagnostics;

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _loading = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    adsStartedLate.addListener(_onStartedLate);
    unawaited(_load());
  }

  // The SDK started late, after a consent update that failed at launch worked
  // in the background (adf03c2): ask for the ad again. Only the consent is
  // retried; a banner that failed to load is never asked for again here.
  void _onStartedLate() {
    if (!mounted || _ad != null) return;
    if (_loading) {
      _again = true;
      return;
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      await _request();
    } finally {
      _loading = false;
    }
    if (_again) {
      _again = false;
      if (mounted && _ad == null) unawaited(_load());
    }
  }

  Future<void> _request() async {
    final bool started = await widget.start();
    if (!started || !mounted) return;
    final BannerAd ad = BannerAd(
      adUnitId: bannerUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (Ad _) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (Ad failed, LoadAdError error) {
          failed.dispose();
          debugPrint('ads: the banner did not load: $error');
          (widget.diagnostics ?? adsDiagnostics).report(
            AdsStep.bannerLoad,
            code: error.code,
            message: error.message,
          );
          if (!mounted) return;
          setState(() {
            _ad = null;
            _loaded = false;
          });
        },
      ),
    );
    _ad = ad;
    await ad.load();
  }

  @override
  void dispose() {
    adsStartedLate.removeListener(_onStartedLate);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BannerAd? ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    final double height = ad.size.height.toDouble();
    return ColoredBox(
      color: context.tokens.background,
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Center(
          child: SizedBox(
            width: ad.size.width.toDouble(),
            height: height,
            child: AdWidget(ad: ad),
          ),
        ),
      ),
    );
  }
}
