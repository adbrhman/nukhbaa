/// Who gets the Google Play banner by country: every Arab country except
/// Palestine and Syria, plus Turkey, Iran and Ethiopia, read from the time zone
/// first and the language region only when the zone is unknown.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/platform/play_store_regions.dart';

void main() {
  test('the Arab countries, Turkey, Iran and Ethiopia are served', () {
    for (final String zone in <String>[
      'Asia/Riyadh',
      'Asia/Dubai',
      'Asia/Baghdad',
      'Africa/Cairo',
      'Africa/Casablanca',
      'Africa/Khartoum',
      'Europe/Istanbul',
      'Asia/Tehran',
      'Africa/Addis_Ababa',
    ]) {
      expect(isPlayStoreRegion(timeZone: zone), isTrue, reason: zone);
    }
  });

  test('Palestine and Syria are not served', () {
    for (final String zone in <String>[
      'Asia/Gaza',
      'Asia/Hebron',
      'Asia/Damascus',
    ]) {
      expect(isPlayStoreRegion(timeZone: zone), isFalse, reason: zone);
    }
  });

  test('the rest of the world is not served', () {
    for (final String zone in <String>[
      'Europe/Paris',
      'America/New_York',
      'Asia/Karachi',
      'Asia/Kolkata',
      'Africa/Lagos',
    ]) {
      expect(isPlayStoreRegion(timeZone: zone), isFalse, reason: zone);
    }
  });

  test('the zone decides when it is known, whatever the language says', () {
    expect(
      isPlayStoreRegion(timeZone: 'Europe/Berlin', regions: <String>['SA']),
      isFalse,
    );
    expect(
      isPlayStoreRegion(timeZone: 'Asia/Riyadh', regions: <String>['US']),
      isTrue,
    );
  });

  test('without a zone the language region decides', () {
    expect(isPlayStoreRegion(regions: <String>['sa']), isTrue);
    expect(isPlayStoreRegion(timeZone: '', regions: <String>['TR']), isTrue);
    expect(isPlayStoreRegion(regions: <String>['US', 'PS', 'SY']), isFalse);
  });

  test('with nothing known nobody gets the banner', () {
    expect(isPlayStoreRegion(), isFalse);
  });
}
