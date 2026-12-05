/// The week crowns itself (script 416), like the month (script 204): the
/// owner decided on 2026-12-04 that the week's crowning is the month's,
/// exactly, with the tie-break of `WeekBoard`.
library;

import 'package:application/src/admin/ports/owner_switches.dart';
import 'package:application/src/leaderboard/auto_crown_months.dart'
    show AutoCrownOutcome, AutoCrownStep;
import 'package:application/src/leaderboard/ports/month_podium_repository.dart'
    show PodiumPlaceToSet;
import 'package:application/src/leaderboard/ports/week_champion_repository.dart';
import 'package:application/src/leaderboard/ports/week_crown_notice_store.dart';
import 'package:application/src/leaderboard/ports/week_crown_store.dart';
import 'package:application/src/leaderboard/ports/week_podium_repository.dart';
import 'package:application/src/leaderboard/week_final_board.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:application/src/scoring/rescore_unscored_results.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NK416_02
/// Crowns each week by itself, once its last match is over:
///
/// 1. it looks at the weeks that ended within [window]; a week holding no
///    fixture is not a contest and is left alone, silently;
/// 2. a week waits while a match of it may still be played or have its
///    result coming; a match without a result [postponedAfter] after its
///    kickoff counts as postponed and is left out, as if it never was;
/// 3. it waits [settle] after the latest result write of the week;
/// 4. it scores again, and posts, every result whose points are not all in,
///    and crowns on a later run, once nothing is left; a result still not
///    right after [maxRescores] tries is reported (`champion.rescore_stuck`,
///    the error log) and the crowning waits for an admin;
/// 5. two players or more level for the crown (`WeekBoard.levelForCrown`:
///    the week's points, exact scorelines, right outcomes and the points
///    held before the week) are not decided by the clock: the oldest account
///    is crowned, as the terms of the contest say; when the ages are unknown
///    or equal, the owner is told, once, and crowns by hand;
/// 6. otherwise the first is crowned, with no prize (the weekly contest has
///    none, decided 2026-11-09), as the owner's seat, with source `auto`
///    and no reason, and the podium is set from the same board;
/// 7. once crowned, the podium is set if it is not yet, the owner is told
///    once, and a result written later that changes the first three is told
///    once per new order -- the crowning itself is never changed by the
///    server. A crowning an owner made by hand, or a replacement of the
///    server's, is the owner's decision with its reason: the server does
///    not second-guess it.
///
/// Admins play and are crowned like everyone else.
///
/// While the owners' `week_crowning` switch is off, a week not crowned yet
/// is held: no rescoring, no crowning, the owners told once. A switch that
/// cannot be read fails the run instead (reported, retried on the next
/// tick). A week already crowned goes on as above.
///
/// The board is read uncached ([WeekFinalBoard] over the direct readers): a
/// crowning must never stand on a figure held in memory.
///
/// One week failing does not stop the others; the first failure is returned
/// after the rest were tried. Never throws.
final class AutoCrownWeeks {
  /// Creates the use-case over its collaborators.
  AutoCrownWeeks({
    required WeekCrownStore store,
    required WeekChampionRepository champions,
    required WeekPodiumRepository podium,
    required WeekCrownNoticeStore notices,
    required WeekFinalBoard board,
    required FixtureRescorer rescore,
    required OwnerNotices owner,
    OwnerSwitches? switches,
  }) : _store = store,
       _champions = champions,
       _podium = podium,
       _notices = notices,
       _board = board,
       _rescore = rescore,
       _owner = owner,
       _switches = switches;

  final WeekCrownStore _store;
  final WeekChampionRepository _champions;
  final WeekPodiumRepository _podium;
  final WeekCrownNoticeStore _notices;
  final WeekFinalBoard _board;
  final FixtureRescorer _rescore;
  final OwnerNotices _owner;

  /// The owners' stop on the week's crowning; null crowns without one.
  final OwnerSwitches? _switches;

  /// The latest result write already compared with each crowned week's
  /// first three, so an unchanged week is not read again every run.
  final Map<String, DateTime> _compared = <String, DateTime>{};

  /// How many times each fixture was scored again for a crowning, so one
  /// that never comes out right stops being retried and is reported.
  final Map<String, int> _rescoredTimes = <String, int>{};

  /// How many times a fixture is scored again before it is reported stuck.
  static const int maxRescores = 3;

  /// How long after its end a week is looked at.
  static const Duration window = Duration(days: 3);

  /// How long after the latest result write the crowning waits.
  static const Duration settle = Duration(minutes: 5);

  /// How long after its kickoff a match without a result counts as
  /// postponed.
  static const Duration postponedAfter = Duration(hours: 6);

  /// The places read for the podium and the owner's messages: the champion
  /// and the second and third places.
  static const int topPlaces = 3;

  /// The places on the podium after the champion.
  static const List<int> podiumPlaces = <int>[2, 3];

  /// The weeks that ended within [window] before [now], oldest first. With
  /// a window of three days that is the week that just ended, during the
  /// first three days of the next one, and nothing after.
  static List<WeekWindow> dueWeeks(DateTime now) {
    final DateTime since = now.toUtc().subtract(window);
    final due = <WeekWindow>[];
    WeekWindow week = WeekWindow.containing(now);
    while (true) {
      week = WeekWindow.containing(
        week.startAt.subtract(const Duration(milliseconds: 1)),
      );
      if (!week.endAt.isAfter(since)) {
        break;
      }
      due.add(week);
    }
    return List<WeekWindow>.unmodifiable(due.reversed);
  }

  /// Runs once, as of [now].
  Future<Result<List<AutoCrownOutcome>>> call({required DateTime now}) async {
    final DateTime nowUtc = now.toUtc();
    final out = <AutoCrownOutcome>[];
    AppError? firstFailure;
    for (final WeekWindow week in dueWeeks(nowUtc)) {
      final Result<AutoCrownOutcome?> step = await _look(week, nowUtc);
      if (step is Err<AutoCrownOutcome?>) {
        firstFailure ??= step.error;
        continue;
      }
      final AutoCrownOutcome? outcome = (step as Ok<AutoCrownOutcome?>).value;
      if (outcome != null) {
        out.add(outcome);
      }
    }

    final AppError? failure = firstFailure;
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok(List<AutoCrownOutcome>.unmodifiable(out));
  }

  /// One week: after its crowning if it has one, else towards it. `Ok(null)`
  /// for a week that holds no fixture.
  Future<Result<AutoCrownOutcome?>> _look(WeekWindow week, DateTime now) async {
    if (!week.isOverAt(now)) {
      return const Result.ok(null);
    }
    final active = await _champions.activeOf(week);
    if (active is Err<WeekChampion?>) {
      return Result.err(active.error);
    }
    final WeekChampion? champion = (active as Ok<WeekChampion?>).value;
    if (champion != null) {
      return _afterCrowning(week, champion, now);
    }
    return _crownUnlessHeld(week, now);
  }

  Future<Result<AutoCrownOutcome?>> _crownUnlessHeld(
    WeekWindow week,
    DateTime now,
  ) async {
    final stateResult = await _store.stateOf(
      week: week,
      now: now,
      postponedAfter: postponedAfter,
    );
    if (stateResult is Err<WeekCrownState>) {
      return Result.err(stateResult.error);
    }
    final WeekCrownState state = (stateResult as Ok<WeekCrownState>).value;
    if (state.fixtures == 0) {
      return const Result.ok(null);
    }

    final OwnerSwitches? switches = _switches;
    if (switches == null) {
      return _crownIfReady(week, now, state);
    }
    final Result<bool> on = await switches.isOn(OwnerSwitch.weekCrowning);
    if (on is Err<bool>) {
      return Result.err(on.error);
    }
    if ((on as Ok<bool>).value) {
      return _crownIfReady(week, now, state);
    }
    final told = await _tellOnce(
      week,
      kind: 'held',
      signature: 'held',
      title: 'أسبوع ${week.key} ينتظر: التتويج موقوف',
      body:
          'انتهى أسبوع ${week.key} وتتويج الأسبوع موقوف بمفتاح المالك، فلم '
          'يُتوَّج ولم يُعَد احتساب شيء. يُتوَّج تلقائيًا بعد إعادة تشغيل '
          'مفتاح تتويج الأسبوع خلال ثلاثة أيام من نهاية الأسبوع، أو توِّج '
          'يدويًا من لوحة المشرف ← الترتيب والأبطال ← بطل الأسبوع.',
    );
    if (told is Err<void>) {
      return Result.err(told.error);
    }
    return Result.ok(
      AutoCrownOutcome(label: week.key, step: AutoCrownStep.held),
    );
  }

  Future<Result<AutoCrownOutcome?>> _crownIfReady(
    WeekWindow week,
    DateTime now,
    WeekCrownState state,
  ) async {
    if (state.waiting > 0) {
      return Result.ok(
        AutoCrownOutcome(
          label: week.key,
          step: AutoCrownStep.waiting,
          note: state.waitingNames,
        ),
      );
    }
    final DateTime? lastResultAt = state.lastResultAt;
    if (lastResultAt != null && now.difference(lastResultAt) < settle) {
      return Result.ok(
        AutoCrownOutcome(
          label: week.key,
          step: AutoCrownStep.waiting,
          note: 'last result ${lastResultAt.toIso8601String()}',
        ),
      );
    }

    if (state.rescore > 0) {
      return _rescorePending(week);
    }

    final ownerResult = await _ownerId();
    if (ownerResult is Err<UserId>) {
      return Result.err(ownerResult.error);
    }
    final UserId owner = (ownerResult as Ok<UserId>).value;

    final topResult = await _board.top(week, limit: topPlaces);
    if (topResult is Err<List<WeekBoardEntry>>) {
      return Result.err(topResult.error);
    }
    final List<WeekBoardEntry> lines =
        (topResult as Ok<List<WeekBoardEntry>>).value;
    if (lines.isEmpty) {
      final told = await _tellOnce(
        week,
        kind: 'empty',
        signature: 'empty',
        title: 'أسبوع ${week.key} بلا لاعبين',
        body:
            'انتهى أسبوع ${week.key} ولا أحد في ترتيبه النهائي، '
            'فلم يُتوَّج.',
      );
      if (told is Err<void>) {
        return Result.err(told.error);
      }
      return Result.ok(
        AutoCrownOutcome(label: week.key, step: AutoCrownStep.empty),
      );
    }

    final leaders = <WeekBoardEntry>[
      for (final line in lines)
        if (WeekBoard.levelForCrown(line, lines.first)) line,
    ];
    // A tie for first place is won by the oldest account (the terms of the
    // contest); only ages that are unknown or equal leave it to the owner.
    final WeekBoardEntry? decided = leaders.length > 1
        ? _oldestAccount(leaders)
        : lines.first;
    if (decided == null) {
      final ids = <String>[for (final line in leaders) line.userId.value]
        ..sort();
      final WeekBoardEntry first = leaders.first;
      final told = await _tellOnce(
        week,
        kind: 'tie',
        signature: ids.join(','),
        title: 'أسبوع ${week.key} ينتظر قرارك: تعادل على الصدارة',
        body:
            'تساوى على المركز الأول في نقاط الأسبوع والنتائج الدقيقة '
            'والاتجاه الصحيح ونقاط ما قبل الأسبوع: ${_names(leaders)} '
            '(${first.points} نقطة، ${first.exactCount} نتيجة دقيقة، '
            '${first.outcomeCount} اتجاهًا صحيحًا). لم يُتوَّج الأسبوع '
            'تلقائيًا: توِّج بطلًا من لوحة المشرف ← الترتيب والأبطال ← '
            'بطل الأسبوع، وتُثبَّت المنصة بعده تلقائيًا.',
      );
      if (told is Err<void>) {
        return Result.err(told.error);
      }
      return Result.ok(
        AutoCrownOutcome(
          label: week.key,
          step: AutoCrownStep.tie,
          note: ids.join(','),
        ),
      );
    }

    final crowned = await _champions.crown(
      week: week,
      champion: WeekChampionToCrown(
        userId: decided.userId,
        points: decided.points,
        exactCount: decided.exactCount,
        decidedCount: decided.decidedCount,
      ),
      source: WeekCrownSource.auto,
      crownedBy: owner,
      crownedAt: now,
    );
    if (crowned is Err<void>) {
      if (crowned.error.code == 'week.already_crowned') {
        // An owner crowned it between the read and the write: the next run
        // finds that crowning and goes on from it.
        return Result.ok(
          AutoCrownOutcome(
            label: week.key,
            step: AutoCrownStep.settled,
            note: 'crowned meanwhile',
          ),
        );
      }
      return Result.err(crowned.error);
    }

    final standing = await _champions.activeOf(week);
    if (standing is Err<WeekChampion?>) {
      return Result.err(standing.error);
    }
    final WeekChampion? champion = (standing as Ok<WeekChampion?>).value;
    if (champion == null) {
      return Result.err(
        AppError.invariant(
          'week.crown_not_found',
          'Week ${week.key} was crowned but no standing champion is read',
        ),
      );
    }
    final after = await _afterCrowning(week, champion, now, state: state);
    if (after is Err<AutoCrownOutcome?>) {
      return after;
    }
    return Result.ok(
      AutoCrownOutcome(label: week.key, step: AutoCrownStep.crowned),
    );
  }

  /// Scores again, and posts, the results of [week] whose points are not
  /// all in; the crowning comes on a later run, once nothing is left.
  Future<Result<AutoCrownOutcome?>> _rescorePending(WeekWindow week) async {
    final idsResult = await _store.toRescore(week);
    if (idsResult is Err<List<FixtureRef>>) {
      return Result.err(idsResult.error);
    }
    final List<FixtureRef> ids = (idsResult as Ok<List<FixtureRef>>).value;
    final stuck = <String>[
      for (final fixture in ids)
        if ((_rescoredTimes[fixture.value] ?? 0) >= maxRescores) fixture.value,
    ];
    if (stuck.isNotEmpty) {
      // Scored again and posted [maxRescores] times and still not right: the
      // crowning waits, and the failure goes to the error log.
      return Result.err(
        AppError.invariant(
          'champion.rescore_stuck',
          'Week ${week.key}: points still not all in after '
              '$maxRescores rescores: ${stuck.join(', ')}',
        ),
      );
    }
    AppError? failure;
    for (final fixture in ids) {
      _rescoredTimes[fixture.value] = (_rescoredTimes[fixture.value] ?? 0) + 1;
      final rescored = await _rescore(fixtureId: fixture.value);
      if (rescored is Err<void>) {
        failure ??= rescored.error;
      }
    }
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok(
      AutoCrownOutcome(
        label: week.key,
        step: AutoCrownStep.rescored,
        note: '${ids.length}',
      ),
    );
  }

  Future<Result<AutoCrownOutcome?>> _afterCrowning(
    WeekWindow week,
    WeekChampion champion,
    DateTime now, {
    WeekCrownState? state,
  }) async {
    final ownerResult = await _ownerId();
    if (ownerResult is Err<UserId>) {
      return Result.err(ownerResult.error);
    }
    final UserId owner = (ownerResult as Ok<UserId>).value;

    final podiumResult = await _ensurePodium(week, champion, owner, now);
    if (podiumResult is Err<List<WeekPodiumPlace>>) {
      return Result.err(podiumResult.error);
    }
    final List<WeekPodiumPlace> podium =
        (podiumResult as Ok<List<WeekPodiumPlace>>).value;

    final noted = await _notices.noteOnce(
      week: week,
      kind: 'crowned',
      signature: 'crowned',
    );
    if (noted is Err<bool>) {
      return Result.err(noted.error);
    }
    if ((noted as Ok<bool>).value) {
      final told = await _tellCrowned(week, champion, podium, now, state);
      if (told is Err<void>) {
        return Result.err(told.error);
      }
    }

    if (champion.source != WeekCrownSource.auto) {
      // An owner's crowning is his decision, with its reason.
      return Result.ok(
        AutoCrownOutcome(label: week.key, step: AutoCrownStep.settled),
      );
    }
    return _compareAfterCrowning(week, champion, podium);
  }

  /// Answers the podium already set, or sets it from the final board: the
  /// first two players after the champion, in the board's own order.
  Future<Result<List<WeekPodiumPlace>>> _ensurePodium(
    WeekWindow week,
    WeekChampion champion,
    UserId owner,
    DateTime now,
  ) async {
    final existing = await _podium.of(week);
    if (existing is Err<List<WeekPodiumPlace>>) {
      return existing;
    }
    if ((existing as Ok<List<WeekPodiumPlace>>).value.isNotEmpty) {
      return existing;
    }

    final topResult = await _board.top(week, limit: topPlaces);
    if (topResult is Err<List<WeekBoardEntry>>) {
      return Result.err(topResult.error);
    }
    final next = <WeekBoardEntry>[
      for (final line in (topResult as Ok<List<WeekBoardEntry>>).value)
        if (line.userId != champion.userId) line,
    ];
    final toSet = <PodiumPlaceToSet>[
      for (var i = 0; i < next.length && i < podiumPlaces.length; i++)
        PodiumPlaceToSet(
          place: podiumPlaces[i],
          userId: next[i].userId,
          points: next[i].points,
          exactCount: next[i].exactCount,
          decidedCount: next[i].decidedCount,
        ),
    ];
    if (toSet.isEmpty) {
      return const Result.ok(<WeekPodiumPlace>[]);
    }
    final stored = await _podium.set(
      week: week,
      places: toSet,
      setBy: owner,
      setAt: now,
    );
    if (stored is Err<void>) {
      return Result.err(stored.error);
    }
    return _podium.of(week);
  }

  Future<Result<void>> _tellCrowned(
    WeekWindow week,
    WeekChampion champion,
    List<WeekPodiumPlace> podium,
    DateTime now,
    WeekCrownState? known,
  ) async {
    final Result<WeekCrownState> read = known != null
        ? Result.ok(known)
        : await _store.stateOf(
            week: week,
            now: now,
            postponedAfter: postponedAfter,
          );
    if (read is Err<WeekCrownState>) {
      return Result.err(read.error);
    }
    final WeekCrownState state = (read as Ok<WeekCrownState>).value;

    final lines = <String>[
      'البطل: ${champion.displayName} بـ${champion.points} نقطة '
          '(${champion.exactCount} نتيجة دقيقة).',
      for (final place in podium)
        '${place.place == 2 ? 'الثاني' : 'الثالث'}: ${place.displayName} '
            'بـ${place.points} نقطة (${place.exactCount} نتيجة دقيقة).',
      if (state.skipped > 0)
        'مباريات لم تُحسب لأنها بلا نتيجة (مؤجلة أو ملغاة): '
            '${state.skippedNames ?? state.skipped}.',
      'تمّ بعد آخر نتيجة في الأسبوع وبعد احتساب كل النقاط. أضف صور '
          'المتوَّجين من لوحة المشرف ← الترتيب والأبطال ← بطل الأسبوع.',
    ];
    return _owner.tell(
      title: 'تُوِّج أسبوع ${week.key}',
      body: lines.join('\n'),
    );
  }

  Future<Result<AutoCrownOutcome?>> _compareAfterCrowning(
    WeekWindow week,
    WeekChampion champion,
    List<WeekPodiumPlace> podium,
  ) async {
    final writtenResult = await _store.resultsWrittenAfter(
      week: week,
      since: champion.crownedAt,
    );
    if (writtenResult is Err<DateTime?>) {
      return Result.err(writtenResult.error);
    }
    final DateTime? written = (writtenResult as Ok<DateTime?>).value;
    final settled = AutoCrownOutcome(
      label: week.key,
      step: AutoCrownStep.settled,
    );
    if (written == null || _compared[week.key] == written) {
      return Result.ok(settled);
    }

    final int shown = 1 + podium.length;
    final topResult = await _board.top(week, limit: shown);
    if (topResult is Err<List<WeekBoardEntry>>) {
      return Result.err(topResult.error);
    }
    final List<WeekBoardEntry> lines =
        (topResult as Ok<List<WeekBoardEntry>>).value;
    _compared[week.key] = written;

    final then = <String>[
      champion.userId.value,
      for (final place in podium) place.userId.value,
    ];
    final now = <String>[
      for (final line in lines.take(shown)) line.userId.value,
    ];
    final bool tieForFirst =
        lines.length > 1 && WeekBoard.levelForCrown(lines[1], lines.first);
    if (now.join(',') == then.join(',') && !tieForFirst) {
      return Result.ok(settled);
    }

    final order = <String>[
      for (var i = 0; i < lines.length && i < shown; i++)
        '${i + 1}. ${lines[i].displayName} '
            '(${lines[i].points} نقطة، ${lines[i].exactCount} دقيقة)',
    ];
    final told = await _tellOnce(
      week,
      kind: 'changed',
      signature: now.join(','),
      title: 'تغيّر ترتيب أسبوع ${week.key} بعد تتويجه',
      body:
          'سُجّلت نتيجة أو عُدّلت بعد تتويج أسبوع ${week.key}، فصار أوائل '
          'ترتيبه النهائي:\n${order.join('\n')}\n'
          'التتويج والمنصة المسجّلان لا يتغيّران تلقائيًا: راجعهما.',
    );
    if (told is Err<void>) {
      return Result.err(told.error);
    }
    return Result.ok(
      AutoCrownOutcome(label: week.key, step: AutoCrownStep.changed),
    );
  }

  /// The one of [leaders] whose account is the oldest, or null when that is
  /// not known: an age is missing, or two accounts were created at the same
  /// instant.
  static WeekBoardEntry? _oldestAccount(List<WeekBoardEntry> leaders) {
    WeekBoardEntry? oldest;
    DateTime? oldestAt;
    bool unique = true;
    for (final line in leaders) {
      final DateTime? at = line.joinedAt;
      if (at == null) {
        return null;
      }
      if (oldestAt == null || at.isBefore(oldestAt)) {
        oldest = line;
        oldestAt = at;
        unique = true;
      } else if (at.isAtSameMomentAs(oldestAt)) {
        unique = false;
      }
    }
    return unique ? oldest : null;
  }

  /// Tells the owner [title] / [body] about [week] unless he was already
  /// told [kind] / [signature].
  Future<Result<void>> _tellOnce(
    WeekWindow week, {
    required String kind,
    required String signature,
    required String title,
    required String body,
  }) async {
    final noted = await _notices.noteOnce(
      week: week,
      kind: kind,
      signature: signature,
    );
    if (noted is Err<bool>) {
      return Result.err(noted.error);
    }
    if (!(noted as Ok<bool>).value) {
      return const Result.ok(null);
    }
    return _owner.tell(title: title, body: body);
  }

  /// The owner's seat the crowning and the podium are made as.
  Future<Result<UserId>> _ownerId() async {
    final ownerResult = await _owner.ownerId();
    if (ownerResult is Err<UserId?>) {
      return Result.err(ownerResult.error);
    }
    final UserId? owner = (ownerResult as Ok<UserId?>).value;
    if (owner == null) {
      return const Result.err(
        AppError.invariant(
          'week.owner_missing',
          'No owner seat is held by an active admin account',
        ),
      );
    }
    return Result.ok(owner);
  }

  static String _names(List<WeekBoardEntry> lines) =>
      lines.map((line) => line.displayName).join(' و');
}
