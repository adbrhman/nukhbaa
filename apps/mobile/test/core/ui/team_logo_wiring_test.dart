/// Every place that draws a team's mark gives `TeamLogo` the team's id along
/// with the club's slug (script 401a2): a call site that forgets it would
/// never show the crest the owner uploaded for that team. A source scan, so
/// a ninth call site cannot be added without it.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The text of the call whose `(` is at [open], up to its matching `)`.
String _call(String text, int open) {
  int depth = 0;
  for (int i = open; i < text.length; i++) {
    final String c = text[i];
    if (c == '(') depth++;
    if (c == ')') {
      depth--;
      if (depth == 0) return text.substring(open, i + 1);
    }
  }
  return text.substring(open);
}

void main() {
  test('every TeamLogo call that gives a slug gives the team id too', () {
    final List<String> missing = <String>[];
    int calls = 0;
    for (final FileSystemEntity entity in Directory(
      'lib',
    ).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('core/ui/team_logo.dart')) continue;
      final String text = entity.readAsStringSync();
      int from = 0;
      while (true) {
        final int at = text.indexOf('TeamLogo(', from);
        if (at < 0) break;
        from = at + 1;
        calls++;
        final String call = _call(text, at + 'TeamLogo'.length);
        if (call.contains('crestSlug:') && !call.contains('crestTeamId:')) {
          missing.add(entity.path);
        }
      }
    }
    expect(calls, greaterThanOrEqualTo(8));
    expect(missing, isEmpty);
  });
}
