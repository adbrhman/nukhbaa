/// The owner's real AdMob ids (script 03): the banner unit belongs to the
/// same AdMob publisher as the application id the CI step writes to the
/// manifest, and neither is Google's SAMPLE publisher.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ad_banner_slot.dart';

void main() {
  test(
    'the banner unit is the owner\'s, of the same publisher as the app id',
    () {
      final RegExpMatch? unit = RegExp(
        r'^ca-app-pub-(\d{16})/\d{10}$',
      ).firstMatch(bannerUnitId);
      expect(unit, isNotNull, reason: 'bannerUnitId is not a banner unit id');
      final String workflow = File(
        '../../.github/workflows/build-verification.yml',
      ).readAsStringSync();
      final RegExpMatch? app = RegExp(
        r'ADMOB_APP_ID: ca-app-pub-(\d{16})~\d{10}',
      ).firstMatch(workflow);
      expect(app, isNotNull, reason: 'ADMOB_APP_ID is not an application id');
      expect(unit!.group(1), app!.group(1));
      expect(unit.group(1), isNot('3940256099942544'));
    },
  );
}
