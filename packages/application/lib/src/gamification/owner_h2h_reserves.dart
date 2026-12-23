import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/ports/h2h_reserve_roster.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The reserves of a head-to-head month, from January 2027: the owner names
/// them by email. They hold no seat until one is called up for an absent
/// player. The database keeps them to three.
///
/// Only an owner seat reads or changes them; a failed lookup refuses.
///
/// Never throws.
// NK451a
final class OwnerH2hReserves {
  /// Creates the use-case over its collaborators.
  const OwnerH2hReserves({
    required H2hReserveRoster roster,
    required OwnerNotices owner,
    required IdGenerator idGenerator,
  }) : _roster = roster,
       _owner = owner,
       _ids = idGenerator;

  final H2hReserveRoster _roster;
  final OwnerNotices _owner;
  final IdGenerator _ids;

  /// The reserves of [month] (`YYYY-MM-01`).
  Future<Result<List<H2hReserveEntry>>> list({
    required AuthenticatedUser principal,
    required String? month,
  }) async {
    final gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) return Result.err(gate.error);
    final parsed = monthOf(month);
    if (parsed is Err<DateTime>) return Result.err(parsed.error);
    return _roster.listOf((parsed as Ok<DateTime>).value);
  }

  /// Adds the account of [email] to the reserves of [month].
  Future<Result<bool>> add({
    required AuthenticatedUser principal,
    required String? month,
    required String? email,
  }) => _change(principal, month, email, _roster.add);

  /// Takes the account of [email] off the reserves of [month].
  Future<Result<bool>> remove({
    required AuthenticatedUser principal,
    required String? month,
    required String? email,
  }) => _change(principal, month, email, _roster.remove);

  Future<Result<bool>> _change(
    AuthenticatedUser principal,
    String? month,
    String? email,
    Future<Result<bool>> Function({
      required DateTime monthStart,
      required String email,
      required UserId by,
      required String logId,
    })
    write,
  ) async {
    final gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) return Result.err(gate.error);
    final parsed = monthOf(month);
    if (parsed is Err<DateTime>) return Result.err(parsed.error);
    final address = email?.trim() ?? '';
    if (!address.contains('@') || address.length > 254) {
      return const Result.err(
        AppError.validation(
          'h2h.email_invalid',
          'Field "email" must be an email address',
        ),
      );
    }
    return write(
      monthStart: (parsed as Ok<DateTime>).value,
      email: address,
      by: (gate as Ok<UserId>).value,
      logId: _ids.newUuid(),
    );
  }

  /// The first day of a month from January 2027 on.
  static Result<DateTime> monthOf(String? raw) {
    final match = RegExp(r'^(\d{4})-(\d{2})-01$').firstMatch(raw ?? '');
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      if (year >= 2027 && month >= 1 && month <= 12) {
        return Result.ok(DateTime.utc(year, month));
      }
    }
    return const Result.err(
      AppError.validation(
        'h2h.month_invalid',
        'Field "month" must be YYYY-MM-01, from 2027-01-01',
      ),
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
        AppError.invariant('admin.owner_only', 'الاحتياط للمشرف المالك وحده.'),
      );
    }
    return Result.ok(principal.userId);
  }
}
