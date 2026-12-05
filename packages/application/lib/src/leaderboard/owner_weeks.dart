/// The owners' page of the weekly contest (script 417): the latest weeks, one
/// week as the owner reads it before he crowns, his crowning or his
/// replacement of a champion, and the celebration picture.
library;

import 'package:application/src/common/clock.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/leaderboard/auto_crown_weeks.dart';
import 'package:application/src/leaderboard/ports/month_podium_repository.dart'
    show PodiumPlaceToSet;
import 'package:application/src/leaderboard/ports/week_champion_repository.dart';
import 'package:application/src/leaderboard/ports/week_crown_store.dart';
import 'package:application/src/leaderboard/ports/week_podium_repository.dart';
import 'package:application/src/leaderboard/week_final_board.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NK417_01
/// One week in the owners' list.
final class OwnerWeekSummary {
  /// Creates the line.
  const OwnerWeekSummary({
    required this.week,
    required this.isOver,
    required this.podium,
    this.champion,
  });

  /// The week.
  final WeekWindow week;

  /// Whether the week has closed.
  final bool isOver;

  /// The standing champion, or null while the week has none.
  final WeekChampion? champion;

  /// The standing second and third places.
  final List<WeekPodiumPlace> podium;
}

/// One week as the owner reads it before he crowns or replaces its champion.
final class OwnerWeekDetail {
  /// Creates the page.
  const OwnerWeekDetail({
    required this.week,
    required this.isOver,
    required this.state,
    required this.history,
    required this.podium,
    required this.board,
    required this.leaderCount,
    this.champion,
  });

  /// The week.
  final WeekWindow week;

  /// Whether the week has closed.
  final bool isOver;

  /// Where the week stands: matches still to come, postponed ones, points
  /// not all in.
  final WeekCrownState state;

  /// The standing champion, or null while the week has none.
  final WeekChampion? champion;

  /// Every crowning of the week, oldest first, the archived ones included.
  final List<WeekChampion> history;

  /// The standing second and third places.
  final List<WeekPodiumPlace> podium;

  /// The top of the week's board, never cutting a tie for first place.
  final List<WeekBoardEntry> board;

  /// How many of the first [board] lines are level for the crown.
  final int leaderCount;
}

/// What a crowning by the owner did.
final class OwnerWeekCrowned {
  /// Creates the answer.
  const OwnerWeekCrowned({required this.replaced, required this.detail});

  /// Whether it replaced a standing crowning.
  final bool replaced;

  /// The week as it stands now.
  final OwnerWeekDetail detail;
}

/// The owners' page of the weekly contest.
///
/// Only an owner -- an active admin holding an owner seat, primary or backup
/// ([OwnerNotices.isOwner]) -- reads or changes anything here; any other
/// admin is refused (`admin.owner_only`) and a plain player is refused by the
/// role gate first. It fails closed: a failed lookup refuses.
///
/// **Crowning.** Any player on the week's board may be crowned once the week
/// is over, with a mandatory reason of 1 to 500 characters. With no standing
/// champion it crowns; with one it replaces it, and the old crowning stays
/// archived, never deleted. A player standing on the podium leaves it first
/// (the database refuses a champion who stands on it), in a step of its own:
/// if the crowning then fails, the place stays vacated and the same request
/// is tried again. The port replaces the whole podium, so the player who
/// keeps his place is set again without his celebration picture: the owner
/// sets it again.
///
/// The owners' `week_crowning` switch stops the server's crowning only: an
/// owner seat crowns by hand with it off, as `CrowningGuard` lets the month's
/// once he has checked the points, so nothing here reads it.
///
/// Never throws; returns a typed [Result].
final class OwnerWeeks {
  /// Creates the use-case over its collaborators.
  const OwnerWeeks({
    required WeekChampionRepository champions,
    required WeekPodiumRepository podium,
    required WeekCrownStore store,
    required WeekFinalBoard board,
    required OwnerNotices owner,
    required Clock clock,
  }) : _champions = champions,
       _podium = podium,
       _store = store,
       _board = board,
       _owner = owner,
       _clock = clock;

  final WeekChampionRepository _champions;
  final WeekPodiumRepository _podium;
  final WeekCrownStore _store;
  final WeekFinalBoard _board;
  final OwnerNotices _owner;
  final Clock _clock;

  /// How many weeks the owners' list shows, the current one first.
  static const int listedWeeks = 12;

  /// How many lines of a week's board the owner reads.
  static const int boardShown = 20;

  /// The longest reason an owner may give, in characters.
  static const int reasonMaxLength = 500;

  static const int _podiumPlacesPerWeek = 2;

  static const AppError _notStarted = AppError.validation(
    'week.not_started',
    'That week has not started yet',
  );

  /// The latest [listedWeeks] weeks, the current one first, each with its
  /// standing champion and podium.
  Future<Result<List<OwnerWeekSummary>>> list({
    required AuthenticatedUser principal,
  }) async {
    final Result<UserId> gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) {
      return Result.err(gate.error);
    }
    final DateTime now = _clock.nowUtc();

    final championsResult = await _champions.list(limit: listedWeeks);
    if (championsResult is Err<List<WeekChampion>>) {
      return Result.err(championsResult.error);
    }
    final placesResult = await _podium.list(
      limit: listedWeeks * _podiumPlacesPerWeek,
    );
    if (placesResult is Err<List<WeekPodiumPlace>>) {
      return Result.err(placesResult.error);
    }
    final championOf = <String, WeekChampion>{
      for (final champion in (championsResult as Ok<List<WeekChampion>>).value)
        champion.week.key: champion,
    };
    final List<WeekPodiumPlace> places =
        (placesResult as Ok<List<WeekPodiumPlace>>).value;

    final weeks = <OwnerWeekSummary>[];
    WeekWindow week = WeekWindow.containing(now);
    for (var i = 0; i < listedWeeks; i++) {
      weeks.add(
        OwnerWeekSummary(
          week: week,
          isOver: week.isOverAt(now),
          champion: championOf[week.key],
          podium: <WeekPodiumPlace>[
            for (final place in places)
              if (place.week == week) place,
          ],
        ),
      );
      week = WeekWindow.containing(
        week.startAt.subtract(const Duration(milliseconds: 1)),
      );
    }
    return Result.ok(List<OwnerWeekSummary>.unmodifiable(weeks));
  }

  /// One week for the owner: [week] is its Monday, `YYYY-MM-DD`. Refused: a
  /// start that is not that shape or not a real day
  /// (`week.start_malformed`), not a Monday (`week.not_monday`), or a week
  /// that has not opened (`week.not_started`).
  Future<Result<OwnerWeekDetail>> get({
    required AuthenticatedUser principal,
    required String week,
  }) async {
    final Result<UserId> gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) {
      return Result.err(gate.error);
    }
    final Result<WeekWindow> parsed = WeekWindow.tryParse(week);
    if (parsed is Err<WeekWindow>) {
      return Result.err(parsed.error);
    }
    final WeekWindow window = (parsed as Ok<WeekWindow>).value;
    final DateTime now = _clock.nowUtc();
    if (!window.hasStartedAt(now)) {
      return const Result.err(_notStarted);
    }
    return _detail(window, now);
  }

  /// Crowns [userId] as the champion of [week], or replaces the standing
  /// champion by him, with [reason].
  ///
  /// Refused: the week or the user is malformed, the reason is missing or
  /// longer than [reasonMaxLength] (`week.reason_required`,
  /// `week.reason_too_long`), the week has not opened (`week.not_started`) or
  /// is not over (`week.not_over`), the player is not on the week's board
  /// (`week.player_not_in_week`), or he already is the champion
  /// (`week.same_champion`). The database's own refusals come back as they
  /// are (`week.already_crowned`, `week.player_on_podium`).
  Future<Result<OwnerWeekCrowned>> crown({
    required AuthenticatedUser principal,
    required String week,
    required String userId,
    String? reason,
  }) async {
    final Result<UserId> gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) {
      return Result.err(gate.error);
    }
    final UserId owner = (gate as Ok<UserId>).value;

    final Result<WeekWindow> parsedWeek = WeekWindow.tryParse(week);
    if (parsedWeek is Err<WeekWindow>) {
      return Result.err(parsedWeek.error);
    }
    final WeekWindow window = (parsedWeek as Ok<WeekWindow>).value;
    final Result<UserId> parsedUser = UserId.tryParse(userId);
    if (parsedUser is Err<UserId>) {
      return Result.err(parsedUser.error);
    }
    final UserId target = (parsedUser as Ok<UserId>).value;
    final Result<String> cleaned = _cleanReason(reason);
    if (cleaned is Err<String>) {
      return Result.err(cleaned.error);
    }
    final String why = (cleaned as Ok<String>).value;

    final DateTime now = _clock.nowUtc();
    if (!window.hasStartedAt(now)) {
      return const Result.err(_notStarted);
    }
    if (!window.isOverAt(now)) {
      return const Result.err(
        AppError.invariant('week.not_over', 'لا يُتوَّج أسبوع قبل أن ينتهي.'),
      );
    }

    final activeResult = await _champions.activeOf(window);
    if (activeResult is Err<WeekChampion?>) {
      return Result.err(activeResult.error);
    }
    final WeekChampion? standing = (activeResult as Ok<WeekChampion?>).value;
    if (standing != null && standing.userId == target) {
      return const Result.err(
        AppError.invariant(
          'week.same_champion',
          'هذا اللاعب هو بطل الأسبوع الحالي.',
        ),
      );
    }

    final boardResult = await _board.board(window);
    if (boardResult is Err<WeekBoard>) {
      return Result.err(boardResult.error);
    }
    final WeekBoard weekBoard = (boardResult as Ok<WeekBoard>).value;
    WeekBoardEntry? line;
    for (final WeekBoardEntry entry in weekBoard.entries) {
      if (entry.userId == target) {
        line = entry;
        break;
      }
    }
    if (line == null) {
      return const Result.err(
        AppError.invariant(
          'week.player_not_in_week',
          'هذا اللاعب لم يلعب في هذا الأسبوع.',
        ),
      );
    }
    final toCrown = WeekChampionToCrown(
      userId: target,
      points: line.points,
      exactCount: line.exactCount,
      decidedCount: line.decidedCount,
    );

    final vacated = await _leavePodium(window, target, owner, now);
    if (vacated is Err<void>) {
      return Result.err(vacated.error);
    }

    final Result<void> written = standing == null
        ? await _champions.crown(
            week: window,
            champion: toCrown,
            source: WeekCrownSource.owner,
            crownedBy: owner,
            crownedAt: now,
            reason: why,
          )
        : await _champions.replace(
            week: window,
            champion: toCrown,
            reason: why,
            replacedBy: owner,
            replacedAt: now,
          );
    if (written is Err<void>) {
      return Result.err(written.error);
    }

    final detail = await _detail(window, now);
    if (detail is Err<OwnerWeekDetail>) {
      return Result.err(detail.error);
    }
    return Result.ok(
      OwnerWeekCrowned(
        replaced: standing != null,
        detail: (detail as Ok<OwnerWeekDetail>).value,
      ),
    );
  }

  /// Sets or replaces the celebration picture of [userId], standing as the
  /// champion or on the podium of [week]. The picture follows the avatar
  /// rules (`User.validateAvatar`: 512 KB, JPEG / PNG / WEBP). A player with
  /// no standing place in the week is `week.place_not_found`.
  Future<Result<OwnerWeekDetail>> setPhoto({
    required AuthenticatedUser principal,
    required String week,
    required String userId,
    required List<int> bytes,
    required String mime,
  }) async {
    final Result<UserId> gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) {
      return Result.err(gate.error);
    }
    final Result<WeekWindow> parsedWeek = WeekWindow.tryParse(week);
    if (parsedWeek is Err<WeekWindow>) {
      return Result.err(parsedWeek.error);
    }
    final WeekWindow window = (parsedWeek as Ok<WeekWindow>).value;
    final Result<UserId> parsedUser = UserId.tryParse(userId);
    if (parsedUser is Err<UserId>) {
      return Result.err(parsedUser.error);
    }
    final Result<void> validated = User.validateAvatar(bytes.length, mime);
    if (validated is Err<void>) {
      return Result.err(validated.error);
    }

    final DateTime now = _clock.nowUtc();
    final stored = await _champions.setPhoto(
      week: window,
      user: (parsedUser as Ok<UserId>).value,
      bytes: bytes,
      mime: mime,
      now: now,
    );
    if (stored is Err<bool>) {
      return Result.err(stored.error);
    }
    if (!(stored as Ok<bool>).value) {
      return const Result.err(
        AppError.invariant(
          'week.place_not_found',
          'هذا اللاعب بلا مركز قائم في هذا الأسبوع.',
        ),
      );
    }
    return _detail(window, now);
  }

  /// Takes [target] off the standing podium of [week], leaving the other
  /// places as they are. A player not on it changes nothing.
  Future<Result<void>> _leavePodium(
    WeekWindow week,
    UserId target,
    UserId owner,
    DateTime now,
  ) async {
    final placesResult = await _podium.of(week);
    if (placesResult is Err<List<WeekPodiumPlace>>) {
      return Result.err(placesResult.error);
    }
    final List<WeekPodiumPlace> places =
        (placesResult as Ok<List<WeekPodiumPlace>>).value;
    if (!places.any((place) => place.userId == target)) {
      return const Result.ok(null);
    }
    return _podium.replace(
      week: week,
      places: <PodiumPlaceToSet>[
        for (final place in places)
          if (place.userId != target)
            PodiumPlaceToSet(
              place: place.place,
              userId: place.userId,
              points: place.points,
              exactCount: place.exactCount,
              decidedCount: place.decidedCount,
            ),
      ],
      replacedBy: owner,
      replacedAt: now,
    );
  }

  Future<Result<OwnerWeekDetail>> _detail(WeekWindow week, DateTime now) async {
    final stateResult = await _store.stateOf(
      week: week,
      now: now,
      postponedAfter: AutoCrownWeeks.postponedAfter,
    );
    if (stateResult is Err<WeekCrownState>) {
      return Result.err(stateResult.error);
    }
    final activeResult = await _champions.activeOf(week);
    if (activeResult is Err<WeekChampion?>) {
      return Result.err(activeResult.error);
    }
    final historyResult = await _champions.historyOf(week);
    if (historyResult is Err<List<WeekChampion>>) {
      return Result.err(historyResult.error);
    }
    final podiumResult = await _podium.of(week);
    if (podiumResult is Err<List<WeekPodiumPlace>>) {
      return Result.err(podiumResult.error);
    }
    final topResult = await _board.top(week, limit: boardShown);
    if (topResult is Err<List<WeekBoardEntry>>) {
      return Result.err(topResult.error);
    }
    final List<WeekBoardEntry> lines =
        (topResult as Ok<List<WeekBoardEntry>>).value;
    final int leaders = lines.isEmpty
        ? 0
        : lines
              .takeWhile((line) => WeekBoard.levelForCrown(line, lines.first))
              .length;

    return Result.ok(
      OwnerWeekDetail(
        week: week,
        isOver: week.isOverAt(now),
        state: (stateResult as Ok<WeekCrownState>).value,
        champion: (activeResult as Ok<WeekChampion?>).value,
        history: (historyResult as Ok<List<WeekChampion>>).value,
        podium: (podiumResult as Ok<List<WeekPodiumPlace>>).value,
        board: lines,
        leaderCount: leaders,
      ),
    );
  }

  static Result<String> _cleanReason(String? raw) {
    final String trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return const Result.err(
        AppError.validation(
          'week.reason_required',
          'اكتب سبب التتويج أو الاستبدال.',
        ),
      );
    }
    if (trimmed.runes.length > reasonMaxLength) {
      return const Result.err(
        AppError.validation('week.reason_too_long', 'السبب أطول من 500 حرف.'),
      );
    }
    return Result.ok(trimmed);
  }

  /// The owner's own id, or the refusal: an active admin holding an owner
  /// seat. A failed lookup refuses.
  Future<Result<UserId>> _ownerOnly(AuthenticatedUser principal) async {
    final Result<AuthenticatedUser> role = Authorization.requireRole(
      principal,
      PlatformRole.admin,
    );
    if (role is Err<AuthenticatedUser>) {
      return Result.err(role.error);
    }
    final bool seated = switch (await _owner.isOwner(principal.userId)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (!seated) {
      return const Result.err(
        AppError.invariant(
          'admin.owner_only',
          'بطل الأسبوع للمشرف المالك وحده.',
        ),
      );
    }
    return Result.ok(principal.userId);
  }
}
