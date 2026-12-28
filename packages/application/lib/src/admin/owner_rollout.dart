import 'dart:convert';

import 'package:domain/domain.dart';

// NKrdm07a
/// The place of [user] among the players for the switch [key], from 0 to 99:
/// FNV-1a over `key:user`. The same on every run and every server, and
/// unrelated from one switch to another.
int ownerRolloutBucket({required String key, required UserId user}) {
  var hash = 0x811c9dc5;
  for (final int byte in utf8.encode('$key:${user.value}')) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash % 100;
}

/// Whether [user] is inside the [percent] share of the switch [key]. Raising
/// the share keeps everyone already inside it.
bool ownerRolloutIncludes({
  required String key,
  required UserId user,
  required int percent,
}) => ownerRolloutBucket(key: key, user: user) < percent;
