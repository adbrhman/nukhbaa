import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _uuid = '3f2b8c1e-9a4d-4e6f-8b2a-1c5d7e9f0a3b';
const _id = FriendDuelId(_uuid);
const _group = GroupId('7a1c2e3f-4b5d-4c6e-8f9a-0b1c2d3e4f5a');
const _creator = UserId('creator-1');
const _owner = UserId('owner-1');
final _t0 = DateTime.utc(2026, 12, 10, 12);
final _t1 = DateTime.utc(2026, 12, 11, 9);
final _t2 = DateTime.utc(2026, 12, 12, 18);

T _ok<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => fail('unexpected error: ${error.code}'),
};

String _code<T>(Result<T> result) => switch (result) {
  Ok<T>() => fail('expected an error'),
  Err<T>(:final error) => error.code,
};

Result<FriendDuel> _create({
  String name = 'Room',
  int size = 10,
  DateTime? createdAt,
  FriendDuelMode mode = FriendDuelMode.individual,
  int? teamSize,
}) => FriendDuel.create(
  id: _id,
  groupId: _group,
  creatorId: _creator,
  name: name,
  size: size,
  createdAt: createdAt ?? _t0,
  mode: mode,
  teamSize: teamSize,
);

FriendDuel _gathering() => _ok(_create());

FriendDuel _running() =>
    _ok(_ok(_gathering().markFull()).approve(by: _owner, at: _t1));

void main() {
  group('FriendDuelId', () {
    test('parses a UUID', () {
      expect(_ok(FriendDuelId.tryParse(_uuid)), _id);
      expect(
        _ok(FriendDuelId.tryParse(_uuid.toUpperCase())).value,
        _uuid.toUpperCase(),
      );
    });

    test('refuses an absent or malformed id', () {
      expect(
        _code(FriendDuelId.tryParse(null)),
        'gamification.friend_duel_id_empty',
      );
      expect(
        _code(FriendDuelId.tryParse('')),
        'gamification.friend_duel_id_empty',
      );
      expect(
        _code(FriendDuelId.tryParse('room-1')),
        'gamification.friend_duel_id_malformed',
      );
    });

    test('is not equal to another id type with the same value', () {
      expect(_id, isNot(equals(const GroupId(_uuid))));
    });
  });

  group('FriendDuelStatus', () {
    test('wire tokens match the column check of 0235', () {
      expect(
        [for (final s in FriendDuelStatus.values) s.wireValue],
        [
          'gathering',
          'awaiting_approval',
          'running',
          'final',
          'finished',
          'cancelled',
          'rejected',
        ],
      );
      for (final s in FriendDuelStatus.values) {
        expect(_ok(FriendDuelStatus.tryParse(s.wireValue)), s);
      }
      expect(
        _code(FriendDuelStatus.tryParse('suspended')),
        'friend_duel.status_unknown',
      );
      expect(
        _code(FriendDuelStatus.tryParse(null)),
        'friend_duel.status_unknown',
      );
    });

    test('moves only along the edges of the 0235 trigger', () {
      const edges = <String>{
        'gathering>awaiting_approval',
        'gathering>cancelled',
        'awaiting_approval>gathering',
        'awaiting_approval>running',
        'awaiting_approval>rejected',
        'awaiting_approval>cancelled',
        'running>final',
        'final>finished',
      };
      for (final from in FriendDuelStatus.values) {
        for (final to in FriendDuelStatus.values) {
          expect(
            from.canTransitionTo(to),
            edges.contains('${from.wireValue}>${to.wireValue}'),
            reason: '${from.wireValue} -> ${to.wireValue}',
          );
        }
      }
    });

    test('open and approved match the index and the check of 0235', () {
      expect(
        [
          for (final s in FriendDuelStatus.values)
            if (s.isOpen) s.wireValue,
        ],
        ['gathering', 'awaiting_approval', 'running', 'final'],
      );
      expect(
        [
          for (final s in FriendDuelStatus.values)
            if (s.isApproved) s.wireValue,
        ],
        ['running', 'final', 'finished'],
      );
    });
  });

  group('create', () {
    test('opens a gathering room with a trimmed name', () {
      final duel = _ok(_create(name: '  Friday night  ', size: 12));
      expect(duel.name, 'Friday night');
      expect(duel.size, 12);
      expect(duel.roundCount, 11);
      expect(duel.status, FriendDuelStatus.gathering);
      expect(duel.approvedBy, isNull);
      expect(duel.approvedAt, isNull);
      expect(duel.isSuspended, isFalse);
      expect(duel.isDeleted, isFalse);
      expect(duel.createdAt, _t0);
    });

    test('counts the name in code points, as char_length does', () {
      final emoji = '\u{1F3C6}' * FriendDuel.maxNameLength;
      expect(emoji.length, FriendDuel.maxNameLength * 2);
      expect(_ok(_create(name: emoji)).name, emoji);
      expect(
        _code(_create(name: '$emoji\u{1F3C6}')),
        'friend_duel.name_too_long',
      );
      expect(_code(_create(name: '   ')), 'friend_duel.name_empty');
    });

    test('takes only an even size from 10 to 20', () {
      for (final size in [8, 11, 22]) {
        expect(_code(_create(size: size)), 'friend_duel.invalid_size');
      }
      expect(_ok(_create(size: 20)).roundCount, 19);
    });

    test('opens a team room and keeps its shape as it moves', () {
      final duel = _ok(
        _create(size: 24, mode: FriendDuelMode.teams, teamSize: 6),
      );
      expect(duel.teamCount, 4);
      expect(duel.roundCount, 3);
      final full = _ok(duel.markFull());
      expect(full.mode, FriendDuelMode.teams);
      expect(full.teamSize, 6);
      expect(_ok(full.suspend(_t2)).teamSize, 6);
    });

    test('refuses a wrong team shape', () {
      String refused(int size, int? teamSize) => _code(
        _create(size: size, mode: FriendDuelMode.teams, teamSize: teamSize),
      );
      expect(refused(12, null), 'friend_duel.invalid_team_size');
      expect(refused(14, 7), 'friend_duel.invalid_team_size');
      for (final size in [18, 20, 108]) {
        expect(refused(size, 6), 'friend_duel.invalid_team_count');
      }
      expect(_code(_create(teamSize: 6)), 'friend_duel.unexpected_team_size');
    });

    test('refuses a local time', () {
      expect(
        _code(_create(createdAt: DateTime(2026, 12, 10))),
        'friend_duel.time_not_utc',
      );
    });
  });

  group('life of a room', () {
    test('gathers, fills, is approved, plays the final and finishes', () {
      final full = _ok(_gathering().markFull());
      expect(full.status, FriendDuelStatus.awaitingApproval);
      final running = _ok(full.approve(by: _owner, at: _t1));
      expect(running.status, FriendDuelStatus.running);
      expect(running.approvedBy, _owner);
      expect(running.approvedAt, _t1);
      final inFinal = _ok(running.startFinal());
      expect(inFinal.status, FriendDuelStatus.finalMatch);
      final done = _ok(inFinal.finish());
      expect(done.status, FriendDuelStatus.finished);
      expect(done.approvedBy, _owner);
      expect(done.status.isOpen, isFalse);
    });

    test('a full room gathers again, or is cancelled or rejected', () {
      final full = _ok(_gathering().markFull());
      expect(_ok(full.reopen()).status, FriendDuelStatus.gathering);
      expect(_ok(full.cancel()).status, FriendDuelStatus.cancelled);
      expect(_ok(full.reject()).status, FriendDuelStatus.rejected);
      expect(_ok(_gathering().cancel()).status, FriendDuelStatus.cancelled);
    });

    test('refuses a move outside the edges', () {
      expect(
        _code(_gathering().approve(by: _owner, at: _t1)),
        'friend_duel.invalid_transition',
      );
      expect(_code(_gathering().reject()), 'friend_duel.invalid_transition');
      expect(_code(_running().cancel()), 'friend_duel.invalid_transition');
      expect(_code(_running().reopen()), 'friend_duel.invalid_transition');
      expect(_code(_running().finish()), 'friend_duel.invalid_transition');
      final cancelled = _ok(_gathering().cancel());
      expect(_code(cancelled.markFull()), 'friend_duel.invalid_transition');
    });

    test('approval takes a UTC time', () {
      final full = _ok(_gathering().markFull());
      expect(
        _code(full.approve(by: _owner, at: DateTime(2026, 12, 11))),
        'friend_duel.time_not_utc',
      );
    });
  });

  group('suspend, resume, delete', () {
    test('a suspended room keeps its status and does not move', () {
      final suspended = _ok(_running().suspend(_t2));
      expect(suspended.isSuspended, isTrue);
      expect(suspended.suspendedAt, _t2);
      expect(suspended.status, FriendDuelStatus.running);
      expect(_code(suspended.startFinal()), 'friend_duel.suspended');
      expect(_code(suspended.suspend(_t2)), 'friend_duel.already_suspended');
      final resumed = _ok(suspended.resume());
      expect(resumed.isSuspended, isFalse);
      expect(resumed.status, FriendDuelStatus.running);
      expect(_ok(resumed.startFinal()).status, FriendDuelStatus.finalMatch);
    });

    test('only an unfinished room is suspended', () {
      final cancelled = _ok(_gathering().cancel());
      expect(_code(cancelled.suspend(_t2)), 'friend_duel.not_open');
      expect(_code(_gathering().resume()), 'friend_duel.not_suspended');
      expect(
        _code(_gathering().suspend(DateTime(2026, 12, 12))),
        'friend_duel.time_not_utc',
      );
    });

    test('a deleted room is hidden and never changes again', () {
      final suspended = _ok(_running().suspend(_t1));
      final deleted = _ok(suspended.delete(_t2));
      expect(deleted.isDeleted, isTrue);
      expect(deleted.deletedAt, _t2);
      expect(deleted.suspendedAt, _t1);
      expect(deleted.status, FriendDuelStatus.running);
      expect(_code(deleted.resume()), 'friend_duel.deleted');
      expect(_code(deleted.delete(_t2)), 'friend_duel.deleted');
      expect(_code(deleted.startFinal()), 'friend_duel.deleted');
      expect(_code(deleted.suspend(_t2)), 'friend_duel.deleted');
      final finished = _ok(_ok(_running().startFinal()).finish());
      expect(_ok(finished.delete(_t2)).isDeleted, isTrue);
      expect(
        _code(_gathering().delete(DateTime(2026, 12, 12))),
        'friend_duel.time_not_utc',
      );
    });
  });

  group('value', () {
    test('is equal to its stored form', () {
      final running = _running();
      final stored = FriendDuel.fromStored(
        id: _id,
        groupId: _group,
        creatorId: _creator,
        name: 'Room',
        size: 10,
        status: FriendDuelStatus.running,
        approvedBy: _owner,
        approvedAt: _t1,
        suspendedAt: null,
        deletedAt: null,
        createdAt: _t0,
      );
      expect(stored, running);
      expect(stored.hashCode, running.hashCode);
      expect(_ok(running.suspend(_t2)) == running, isFalse);
      expect(running.toString(), contains('running'));
    });
  });
}
