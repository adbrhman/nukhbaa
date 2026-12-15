/// The words of the friend duel rooms: the shape of a team room, and the
/// stages, legs and outcomes of its knockout (tlg09).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/friend_duels/friend_duel_texts.dart';
import 'package:shared/shared.dart';

// NKtlg09
void main() {
  test('a team room takes any count from 2 to 8 and any size from 6 to 30', () {
    expect(friendDuelTeamCounts, <int>[2, 3, 4, 5, 6, 7, 8]);
    expect(friendDuelTeamSizes, <int>[for (int s = 6; s <= 30; s++) s]);
  });

  test('a refused team shape no longer asks for an even number', () {
    final AppError count = AppError.validation(
      'friend_duel.invalid_team_count',
      'x',
    );
    final AppError size = AppError.validation(
      'friend_duel.invalid_team_size',
      'x',
    );

    expect(friendDuelErrorMessage(count), 'عدد الفرق من 2 إلى 8.');
    expect(friendDuelErrorMessage(size), 'حجم الفريق من 6 إلى 30.');
  });

  // NKfrd01
  test('a refused distribution is told in Arabic, never as a raw code', () {
    final AppError refused = AppError.invariant(
      'friend_duel.invalid_distribution',
      'x',
    );
    final String message = friendDuelErrorMessage(refused);

    expect(message, contains('فريقين'));
    expect(message, isNot(contains('friend_duel')));
  });

  test('a stage is named from the final backwards', () {
    expect(friendDuelStageLabel(1, 1), 'النهائي');
    expect(friendDuelStageLabel(1, 2), 'نصف النهائي');
    expect(friendDuelStageLabel(2, 2), 'النهائي');
    expect(friendDuelStageLabel(1, 3), 'ربع النهائي');
    expect(friendDuelStageLabel(2, 3), 'نصف النهائي');
    expect(friendDuelStageLabel(3, 3), 'النهائي');
  });

  test('a stage this build does not know is a dash', () {
    expect(friendDuelStageLabel(0, 3), '-');
    expect(friendDuelStageLabel(4, 3), '-');
  });

  test('the legs are named, and the extra time is the third', () {
    expect(friendDuelLegLabel(1), 'الذهاب');
    expect(friendDuelLegLabel(2), 'الإياب');
    expect(friendDuelLegLabel(3), 'الوقت الإضافي');
    expect(friendDuelLegLabel(4), '-');
  });

  test('every way a tie is decided has words, and an open tie has none', () {
    expect(
      friendDuelTieOutcomeLabel('aggregate'),
      'حُسمت بمجموع الذهاب والإياب',
    );
    expect(friendDuelTieOutcomeLabel('extra_time'), 'حُسمت بالوقت الإضافي');
    expect(friendDuelTieOutcomeLabel('tiebreak'), 'حُسمت بالترجيح');
    expect(friendDuelTieOutcomeLabel('bye'), 'تأهّل مباشرة');
    expect(friendDuelTieOutcomeLabel(null), '');
    expect(friendDuelTieOutcomeLabel('other'), '');
  });
}
