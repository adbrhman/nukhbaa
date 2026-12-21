import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/leaderboards/widgets/leaderboard_board.dart';

void main() {
  group('foldBoardSearch', () {
    test('lower-cases and trims', () {
      expect(foldBoardSearch('  Mohanned '), 'mohanned');
    });

    test('reads the hamza forms of alef as one letter', () {
      expect(foldBoardSearch('أحمد'), foldBoardSearch('احمد'));
      expect(foldBoardSearch('إيمان'), foldBoardSearch('ايمان'));
    });

    test('reads ta marbuta as ha and alef maqsura as ya', () {
      expect(foldBoardSearch('فاطمة'), foldBoardSearch('فاطمه'));
      expect(foldBoardSearch('مصطفى'), foldBoardSearch('مصطفي'));
    });

    test('drops tashkeel and tatweel', () {
      expect(foldBoardSearch('مُحَمَّد'), foldBoardSearch('محمد'));
      expect(foldBoardSearch('عـلـي'), foldBoardSearch('علي'));
    });
  });

  group('BoardSearchScope', () {
    testWidgets('is empty outside a scope', (tester) async {
      String? seen;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            seen = BoardSearchScope.queryOf(context);
            return const SizedBox.shrink();
          },
        ),
      );
      expect(seen, '');
    });

    testWidgets('hands the query to the board beneath it', (tester) async {
      String? seen;
      await tester.pumpWidget(
        BoardSearchScope(
          query: 'علي',
          child: Builder(
            builder: (context) {
              seen = BoardSearchScope.queryOf(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(seen, 'علي');
    });
  });
}
