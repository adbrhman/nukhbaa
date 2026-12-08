import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/admin_activity.dart';
import 'package:server/http/build_gate.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/rate_limit.dart';
import 'package:server/http/request_scope.dart';
import 'package:shared/shared.dart';

/// Middleware that enforces Supabase bearer authentication on the routes it
/// guards, and provides the established [AuthenticatedUser] principal to
/// downstream handlers (Security ADR, Section 2; Application ADR, Section 12).
///
/// Verification AND platform reconciliation both happen inside
/// [AuthenticateRequest] (`root.authenticateRequest`): the token proves who
/// the caller is; the platform's own `identity.users` row — read there via
/// `UserDirectory.findUser` — says what authority they hold and whether they
/// may act at all. The principal handed to downstream handlers is the
/// reconciled result, never token claims alone.
///
/// A suspended account is refused inside [AuthenticateRequest] itself, on
/// every guarded request (fail-closed), rather than retaining access until
/// token expiry. A stored `admin`/`service` role becomes reachable because it
/// is read from the directory row, not re-derived from the token.
///
/// This middleware does NOT perform a second reconciliation pass. An earlier
/// version additionally called `GetCurrentUser` (which owns `ensureUser`, an
/// upsert) here, putting a write on the hottest path in the system and
/// producing a second, inconsistent suspension error code
/// (`auth.user_suspended` vs. `auth.account_suspended`). `ensureUser` /
/// `GetCurrentUser` are owned exclusively by the `GET /me` boundary.
///
/// A request that names no build (an app from before script 142) from a
/// player whose app is older than the head-to-head tab is answered with the
/// update message while `NUKHBA_REFUSE_RETIRED_BUILDS` is on (scripts
/// 149-150, [RefuseRetiredBuild]): those builds know no update screen of
/// their own.
///
/// Once the principal is known, a player's writes are counted against
/// [writeLimiter] ([playerWriteLimiter] unless a test passes its own); one
/// over the limit is answered `429` before it reaches the route.
///
/// An admin's changes are counted against [adminWrites] and his suspensions
/// also against [adminSuspensions] ([adminWriteLimiter] and
/// [adminSuspendLimiter] unless a test passes its own); one over a limit is
/// answered `429`, reaches no route and is not kept in the activity log.
Middleware bearerAuth({
  RateLimiter? writeLimiter,
  RateLimiter? adminWrites,
  RateLimiter? adminSuspensions,
}) {
  final limiter = writeLimiter ?? playerWriteLimiter;
  final changes = adminWrites ?? adminWriteLimiter;
  final suspensions = adminSuspensions ?? adminSuspendLimiter;
  return (handler) {
    return (context) async {
      final root = await context.read<Future<CompositionRoot>>();

      final header = context.request.headers[HttpHeaders.authorizationHeader];

      final verifyResult = await root.authenticateRequest(header);
      if (verifyResult case Err<AuthenticatedUser>(:final error)) {
        return errorResponse(error);
      }
      final principal = (verifyResult as Ok<AuthenticatedUser>).value;
      // The error log counts the players a failure hit (migration 0087).
      RequestScope.current?.userId = principal.userId.value;

      if (sentNoBuild(context.request.headers) &&
          await root.refuseRetiredBuild(principal.userId)) {
        return errorResponse(retiredBuildRefusal);
      }

      final limited = limitPlayerWrite(
        limiter,
        principal,
        context.request.method,
      );
      if (limited != null) {
        return limited;
      }

      // sec08: the path is read for an admin alone.
      if (principal.role == PlatformRole.admin) {
        final adminLimited = limitAdminWrite(
          writes: changes,
          suspensions: suspensions,
          principal: principal,
          method: context.request.method,
          path: context.request.uri.path,
        );
        if (adminLimited != null) {
          return adminLimited;
        }
      }

      // NK300_06 script 300: an admin's change is kept for the owners;
      // nothing is refused for it.
      final Response response = await handler(
        context.provide<AuthenticatedUser>(() => principal),
      );
      final AdminActivityLog? activity = root.adminActivityLog;
      if (activity != null && principal.role == PlatformRole.admin) {
        await keepAdminActivity(
          log: activity,
          principal: principal,
          method: context.request.method,
          path: context.request.uri.path,
          status: response.statusCode,
        );
      }
      return response;
    };
  };
}
