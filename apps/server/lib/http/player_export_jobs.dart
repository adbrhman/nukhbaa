/// tmo10c: the one-player export as a JOB.
///
/// Why: the PDF takes 35 to 60 s to build on the server's 0.2 vCPU, and the
/// owner's phone on mobile data dropped the one long, silent request after a
/// few seconds ("The export failed") while the server went on and logged
/// `200`. A job turns that one long request into short ones: the app starts
/// the job (answered at once), asks every few seconds whether it is ready
/// (a few bytes each), then fetches the finished file in one quick request.
///
/// The same player, scope, format and month, asked again by the same
/// account while a job is running or its file is kept, is the SAME job: no
/// second file is built behind the first.
library;

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:shared/shared.dart';

/// Where a [PlayerExportJob] stands.
enum PlayerExportJobState { running, ready, failed }

/// One export, from the moment it is asked for until it is forgotten.
final class PlayerExportJob {
  PlayerExportJob({
    required this.id,
    required this.ownerId,
    required this.key,
    required this.startedAt,
  });

  /// 32 hex characters from a secure random source: unguessable.
  final String id;

  /// The account that asked. Only that account can read the job.
  final String ownerId;

  /// What was asked for (player, id kind, scope, format, month).
  final String key;

  final DateTime startedAt;

  PlayerExportJobState state = PlayerExportJobState.running;
  DateTime? finishedAt;
  Uint8List? bytes;
  String? fileName;
  AppError? error;
}

/// The jobs of this process, in memory (one instance on the one server).
///
/// A finished job is kept [keepFor] so a second tap or a lost answer finds
/// the file again; a job that never finishes is dropped after [runLimit].
/// At most [maxRunning] jobs run at once and [maxJobs] are kept in all, so
/// the files cannot fill the 512 MB container.
final class PlayerExportJobs {
  PlayerExportJobs({
    this.keepFor = const Duration(minutes: 10),
    this.runLimit = const Duration(minutes: 15),
    this.maxJobs = 20,
    this.maxRunning = 5,
    DateTime Function()? clock,
    Random? random,
  }) : _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure();

  final Duration keepFor;
  final Duration runLimit;
  final int maxJobs;
  final int maxRunning;
  final DateTime Function() _clock;
  final Random _random;

  final Map<String, PlayerExportJob> _jobs = <String, PlayerExportJob>{};

  /// How many jobs are held now (running or finished).
  int get length {
    _purge();
    return _jobs.length;
  }

  /// Starts the export [work] for [ownerId], or returns the job already
  /// doing (or holding the file of) the same [key]. Null when [maxRunning]
  /// jobs are already running: the caller answers "busy".
  ///
  /// [work] runs outside the request that started it (in the root zone) and
  /// never throws into the process: a throw becomes a failed job.
  PlayerExportJob? start({
    required String ownerId,
    required String key,
    required Future<Result<(Uint8List, String)>> Function() work,
  }) {
    _purge();
    for (final job in _jobs.values) {
      if (job.ownerId == ownerId &&
          job.key == key &&
          job.state != PlayerExportJobState.failed) {
        return job;
      }
    }
    final running = _jobs.values
        .where((job) => job.state == PlayerExportJobState.running)
        .length;
    if (running >= maxRunning) return null;
    final job = PlayerExportJob(
      id: _newId(),
      ownerId: ownerId,
      key: key,
      startedAt: _clock(),
    );
    _jobs[job.id] = job;
    _trim();
    unawaited(Zone.root.run(() => _run(job, work)));
    return job;
  }

  /// The job [id] of [ownerId], or null when there is none (never made,
  /// forgotten, or another account's: the two look the same).
  PlayerExportJob? find(String id, String ownerId) {
    _purge();
    final job = _jobs[id];
    if (job == null || job.ownerId != ownerId) return null;
    return job;
  }

  Future<void> _run(
    PlayerExportJob job,
    Future<Result<(Uint8List, String)>> Function() work,
  ) async {
    try {
      final result = await work();
      switch (result) {
        case Ok(:final value):
          job.bytes = value.$1;
          job.fileName = value.$2;
          job.state = PlayerExportJobState.ready;
        case Err(:final error):
          job.error = error;
          job.state = PlayerExportJobState.failed;
      }
    } on Object catch (cause) {
      // The cause stays out of the answer; only its type is logged.
      // ignore: avoid_print
      print('[export-job] failed cause=${cause.runtimeType}');
      job.error = const AppError.transient(
        'admin.export_failed',
        'The export failed',
      );
      job.state = PlayerExportJobState.failed;
    }
    job.finishedAt = _clock();
  }

  void _purge() {
    final now = _clock();
    _jobs.removeWhere((_, job) {
      final finished = job.finishedAt;
      if (finished == null) return now.difference(job.startedAt) >= runLimit;
      return now.difference(finished) >= keepFor;
    });
  }

  // Drops the oldest FINISHED jobs while more than [maxJobs] are held.
  void _trim() {
    if (_jobs.length <= maxJobs) return;
    final finished =
        _jobs.values
            .where((job) => job.state != PlayerExportJobState.running)
            .toList()
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    for (final job in finished) {
      if (_jobs.length <= maxJobs) break;
      _jobs.remove(job.id);
    }
  }

  String _newId() {
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

/// The jobs of the running server.
final PlayerExportJobs playerExportJobs = PlayerExportJobs();

/// The key two identical asks share (see [PlayerExportJobs.start]).
String playerExportJobKey({
  required String userId,
  required bool byParticipant,
  required String scope,
  required String format,
  DateTime? month,
}) =>
    '$userId|${byParticipant ? 'participant' : 'user'}|$scope|$format|'
    '${month == null ? '-' : '${month.year}-${month.month}'}';

/// `month=YYYY-MM` of the export query: [valid] is false for a malformed
/// value; an absent or empty one is valid with a null [month] (every month).
({bool valid, DateTime? month}) parsePlayerExportMonth(String? param) {
  if (param == null || param.isEmpty) return (valid: true, month: null);
  final match = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$').firstMatch(param);
  if (match == null) return (valid: false, month: null);
  return (
    valid: true,
    month: DateTime.utc(int.parse(match.group(1)!), int.parse(match.group(2)!)),
  );
}

/// Reads one player's data through the use-case (owner gate and audit
/// record included) and builds the file: the work of a job. Same file, same
/// name and same `[export-timing]` line as `GET .../export`.
Future<Result<(Uint8List, String)>> buildPlayerExportFile({
  required ExportPlayerDetails exportPlayerDetails,
  required PlayerExportFonts fonts,
  required AuthenticatedUser principal,
  required String userId,
  required bool byParticipant,
  required String scope,
  required String format,
  DateTime? month,
  String requestId = '-',
}) async {
  final total = Stopwatch()..start();
  final result = await exportPlayerDetails(
    principal: principal,
    userId: userId,
    byParticipant: byParticipant,
    scope: scope,
    format: format,
    month: month,
  );
  final readMs = total.elapsedMilliseconds;
  if (result is Err<(PlayerExportData, bool)>) {
    return Result.err(result.error);
  }
  final (data, truncated) = (result as Ok<(PlayerExportData, bool)>).value;
  final name = playerExportFileName(
    data.shortId,
    scope,
    format,
    DateTime.now().toUtc(),
    month: month,
  );
  void log(Map<String, int> parts) {
    // ignore: avoid_print
    print(
      playerExportTimingLine(
        requestId: requestId,
        format: format,
        scope: scope,
        rows: playerExportRowCount(data),
        readMs: readMs,
        totalMs: total.elapsedMilliseconds,
        parts: parts,
      ),
    );
  }

  if (format == 'pdf') {
    if (!fonts.available) {
      return const Result.err(
        AppError.transient(
          'admin.export_pdf_disabled',
          'The PDF is not available: the Arabic font is missing on the '
              'server. Export an Excel file instead.',
        ),
      );
    }
    final (bytes, parts) = await buildPlayerPdfOffLoopTimed(
      data,
      truncated,
      fonts,
      scope: scope,
      month: month,
    );
    log(parts);
    return Result.ok((bytes, name));
  }
  final build = Stopwatch()..start();
  final bytes = buildPlayerExcel(data, truncated);
  log(<String, int>{
    'build_ms': build.elapsedMilliseconds,
    'kb': bytes.length ~/ 1024,
  });
  return Result.ok((bytes, name));
}
