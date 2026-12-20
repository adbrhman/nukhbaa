import 'dart:async';
import 'dart:typed_data';

import 'package:server/http/player_export_jobs.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// tmo10c: the export job store. A job turns the one long export request
/// into short ones; the same ask is the same job; a finished file is kept a
/// while and then forgotten; one account never reads another's job.
void main() {
  var now = DateTime.utc(2026, 12, 21, 12);
  PlayerExportJobs store({int maxRunning = 5, int maxJobs = 20}) =>
      PlayerExportJobs(
        clock: () => now,
        maxRunning: maxRunning,
        maxJobs: maxJobs,
      );

  Future<Result<(Uint8List, String)>> file() async =>
      Result.ok((Uint8List.fromList(<int>[1, 2, 3]), 'a.pdf'));

  setUp(() => now = DateTime.utc(2026, 12, 21, 12));

  test('a job runs, then holds its file', () async {
    final jobs = store();
    final gate = Completer<Result<(Uint8List, String)>>();

    final job = jobs.start(ownerId: 'o', key: 'k', work: () => gate.future)!;
    expect(job.state, PlayerExportJobState.running);
    expect(job.id, hasLength(32));

    gate.complete(await file());
    await Future<void>.delayed(Duration.zero);

    expect(job.state, PlayerExportJobState.ready);
    expect(job.bytes, <int>[1, 2, 3]);
    expect(job.fileName, 'a.pdf');
  });

  test('the same ask is the same job, running or ready', () async {
    final jobs = store();
    var built = 0;
    Future<Result<(Uint8List, String)>> work() {
      built++;
      return file();
    }

    final first = jobs.start(ownerId: 'o', key: 'k', work: work)!;
    final second = jobs.start(ownerId: 'o', key: 'k', work: work)!;
    await Future<void>.delayed(Duration.zero);
    final third = jobs.start(ownerId: 'o', key: 'k', work: work)!;

    expect(second.id, first.id);
    expect(third.id, first.id);
    expect(built, 1);
  });

  test('another key, or another account, is another job', () async {
    final jobs = store();

    final a = jobs.start(ownerId: 'o', key: 'k1', work: file)!;
    final b = jobs.start(ownerId: 'o', key: 'k2', work: file)!;
    final c = jobs.start(ownerId: 'p', key: 'k1', work: file)!;

    expect({a.id, b.id, c.id}, hasLength(3));
  });

  test('a failed job is not reused: asking again starts a new one', () async {
    final jobs = store();
    final failed = jobs.start(
      ownerId: 'o',
      key: 'k',
      work: () async => const Result.err(AppError.transient('x.y', 'no')),
    )!;
    await Future<void>.delayed(Duration.zero);

    expect(failed.state, PlayerExportJobState.failed);
    expect(failed.error?.code, 'x.y');

    final again = jobs.start(ownerId: 'o', key: 'k', work: file)!;
    expect(again.id, isNot(failed.id));
  });

  test('a throw becomes a failed job and never escapes', () async {
    final jobs = store();
    final job = jobs.start(
      ownerId: 'o',
      key: 'k',
      work: () async => throw StateError('boom'),
    )!;
    await Future<void>.delayed(Duration.zero);

    expect(job.state, PlayerExportJobState.failed);
    expect(job.error?.code, 'admin.export_failed');
    expect(job.error?.message, isNot(contains('boom')));
  });

  test('only the account that asked can find the job', () async {
    final jobs = store();
    final job = jobs.start(ownerId: 'o', key: 'k', work: file)!;

    expect(jobs.find(job.id, 'o'), same(job));
    expect(jobs.find(job.id, 'p'), isNull);
    expect(jobs.find('0' * 32, 'o'), isNull);
  });

  test('a finished job is forgotten after ten minutes', () async {
    final jobs = store();
    final job = jobs.start(ownerId: 'o', key: 'k', work: file)!;
    await Future<void>.delayed(Duration.zero);

    now = now.add(const Duration(minutes: 9, seconds: 59));
    expect(jobs.find(job.id, 'o'), isNotNull);

    now = now.add(const Duration(seconds: 2));
    expect(jobs.find(job.id, 'o'), isNull);
    expect(jobs.length, 0);
  });

  test('a job that never finishes is dropped after fifteen minutes', () {
    final jobs = store();
    final job = jobs.start(
      ownerId: 'o',
      key: 'k',
      work: () => Completer<Result<(Uint8List, String)>>().future,
    )!;

    now = now.add(const Duration(minutes: 16));

    expect(jobs.find(job.id, 'o'), isNull);
  });

  test('at most maxRunning jobs run at once', () {
    final jobs = store(maxRunning: 2);
    Future<Result<(Uint8List, String)>> hang() =>
        Completer<Result<(Uint8List, String)>>().future;

    expect(jobs.start(ownerId: 'o', key: '1', work: hang), isNotNull);
    expect(jobs.start(ownerId: 'o', key: '2', work: hang), isNotNull);
    expect(jobs.start(ownerId: 'o', key: '3', work: hang), isNull);
    // The same ask as a running one is still answered with that job.
    expect(jobs.start(ownerId: 'o', key: '2', work: hang), isNotNull);
  });

  test('the oldest finished jobs go first when too many are held', () async {
    final jobs = store(maxJobs: 2);
    final first = jobs.start(ownerId: 'o', key: '1', work: file)!;
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(seconds: 1));
    jobs.start(ownerId: 'o', key: '2', work: file);
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(seconds: 1));
    jobs.start(ownerId: 'o', key: '3', work: file);

    expect(jobs.find(first.id, 'o'), isNull);
    expect(jobs.length, 2);
  });

  group('parsePlayerExportMonth', () {
    test('absent or empty means every month', () {
      expect(parsePlayerExportMonth(null), (valid: true, month: null));
      expect(parsePlayerExportMonth(''), (valid: true, month: null));
    });

    test('a month is read, a bad one is refused', () {
      expect(parsePlayerExportMonth('2026-12'), (
        valid: true,
        month: DateTime.utc(2026, 12),
      ));
      expect(parsePlayerExportMonth('2026-13').valid, isFalse);
      expect(parsePlayerExportMonth('26-12').valid, isFalse);
    });
  });

  test('the key tells one ask from another', () {
    String key({String scope = 'all', DateTime? month, bool p = false}) =>
        playerExportJobKey(
          userId: 'u',
          byParticipant: p,
          scope: scope,
          format: 'pdf',
          month: month,
        );

    expect(key(), key());
    expect(key(), isNot(key(scope: 'h2h')));
    expect(key(), isNot(key(month: DateTime.utc(2026, 12))));
    expect(key(), isNot(key(p: true)));
  });
}
