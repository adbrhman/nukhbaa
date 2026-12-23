import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/owner_h2h_reserves.dart';
import 'package:application/src/gamification/ports/h2h_owner_points_store.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NK451b
/// The league points the owner adds, from January 2027, to a player who
/// went down or came up for absence. They count in the duel table only,
/// never in prediction points.
///
/// Only an owner seat reads or adds them; a failed lookup refuses.
///
/// Never throws.
final class OwnerH2hPoints {
  /// Creates the use-case over its collaborators.
  const OwnerH2hPoints({
    required H2hOwnerPointsStore store,
    required OwnerNotices owner,
    required IdGenerator idGenerator,
  }) : _store = store,
       _owner = owner,
       _ids = idGenerator;

  final H2hOwnerPointsStore _store;
  final OwnerNotices _owner;
  final IdGenerator _ids;

  /// The moved players and the additions of [month] (`YYYY-MM-01`).
  Future<Result<OwnerH2hPointsSheet>> list({
    required AuthenticatedUser principal,
    required String? month,
  }) async {
    final gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) return Result.err(gate.error);
    final parsed = OwnerH2hReserves.monthOf(month);
    if (parsed is Err<DateTime>) return Result.err(parsed.error);
    final start = (parsed as Ok<DateTime>).value;
    final players = await _store.movedOf(start);
    if (players is Err<List<H2hMovedPlayer>>) {
      return Result.err(players.error);
    }
    final entries = await _store.entriesOf(start);
    if (entries is Err<List<H2hOwnerPointsEntry>>) {
      return Result.err(entries.error);
    }
    return Result.ok(
      OwnerH2hPointsSheet(
        players: (players as Ok<List<H2hMovedPlayer>>).value,
        entries: (entries as Ok<List<H2hOwnerPointsEntry>>).value,
      ),
    );
  }

  /// Adds [points] league points to [userId] in [month], saying why.
  Future<Result<void>> add({
    required AuthenticatedUser principal,
    required String? month,
    required String? userId,
    required int? points,
    required String? reason,
  }) async {
    final gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) return Result.err(gate.error);
    final parsed = OwnerH2hReserves.monthOf(month);
    if (parsed is Err<DateTime>) return Result.err(parsed.error);
    final user = UserId.tryParse(userId);
    if (user is Err<UserId>) return Result.err(user.error);
    // The column is a smallint.
    if (points == null || points == 0 || points.abs() > 32767) {
      return const Result.err(
        AppError.validation(
          'h2h.points_invalid',
          'Field "points" must be a whole number other than zero',
        ),
      );
    }
    final why = reason?.trim() ?? '';
    if (why.isEmpty || why.length > 300) {
      return const Result.err(
        AppError.validation(
          'h2h.reason_required',
          'Field "reason" must be a text of 1 to 300 characters',
        ),
      );
    }
    return _store.add(
      id: _ids.newUuid(),
      logId: _ids.newUuid(),
      monthStart: (parsed as Ok<DateTime>).value,
      userId: (user as Ok<UserId>).value,
      points: points,
      reason: why,
      by: (gate as Ok<UserId>).value,
    );
  }

  Future<Result<UserId>> _ownerOnly(AuthenticatedUser principal) async {
    final role = Authorization.requireRole(principal, PlatformRole.admin);
    if (role is Err<AuthenticatedUser>) return Result.err(role.error);
    final seated = switch (await _owner.isOwner(principal.userId)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (!seated) {
      return const Result.err(
        AppError.invariant(
          'admin.owner_only',
          '\u0627\u0644\u0646\u0642\u0627\u0637 \u0644\u0644\u0645\u0634\u0631\u0641 \u0627\u0644\u0645\u0627\u0644\u0643 \u0648\u062d\u062f\u0647.',
        ),
      );
    }
    return Result.ok(principal.userId);
  }
}

/// What the owner reads of a month's points.
final class OwnerH2hPointsSheet {
  /// Creates a sheet.
  const OwnerH2hPointsSheet({required this.players, required this.entries});

  /// Who may get points.
  final List<H2hMovedPlayer> players;

  /// What was added, oldest first.
  final List<H2hOwnerPointsEntry> entries;
}
