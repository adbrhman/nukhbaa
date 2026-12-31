import 'dart:async';

import 'package:dart_frog/dart_frog.dart';
import 'package:infrastructure/infrastructure.dart'
    show DbEgressTally, DbRequestTally;
import 'package:mocktail/mocktail.dart';
import 'package:server/http/error_capture.dart';
import 'package:server/http/request_scope.dart';
import 'package:server/http/response_size_tally.dart'; // NKimp01c_T1
import 'package:server/http/slow_request_log.dart';
import 'package:test/test.dart';

/// What the line ends with when the request used no database (tmo02).
const String _noDb =
    ' db_stmts=0 db_time=0 db_max=0 db_wait=0 db_tx=0 db_tx_held=0';

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

RequestContext _context(String url, {HttpMethod method = HttpMethod.get}) {
  final request = _MockRequest();
  when(() => request.method).thenReturn(method);
  when(() => request.uri).thenReturn(Uri.parse(url));
  when(() => request.headers).thenReturn(<String, String>{});
  final context = _MockRequestContext();
  when(() => context.request).thenReturn(request);
  return context;
}

/// A clock the test moves by hand, and the lines the log wrote.
final class _Rig {
  Duration now = Duration.zero;
  final List<String> lines = <String>[];

  Middleware log({Duration threshold = const Duration(milliseconds: 2000)}) =>
      slowRequestLog(threshold: threshold, log: lines.add, clock: () => now);
}

void main() {
  group('slowRequestLog', () {
    test('a request over the threshold leaves one line with its method, '
        'hidden path, status, time, id and the others in flight', () async {
      final rig = _Rig();
      // The log sits outside the capture layer, as in the root middleware,
      // so the id it prints is the one the response carries.
      final Handler chain = rig.log()(
        captureServerErrors(
          (context) async {
            rig.now += const Duration(milliseconds: 2310);
            return Response(body: 'ok');
          },
          recorder: () async => null,
          build: 'test',
        ),
      );

      final Response response = await chain(
        _context('http://localhost/seasons/12/live?token=secret'),
      );

      final String id = response.headers[requestIdHeader]!;
      expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(
        rig.lines.single,
        '[slow-request] method=GET path=/seasons/:n/live status=200 '
        'ms=2310 id=$id inflight=0$_noDb',
      );
      expect(rig.lines.single, isNot(contains('secret')));
      expect(rig.lines.single, isNot(contains('token')));
    });

    test(
      'under the threshold: no line; exactly the threshold: a line',
      () async {
        final rig = _Rig();
        var spend = const Duration(milliseconds: 1999);
        final Handler handler = rig.log()((context) async {
          rig.now += spend;
          return Response();
        });

        await handler(_context('http://localhost/feed'));
        expect(rig.lines, isEmpty);

        spend = const Duration(milliseconds: 2000);
        await handler(_context('http://localhost/feed'));
        expect(rig.lines, hasLength(1));
        expect(rig.lines.single, contains('ms=2000'));
      },
    );

    test('inflight counts the other requests running at the door', () async {
      final rig = _Rig();
      final Completer<Response> held = Completer<Response>();
      var first = true;
      final Handler handler = rig.log(threshold: Duration.zero)((context) {
        if (first) {
          first = false;
          return held.future;
        }
        return Response();
      });

      final Future<Response> a = Future<Response>.value(
        handler(_context('http://localhost/a')),
      );
      await handler(_context('http://localhost/b'));
      held.complete(Response());
      await a;
      await handler(_context('http://localhost/c'));

      expect(rig.lines, hasLength(3));
      expect(rig.lines[0], contains('path=/b '));
      expect(rig.lines[0], contains('inflight=1 '));
      expect(rig.lines[1], contains('path=/a '));
      expect(rig.lines[1], contains('inflight=0 '));
      expect(rig.lines[2], contains('path=/c '));
      expect(rig.lines[2], contains('inflight=0 '));
    });

    test('a handler that throws is logged as error and still throws, and '
        'frees its place', () async {
      final rig = _Rig();
      var calls = 0;
      final Handler handler = rig.log(threshold: Duration.zero)((context) {
        calls++;
        if (calls == 1) {
          throw StateError('boom');
        }
        return Response();
      });

      await expectLater(
        handler(_context('http://localhost/x')),
        throwsA(isA<StateError>()),
      );
      await handler(_context('http://localhost/y'));

      expect(rig.lines[0], contains('status=error'));
      expect(rig.lines[0], contains('id=- '));
      expect(rig.lines[1], contains('inflight=0 '));
    });

    test('a response with no request id is logged with id=-', () async {
      final rig = _Rig();
      final Handler handler = rig.log(threshold: Duration.zero)(
        (context) => Response(statusCode: 426),
      );

      await handler(_context('http://localhost/me', method: HttpMethod.post));

      expect(
        rig.lines.single,
        '[slow-request] method=POST path=/me status=426 ms=0 id=- '
        'inflight=0$_noDb',
      );
    });

    test('the line carries what the request spent on the database', () async {
      final rig = _Rig();
      final Handler handler = rig.log(threshold: Duration.zero)((
        context,
      ) async {
        DbRequestTally.current!
          ..noteStatement(
            const Duration(milliseconds: 120),
            wait: const Duration(milliseconds: 5),
          )
          ..noteStatement(const Duration(milliseconds: 300))
          ..noteTransaction(
            wait: const Duration(milliseconds: 7),
            held: const Duration(milliseconds: 380),
          );
        return Response();
      });

      await handler(_context('http://localhost/x'));

      expect(
        rig.lines.single,
        endsWith(
          ' db_stmts=2 db_time=420 db_max=300 db_wait=12 db_tx=1 '
          'db_tx_held=380',
        ),
      );
    });

    test('a statement noted after an await still reaches the line', () async {
      final rig = _Rig();
      final Handler handler = rig.log(threshold: Duration.zero)((
        context,
      ) async {
        await Future<void>.delayed(Duration.zero);
        DbRequestTally.current!.noteStatement(const Duration(milliseconds: 9));
        return Response();
      });

      await handler(_context('http://localhost/x'));

      expect(
        rig.lines.single,
        endsWith(
          ' db_stmts=1 db_time=9 db_max=9 db_wait=0 db_tx=0 '
          'db_tx_held=0',
        ),
      );
    });

    test('each request has a tally of its own', () async {
      final rig = _Rig();
      var calls = 0;
      final Handler handler = rig.log(threshold: Duration.zero)((
        context,
      ) async {
        calls++;
        if (calls == 1) {
          DbRequestTally.current!.noteStatement(
            const Duration(milliseconds: 40),
          );
        }
        return Response();
      });

      await handler(_context('http://localhost/a'));
      await handler(_context('http://localhost/b'));

      expect(
        rig.lines[0],
        endsWith(
          ' db_stmts=1 db_time=40 db_max=40 db_wait=0 db_tx=0 '
          'db_tx_held=0',
        ),
      );
      expect(rig.lines[1], endsWith(_noDb));
    });

    test('the response is returned unchanged', () async {
      final rig = _Rig();
      final Handler handler = rig.log(threshold: Duration.zero)(
        (context) => Response(statusCode: 202, body: 'kept'),
      );

      final Response response = await handler(_context('http://localhost/x'));

      expect(response.statusCode, 202);
      expect(await response.body(), 'kept');
    });
  });

  group('slowRequestLog with the egress tally on (egr02b)', () {
    // NK_EGR02B_T1
    setUp(() {
      DbRequestTally.egress = DbEgressTally();
    });
    tearDown(() {
      DbRequestTally.egress = null;
    });

    test('the request is the key its statements are filed under', () async {
      final rig = _Rig();
      final List<String?> routes = <String?>[];
      final Handler handler = rig.log(threshold: Duration.zero)((
        context,
      ) async {
        routes.add(DbRequestTally.current!.route);
        return Response();
      });

      await handler(_context('http://localhost/seasons/12/live?token=secret'));
      await handler(_context('http://localhost/me', method: HttpMethod.post));

      expect(routes, <String?>['GET /seasons/:n/live', 'POST /me']);
    });

    test(
      'the line ends with the rows and kilobytes the request read',
      () async {
        final rig = _Rig();
        final Handler handler = rig.log(threshold: Duration.zero)((
          context,
        ) async {
          DbRequestTally.current!.noteRead(rows: 40, bytes: 51200);
          return Response();
        });

        await handler(_context('http://localhost/x'));

        expect(rig.lines.single, endsWith('$_noDb db_rows=40 db_kb=50.0'));
      },
    );

    test('off, the request has no route and the line is the old one', () async {
      DbRequestTally.egress = null;
      final rig = _Rig();
      final List<String?> routes = <String?>[];
      final Handler handler = rig.log(threshold: Duration.zero)((
        context,
      ) async {
        routes.add(DbRequestTally.current!.route);
        return Response();
      });

      await handler(_context('http://localhost/x'));

      expect(routes, <String?>[null]);
      expect(rig.lines.single, endsWith(_noDb));
      expect(rig.lines.single, isNot(contains('db_rows')));
    });
  });

  group('slowRequestLog and the response sizes (imp01c)', () {
    // NKimp01c_T2
    late ResponseSizeTally sizes;
    setUp(() {
      DbRequestTally.egress = DbEgressTally();
      sizes = ResponseSizeTally();
      ResponseSizeTally.active = sizes;
    });
    tearDown(() {
      DbRequestTally.egress = null;
      ResponseSizeTally.active = null;
    });

    test('a fast request is counted under its hidden path', () async {
      final rig = _Rig();
      final Response sent = Response(body: '\u0646\u062e\u0628\u0629');
      final Handler handler = rig.log()((context) async => sent);

      final Response got = await handler(
        _context('http://localhost/seasons/12/live?token=secret'),
      );

      expect(got, same(sent));
      expect(rig.lines, isEmpty);
      final ResponseSizeEntry entry = sizes.drain().single;
      expect(entry.key, 'GET /seasons/:n/live');
      expect(entry.calls, 1);
      expect(entry.bytes, 8);
      // The body is still there to be sent.
      expect(await got.body(), '\u0646\u062e\u0628\u0629');
    });

    test('a request whose handler threw is not counted', () async {
      final rig = _Rig();
      final Handler handler = rig.log()((context) async {
        throw StateError('boom');
      });

      await expectLater(
        handler(_context('http://localhost/x')),
        throwsStateError,
      );

      expect(sizes.drain(), isEmpty);
    });

    test('with the egress tally off nothing is counted', () async {
      DbRequestTally.egress = null;
      final rig = _Rig();
      final Handler handler = rig.log()(
        (context) async => Response(body: 'ok'),
      );

      await handler(_context('http://localhost/x'));

      expect(sizes.drain(), isEmpty);
    });
  });

  group('slowRequestPath', () {
    test('hides uuids and numbers, drops the query', () {
      expect(
        slowRequestPath(
          Uri.parse(
            'http://localhost/groups/11111111-2222-3333-4444-555555555555'
            '/members?access_token=abc',
          ).path,
        ),
        '/groups/:id/members',
      );
    });

    test('cannot carry a line break, a space or a non-ASCII character', () {
      final String path = slowRequestPath('/a\n[loop-lag] lag_ms=9\u0627');

      expect(path, matches(RegExp(r'^[A-Za-z0-9/_.:?-]+$')));
      expect(path, startsWith('/a?'));
    });

    test('is cut at the longest length', () {
      expect(
        slowRequestPath('/${'z' * 500}'),
        hasLength(slowRequestMaxPathLength),
      );
    });
  });

  group('slowRequestThreshold', () {
    test('unset, empty, not a number or negative: 2000 ms', () {
      for (final Map<String, String> env in <Map<String, String>>[
        <String, String>{},
        <String, String>{slowRequestEnvKey: ''},
        <String, String>{slowRequestEnvKey: 'abc'},
        <String, String>{slowRequestEnvKey: '-5'},
        <String, String>{slowRequestEnvKey: '1.5'},
      ]) {
        expect(
          slowRequestThreshold(env),
          const Duration(milliseconds: 2000),
          reason: env.toString(),
        );
      }
    });

    test('a whole number is the threshold in milliseconds', () {
      expect(
        slowRequestThreshold(<String, String>{slowRequestEnvKey: ' 750 '}),
        const Duration(milliseconds: 750),
      );
    });

    test('0 turns the log off', () {
      expect(
        slowRequestThreshold(<String, String>{slowRequestEnvKey: '0'}),
        isNull,
      );
    });
  });
}
