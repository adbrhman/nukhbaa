import 'package:flutter_test/flutter_test.dart';

/// Script adm09d: every tappable node on screen is at least 48x48. Each admin
/// page's test calls it from its own pump helper, over the data it draws.
Future<void> expectTapTargets(WidgetTester tester) async {
  final handle = tester.ensureSemantics();
  try {
    await tester.pump();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  } finally {
    handle.dispose();
  }
}
