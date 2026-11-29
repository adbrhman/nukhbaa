/// Where the app is in Google Play: every Arab country except Palestine and
/// Syria, plus Turkey, Iran and Ethiopia. Pure, so any platform and the tests
/// can use it.
library;

/// The countries (ISO 3166-1 alpha-2) the app is published in.
const Set<String> playStoreCountries = <String>{
  'SA', 'AE', 'KW', 'QA', 'BH', 'OM', 'YE', // Gulf and Yemen
  'IQ', 'JO', 'LB', // Levant, without Palestine and Syria
  'EG', 'SD', 'LY', 'TN', 'DZ', 'MA', 'MR', // Nile valley and Maghreb
  'SO', 'DJ', 'KM', // the rest of the Arab League
  'TR', 'IR', 'ET',
};

/// The IANA time zones of those countries. The time zone says where the player
/// lives, which is what decides their Google Play country, better than the
/// language does. The merged zone names (Asia/Kuwait and Asia/Riyadh, say) are
/// both listed because browsers report either.
const Set<String> playStoreTimeZones = <String>{
  'Asia/Riyadh', 'Asia/Kuwait', 'Asia/Aden', // SA, KW, YE
  'Asia/Dubai', 'Asia/Muscat', // AE, OM
  'Asia/Qatar', 'Asia/Bahrain', // QA, BH
  'Asia/Baghdad', 'Asia/Amman', 'Asia/Beirut', // IQ, JO, LB
  'Africa/Cairo', 'Africa/Khartoum', 'Africa/Tripoli', // EG, SD, LY
  'Africa/Tunis', 'Africa/Algiers', 'Africa/Casablanca', // TN, DZ, MA
  'Africa/Nouakchott', // MR
  'Africa/Mogadishu', 'Africa/Djibouti', 'Indian/Comoro', // SO, DJ, KM
  'Europe/Istanbul', 'Asia/Istanbul', // TR
  'Asia/Tehran', // IR
  'Africa/Addis_Ababa', // ET
};

/// True when a player with this device [timeZone] (an IANA name such as
/// "Asia/Riyadh") is in a country served by Google Play. When the zone is
/// unknown, any of the language [regions] (such as "SA") decides instead; with
/// neither, the answer is no, so nobody outside gets a banner by mistake.
bool isPlayStoreRegion({String? timeZone, List<String> regions = const []}) {
  if (timeZone != null && timeZone.isNotEmpty) {
    return playStoreTimeZones.contains(timeZone);
  }
  return regions.any(
    (String region) => playStoreCountries.contains(region.toUpperCase()),
  );
}
