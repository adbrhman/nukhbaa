import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:shared/shared.dart';

/// Short-lived, in-process caches in front of [UserDirectory]'s two hot
/// reads.
///
/// [findUser] runs on every authenticated request (the role/status
/// reconciliation in `AuthenticateRequest`), which made it the most frequent
/// statement against the database. Holding a user for [userTtl] turns a
/// burst of requests from one person into one query.
///
/// [readAvatar] moves up to 512 KB per call from `identity.users`, and a
/// device that drops its in-memory copy fetches the same picture again.
/// Holding it here serves repeats without touching the database.
///
/// Every write that goes through this directory refreshes or drops its own
/// entry, and [forget] lets the admin path (suspend/reinstate, which writes
/// through a different repository) drop a user at once, so a status change
/// takes effect on the next request rather than after [userTtl].
final class CachedUserDirectory implements UserDirectory {
  /// Wraps [inner]; [now] is injectable for tests.
  CachedUserDirectory(
    this._inner, {
    Duration userTtl = const Duration(seconds: 30),
    Duration avatarTtl = const Duration(hours: 6),
    int maxUsers = 1024,
    int maxAvatars = 160,
    Duration offsetTtl = const Duration(hours: 12),
    int maxOffsets = 4096,
    DateTime Function() now = DateTime.now,
    void Function()? onNameChanged,
  }) : _onNameChanged = onNameChanged,
       _users = TtlCache<String, User>(
         ttl: userTtl,
         maxEntries: maxUsers,
         now: now,
       ),
       _avatars = TtlCache<String, StoredAvatar>(
         ttl: avatarTtl,
         maxEntries: maxAvatars,
         now: now,
       ),
       _offsets = TtlCache<String, int>(
         ttl: offsetTtl,
         maxEntries: maxOffsets,
         now: now,
       );

  final UserDirectory _inner;

  /// Called after a rename (failed ones too) and on [forget] (an admin's
  /// change, a deleted account), so the names held for the boards
  /// (`CachedParticipantReader`, script 192) are read again.
  final void Function()? _onNameChanged;
  final TtlCache<String, User> _users;
  final TtlCache<String, StoredAvatar> _avatars;
  final TtlCache<String, int> _offsets;

  /// Drops every held user and picture: a write made outside this
  /// server (CacheEpochWatcher, migration 0194).
  void forgetAll() {
    _users.clear();
    _avatars.clear();
    _onNameChanged?.call();
  }

  /// Drops [id]'s cached user so the next read comes from the database.
  void forget(UserId id) {
    _users.remove(id.value);
    // A deleted account's picture is erased: never serve it from here.
    _avatars.remove(id.value);
    _onNameChanged?.call();
  }

  @override
  Future<Result<User?>> findUser(UserId id) async {
    final User? cached = _users.read(id.value);
    if (cached != null) {
      return Result.ok(cached);
    }
    final int startedAt = _users.generation;
    final Result<User?> result = await _inner.findUser(id);
    if (result case Ok<User?>(value: final User user)) {
      _users.write(id.value, user, startedAt: startedAt);
    }
    return result;
  }

  @override
  Future<Result<User>> ensureUser(AuthenticatedUser principal) async =>
      _remember(await _inner.ensureUser(principal));

  @override
  Future<Result<User>> updateDisplayName(
    UserId userId,
    String displayName,
  ) async {
    final Result<User> result = await _inner.updateDisplayName(
      userId,
      displayName,
    );
    _onNameChanged?.call();
    return _remember(result);
  }

  /// A matched write is held like any other. No row matched (another
  /// request chose the name first, audit 33) or a failed write drops the
  /// held user, so the next read shows the stored name.
  @override
  Future<Result<User?>> replaceDisplayName(
    UserId userId, {
    required String expected,
    required String displayName,
  }) async {
    final Result<User?> result = await _inner.replaceDisplayName(
      userId,
      expected: expected,
      displayName: displayName,
    );
    _onNameChanged?.call();
    if (result case Ok<User?>(value: final User user)) {
      _users.replace(user.id.value, user);
    } else {
      _users.remove(userId.value);
    }
    return result;
  }

  /// The app reports its offset on every start (script 101): an offset this
  /// directory wrote for the same player within `offsetTtl` is not written
  /// again. Only this method writes `utc_offset_minutes`, and a failed write
  /// is not remembered.
  @override
  Future<Result<void>> updateUtcOffsetMinutes(
    UserId userId,
    int minutes,
  ) async {
    if (_offsets.read(userId.value) == minutes) {
      return const Result.ok(null);
    }
    final int startedAt = _offsets.generation;
    final Result<void> result = await _inner.updateUtcOffsetMinutes(
      userId,
      minutes,
    );
    if (result is Ok<void>) {
      _offsets.write(userId.value, minutes, startedAt: startedAt);
    }
    return result;
  }

  @override
  Future<Result<User>> setAvatar(
    UserId userId,
    List<int> bytes,
    String mime,
  ) async {
    final Result<User> result = await _inner.setAvatar(userId, bytes, mime);
    _avatars.remove(userId.value);
    // NKegr15: the boards hold which players have a picture.
    _onNameChanged?.call();
    return _rememberOrForget(userId, result);
  }

  @override
  Future<Result<User>> clearAvatar(UserId userId) async {
    final Result<User> result = await _inner.clearAvatar(userId);
    _avatars.remove(userId.value);
    // NKegr15: the boards hold which players have a picture.
    _onNameChanged?.call();
    return _rememberOrForget(userId, result);
  }

  @override
  Future<Result<StoredAvatar?>> readAvatar(UserId userId) async {
    final StoredAvatar? cached = _avatars.read(userId.value);
    if (cached != null) {
      return Result.ok(cached);
    }
    final int startedAt = _avatars.generation;
    final Result<StoredAvatar?> result = await _inner.readAvatar(userId);
    if (result case Ok<StoredAvatar?>(value: final StoredAvatar avatar)) {
      _avatars.write(userId.value, avatar, startedAt: startedAt);
    }
    return result;
  }

  Result<User> _remember(Result<User> result) {
    if (result case Ok<User>(:final value)) {
      _users.replace(value.id.value, value);
    }
    return result;
  }

  Result<User> _rememberOrForget(UserId userId, Result<User> result) {
    if (result is Err<User>) {
      _users.remove(userId.value);
      return result;
    }
    return _remember(result);
  }
}
