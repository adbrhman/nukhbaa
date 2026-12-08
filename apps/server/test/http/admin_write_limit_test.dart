import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/http/rate_limit.dart';
import 'package:test/test.dart';

const AuthenticatedUser _admin = AuthenticatedUser(
  userId: UserId('5e5e5e5e-0000-4000-8000-0000000008a1'),
  role: PlatformRole.admin,
);
const AuthenticatedUser _otherAdmin = AuthenticatedUser(
  userId: UserId('5e5e5e5e-0000-4000-8000-0000000008a2'),
  role: PlatformRole.admin,
);
const String _result = '/fixtures/f-1/result';
const String _suspend = '/admin/users/u-1/suspend';

RateLimiter _perMinute(int limit, [DateTime Function()? clock]) =>
    RateLimiter(limit: limit, window: const Duration(minutes: 1), clock: clock);

/// An admin's changes are limited per minute, and his suspensions more
/// tightly (sec08, R6 and R11).
void main() {
  late RateLimiter writes;
  late RateLimiter suspensions;

  setUp(() {
    writes = _perMinute(27);
    suspensions = _perMinute(5);
  });

  Response? send(
    String path, {
    AuthenticatedUser principal = _admin,
    HttpMethod method = HttpMethod.post,
  }) => limitAdminWrite(
    writes: writes,
    suspensions: suspensions,
    principal: principal,
    method: method,
    path: path,
  );

  test('the server limits are 27 changes and 5 suspensions a minute', () {
    expect(adminWriteLimiter.limit, 27);
    expect(adminWriteLimiter.window, const Duration(minutes: 1));
    expect(adminSuspendLimiter.limit, 5);
    expect(adminSuspendLimiter.window, const Duration(minutes: 1));
  });

  test('the 28th change is a 429, for that admin alone', () async {
    for (var i = 0; i < 27; i++) {
      expect(send(_result, method: HttpMethod.put), isNull);
    }

    final Response? refused = send(_result, method: HttpMethod.put);

    expect(refused?.statusCode, HttpStatus.tooManyRequests);
    expect(refused?.headers[HttpHeaders.retryAfterHeader], isNotNull);
    final body = await refused!.json() as Map<Object?, Object?>;
    expect(body['code'], 'request.rate_limited');
    expect(send(_result, principal: _otherAdmin), isNull);
  });

  test('the 6th suspension is refused while other work goes on', () {
    writes = _perMinute(7);
    for (var i = 0; i < 5; i++) {
      expect(send(_suspend), isNull);
    }

    expect(send(_suspend)?.statusCode, HttpStatus.tooManyRequests);
    expect(send('$_suspend/')?.statusCode, HttpStatus.tooManyRequests);
    // The refused ones took nothing from the 7: two changes are left.
    expect(send(_result), isNull);
    expect(send('/admin/users/u-1/reinstate'), isNull);
    expect(send(_result)?.statusCode, HttpStatus.tooManyRequests);
  });

  test('a suspension refused by the general limit is not counted', () {
    writes = _perMinute(1);
    suspensions = _perMinute(1);
    expect(send(_result), isNull);

    expect(send(_suspend)?.statusCode, HttpStatus.tooManyRequests);

    expect(suspensions.blockedFor(_admin.userId.value), isNull);
  });

  test('players, the service, reads and own play are not counted', () {
    writes = _perMinute(1);
    const player = AuthenticatedUser(
      userId: UserId('5e5e5e5e-0000-4000-8000-0000000008a3'),
      role: PlatformRole.user,
    );
    const service = AuthenticatedUser(
      userId: UserId('5e5e5e5e-0000-4000-8000-0000000008a4'),
      role: PlatformRole.service,
    );
    for (var i = 0; i < 3; i++) {
      expect(send(_result, principal: player), isNull);
      expect(send(_result, principal: service), isNull);
      expect(send(_result, method: HttpMethod.get), isNull);
      expect(send('/me/display-name'), isNull);
      expect(send('/seasons/s-1/predictions/f-1'), isNull);
      expect(send('/owner/hidden-accounts'), isNull);
    }

    expect(send(_result), isNull);
  });

  test('the count starts again after the minute', () {
    var now = DateTime.utc(2026, 12, 8, 12);
    writes = _perMinute(1, () => now);
    expect(send(_result), isNull);
    expect(send(_result), isNotNull);

    now = now.add(const Duration(minutes: 1));

    expect(send(_result), isNull);
  });
}
