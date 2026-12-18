import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// A one-value id generator for the tests that need a known row id.
final class FixedIds implements IdGenerator {
  const FixedIds(this._id);

  final String _id;

  @override
  String newUuid() => _id;
}

/// A fixed clock: [nowUtc] never moves.
final class FixedClock implements Clock {
  const FixedClock(this._now);

  final DateTime _now;

  @override
  DateTime nowUtc() => _now;
}

/// An in-memory audit trail with a scriptable failure (the harness's
/// own, small enough for the application package's tests to stand
/// alone).
final class InMemoryAuditLog implements AuditLogRepository {
  final List<AuditEntry> entries = [];

  AppError? _scriptedFailure;

  /// Scripts the next append to fail with [error].
  void failNextWith(AppError error) => _scriptedFailure = error;

  @override
  Future<Result<AuditEntry>> append(AuditEntry entry) async {
    final f = _scriptedFailure;
    _scriptedFailure = null;
    if (f != null) return Result.err(f);
    entries.add(entry);
    return Result.ok(entry);
  }

  @override
  Future<Result<List<AuditEntry>>> list({required int limit}) async =>
      Result.ok(List<AuditEntry>.of(entries));
}
