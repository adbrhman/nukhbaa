/// A banner ad above the bottom navigation (script 02, 2026-12-04).
///
/// Zero size until the SDK started and an ad loaded, so a player without ads
/// (web build, no Play services, no fill) sees the app unchanged.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../design/app_tokens.dart';
import 'ads_bootstrap.dart';

/// Google's published SAMPLE banner unit: serves test ads only. The owner's
/// own unit id replaces it here once it exists in AdMob.
const String bannerUnitId = 'ca-app-pub-3940256099942544/6300978111';

class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({this.start = startAdsSdk, super.key});

  /// Starts the SDK and says whether it started. Replaced in tests.
  final Future<bool> Function() start;

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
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
