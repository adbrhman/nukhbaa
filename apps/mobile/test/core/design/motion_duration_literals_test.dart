/// How long the app takes to move is `AppMotion`'s to say (imp03c). Two
/// ways around it are refused under lib/: a `Duration` written into a
/// motion argument (`duration:` and its kin, in any unit), and a sub-second
/// `Duration` written anywhere else, which is how a local motion constant
/// would look. Timers that move nothing are listed below, file by file.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

const String _tokens = 'lib/core/design/app_motion.dart';

/// Sub-second literals that are not motion, counted per file.
const Map<String, int> _timers = <String, int>{
  // The copy button's "copied" tick going back.
  'lib/core/ui/app_motion_widgets.dart': 1,
  // What counts as a frozen frame.
  'lib/core/perf/frame_reporter.dart': 1,
  // Search debounce.
  'lib/features/admin/screens/sections/admin_support_section.dart': 1,
  // Press-and-hold to confirm.
  'lib/features/admin/widgets/admin_confirm_sheet.dart': 1,
  // Retry back-off.
  'lib/features/fixture_prediction/fixture_prediction_controller.dart': 1,
  // Auto-save debounce.
  'lib/features/fixture_prediction/widgets/fotmob_match_card.dart': 1,
  // Search debounce.
  'lib/features/groups/league_invite_sheet.dart': 1,
  // Countdown tick just past the minute.
  'lib/features/h2h/widgets/h2h_next_match.dart': 1,
};

final RegExp _motionArg = RegExp(
  r'\b(?:duration|reverseDuration|transitionDuration'
  r'|reverseTransitionDuration|animationDuration)\s*:',
);
final RegExp _durationCall = RegExp(r'\bDuration\s*\(');
final RegExp _subSecond = RegExp(r'\b(?:milliseconds|microseconds)\s*:');
final RegExp _number = RegExp(r'\b\d');
final RegExp _callName = RegExp(r'([A-Za-z_][\w.]*)\s*(<[^>]*>)?\s*$');
final RegExp _notNewline = RegExp(r'[^\n]');

/// [source] with comments and string literals blanked to spaces; line
/// breaks stay where they were.
String _code(String source) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  while (i < source.length) {
    int? stop;
    if (source.startsWith('//', i)) {
      final int end = source.indexOf('\n', i);
      stop = end < 0 ? source.length : end;
    } else if (source.startsWith('/*', i)) {
      final int end = source.indexOf('*/', i + 2);
      stop = end < 0 ? source.length : end + 2;
    } else if (source[i] == "'" || source[i] == '"') {
      final String quote = source[i];
      final String close = source.startsWith(quote * 3, i) ? quote * 3 : quote;
      int j = i + close.length;
      while (j < source.length && !source.startsWith(close, j)) {
        if (source[j] == r'\') j++;
        j++;
      }
      stop = math.min(j + close.length, source.length);
    }
    if (stop == null) {
      out.write(source[i]);
      i++;
    } else {
      out.write(source.substring(i, stop).replaceAll(_notNewline, ' '));
      i = stop;
    }
  }
  return out.toString();
}

/// Where the argument starting at [start] ends: the next comma or closing
/// bracket at its own depth.
int _argumentEnd(String code, int start) {
  int depth = 0;
  int i = start;
  while (i < code.length) {
    final String c = code[i];
    if (c == '(' || c == '[' || c == '{') {
      depth++;
    } else if (c == ')' || c == ']' || c == '}') {
      if (depth == 0) break;
      depth--;
    } else if (c == ',' && depth == 0) {
      break;
    }
    i++;
  }
  return i;
}

/// The name of the call whose argument list holds [at]; null at the top
/// level.
String? _enclosingCall(String code, int at) {
  int depth = 0;
  for (int i = at - 1; i >= 0; i--) {
    final String c = code[i];
    if (c == ')' || c == ']' || c == '}') {
      depth++;
    } else if (c == '(' || c == '[' || c == '{') {
      if (depth == 0) {
        final String head = code.substring(math.max(0, i - 80), i);
        return _callName.firstMatch(head)?.group(1);
      }
      depth--;
    }
  }
  return null;
}

int _lineOf(String code, int at) =>
    '\n'.allMatches(code.substring(0, at)).length + 1;

/// Lines where a motion argument is given a literal `Duration`. A
/// `SnackBar`'s duration is how long it stays, not how it moves.
List<int> _literalMotion(String source) {
  final String code = _code(source);
  final List<int> found = <int>[];
  for (final RegExpMatch m in _motionArg.allMatches(code)) {
    if (_enclosingCall(code, m.start) == 'SnackBar') continue;
    final String value = code.substring(m.end, _argumentEnd(code, m.end));
    if (_durationCall.hasMatch(value)) found.add(_lineOf(code, m.start));
  }
  return found;
}

/// Lines where a sub-second `Duration` holds a number.
List<int> _subSecondLiterals(String source) {
  final String code = _code(source);
  final List<int> found = <int>[];
  for (final RegExpMatch m in _durationCall.allMatches(code)) {
    int end = m.end;
    while (true) {
      end = _argumentEnd(code, end);
      if (end >= code.length || code[end] != ',') break;
      end++;
    }
    final String args = code.substring(m.end, end);
    if (_subSecond.hasMatch(args) && _number.hasMatch(args)) {
      found.add(_lineOf(code, m.start));
    }
  }
  return found;
}

Map<String, String> _sources() {
  final Map<String, String> sources = <String, String>{};
  for (final FileSystemEntity entity in Directory(
    'lib',
  ).listSync(recursive: true)) {
    final String path = entity.path.replaceAll(r'\', '/');
    if (entity is! File || !path.endsWith('.dart')) continue;
    if (path.endsWith('.g.dart') || path.startsWith('lib/l10n/')) continue;
    if (path == _tokens) continue;
    sources[path] = entity.readAsStringSync();
  }
  return sources;
}

void main() {
  test('the check finds a literal motion duration, and only that', () {
    const String sample = '''
AnimatedOpacity(duration: const Duration(seconds: 1));
AnimatedSize(
  duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
);
AnimatedContainer(duration: AppMotion.fast);
SnackBar(content: text, duration: const Duration(seconds: 8));
const Duration pulse = Duration(
  milliseconds: 90,
);
Duration(microseconds: frame.stamp);
// duration: Duration(milliseconds: 5) in a comment
''';
    expect(_literalMotion(sample), <int>[1, 3]);
    expect(_subSecondLiterals(sample), <int>[3, 7]);
  });

  test('no motion argument under lib/ is given a literal duration', () {
    final List<String> found = <String>[
      for (final MapEntry<String, String> file in _sources().entries)
        for (final int line in _literalMotion(file.value)) '${file.key}:$line',
    ];
    expect(
      found,
      isEmpty,
      reason: 'take the duration from AppMotion:\n${found.join('\n')}',
    );
  });

  test('no sub-second duration under lib/ outside the listed timers', () {
    final Map<String, int> counts = <String, int>{};
    final List<String> found = <String>[];
    for (final MapEntry<String, String> file in _sources().entries) {
      for (final int line in _subSecondLiterals(file.value)) {
        counts[file.key] = (counts[file.key] ?? 0) + 1;
        found.add('${file.key}:$line');
      }
    }
    expect(
      counts,
      _timers,
      reason:
          'motion takes its duration from AppMotion; a timer that moves '
          'nothing is listed in _timers:\n${found.join('\n')}',
    );
  });
}
