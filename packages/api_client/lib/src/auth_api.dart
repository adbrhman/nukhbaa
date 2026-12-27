import 'dart:typed_data';

import 'package:api_client/src/api_transport.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

final class AuthApi {
  const AuthApi(this._transport);
  final ApiTransport _transport;

  Future<Result<AuthResponseDto>> login({
    required String email,
    required String password,
  }) {
    return _transport.postObject<AuthResponseDto>(
      '/auth/login',
      body: LoginRequestDto(email: email, password: password).toJson(),
      parse: AuthResponseDto.fromJson,
    );
  }

  Future<Result<AuthResponseDto>> register({
    required String displayName,
    required String email,
    required String password,
  }) {
    return _transport.postObject<AuthResponseDto>(
      '/auth/register',
      body: RegisterRequestDto(
        displayName: displayName,
        email: email,
        password: password,
      ).toJson(),
      parse: AuthResponseDto.fromJson,
    );
  }

  /// Renews a session from its [refreshToken] via `POST /auth/refresh`.
  Future<Result<AuthResponseDto>> refresh({required String refreshToken}) {
    return _transport.postObject<AuthResponseDto>(
      '/auth/refresh',
      body: RefreshSessionRequestDto(refreshToken: refreshToken).toJson(),
      parse: AuthResponseDto.fromJson,
    );
  }

  /// Exchanges a Google [idToken] for a session via `POST /auth/google`.
  Future<Result<AuthResponseDto>> signInWithGoogle({
    required String idToken,
    String? nonce,
  }) {
    return _transport.postObject<AuthResponseDto>(
      '/auth/google',
      body: GoogleSignInRequestDto(idToken: idToken, nonce: nonce).toJson(),
      parse: AuthResponseDto.fromJson,
    );
  }

  Future<Result<PasswordResetResponseDto>> requestPasswordReset({
    required String email,
  }) {
    return _transport.postObject<PasswordResetResponseDto>(
      '/auth/password-reset/request',
      body: PasswordResetRequestDto(email: email).toJson(),
      parse: PasswordResetResponseDto.fromJson,
    );
  }

  Future<Result<PasswordResetResponseDto>> updatePassword({
    required String recoveryToken,
    required String password,
  }) {
    return _transport.postObjectWithBearerToken<PasswordResetResponseDto>(
      '/auth/password-reset/update',
      bearerToken: recoveryToken,
      body: UpdatePasswordRequestDto(password: password).toJson(),
      parse: PasswordResetResponseDto.fromJson,
    );
  }

  /// `POST /auth/password-reset/verify` -- trades the code of the reset
  /// e-mail for the recovery token [updatePassword] takes.
  Future<Result<PasswordResetCodeResponseDto>> verifyPasswordResetCode({
    required String email,
    required String code,
  }) {
    return _transport.postObject<PasswordResetCodeResponseDto>(
      '/auth/password-reset/verify',
      body: PasswordResetCodeRequestDto(email: email, code: code).toJson(),
      parse: PasswordResetCodeResponseDto.fromJson,
    );
  }

  Future<Result<MeResponseDto>> me() {
    return _transport.getObject<MeResponseDto>(
      '/me',
      parse: MeResponseDto.fromJson,
    );
  }

  /// `POST /me/avatar` — sets or replaces the caller's profile picture.
  ///
  /// Returns the same `MeResponseDto` as [me], so the caller refreshes its
  /// whole identity -- `avatar_url` included -- from this one response rather
  /// than making a second call to discover what changed.
  Future<Result<MeResponseDto>> setAvatar({
    required List<int> bytes,
    required String contentType,
  }) {
    return _transport.postBytes(
      '/me/avatar',
      bytes: bytes,
      contentType: contentType,
      parse: MeResponseDto.fromJson,
    );
  }

  /// `PUT /me/display-name` — the one-time choice of a display name, for
  /// an account that never chose one.
  Future<Result<MeResponseDto>> chooseDisplayName({
    required String displayName,
  }) {
    return _transport.putObject<MeResponseDto>(
      '/me/display-name',
      body: DisplayNameRequestDto(displayName: displayName).toJson(),
      parse: MeResponseDto.fromJson,
    );
  }

  /// `GET /users/{id}/avatar` — the stored picture's bytes, for any user.
  ///
  /// [avatarPath] is the server-relative URL the server already built and put
  /// on the DTO (`avatar_url`), passed back verbatim rather than rebuilt
  /// here: the route shape is the server's to own, and the `?v=` version in
  /// it is what makes a replaced picture a different resource.
  ///
  /// `Ok(null)` when the user has no picture — the caller draws their initial.
  Future<Result<Uint8List?>> avatarBytes(String avatarPath) {
    return _transport.getBytes(avatarPath);
  }

  /// `DELETE /me/avatar` — removes the caller's picture, if any.
  Future<Result<MeResponseDto>> removeAvatar() {
    return _transport.deleteObject('/me/avatar', parse: MeResponseDto.fromJson);
  }

  /// `DELETE /me/account` -- the caller deletes his own account (audit
  /// M-05, scripts 113 and 114): anonymised for good, its sign-in erased,
  /// its points and predictions kept. True once the server confirms.
  Future<Result<bool>> deleteAccount() {
    return _transport.deleteObject<bool>(
      '/me/account',
      parse: (json) => json['deleted'] == true,
    );
  }

  /// `POST /me/device-token` — registers this device's FCM token for push
  /// delivery. Safe to call on every app start and on every token refresh:
  /// the server upserts by token, so a repeat is a re-confirmation rather
  /// than a duplicate.
  Future<Result<DeviceTokenAckDto>> registerDeviceToken({
    required String token,
    required String platform,
  }) {
    return _transport.postObject<DeviceTokenAckDto>(
      '/me/device-token',
      body: DeviceTokenRegistrationRequestDto(
        token: token,
        platform: platform,
      ).toJson(),
      parse: DeviceTokenAckDto.fromJson,
    );
  }

  /// `POST /me/device-token/remove` — unbinds this device's push token from
  /// the caller at sign-out (audit M-05), so a shared phone stops receiving
  /// the previous player's pushes. Only the caller's own token is removed.
  Future<Result<DeviceTokenAckDto>> unregisterDeviceToken({
    required String token,
  }) {
    return _transport.postObject<DeviceTokenAckDto>(
      '/me/device-token/remove',
      body: <String, Object?>{'token': token},
      parse: DeviceTokenAckDto.fromJson,
    );
  }

  /// `POST /me/time-zone` — reports this device's current offset from UTC, so
  /// a later notification can respect the reader's own clock.
  ///
  /// Safe to call on every app start, and meant to be: an offset carries no
  /// daylight-saving rule, so the freshest reading is the only correct one.
  /// Unlike [registerDeviceToken] this is not Android-only — it is just as
  /// true on the web build.
  Future<Result<TimeZoneAckDto>> reportTimeZoneOffset({
    required int offsetMinutes,
  }) {
    return _transport.postObject<TimeZoneAckDto>(
      '/me/time-zone',
      body: TimeZoneReportRequestDto(utcOffsetMinutes: offsetMinutes).toJson(),
      parse: TimeZoneAckDto.fromJson,
    );
  }

  /// `GET /me/streak` — the caller's run of completed match days.
  ///
  /// Counted server-side on every call, so there is nothing to cache here
  /// and nothing that can drift from the record.
  Future<Result<MyStreakDto>> myStreak() {
    return _transport.getObject<MyStreakDto>(
      '/me/streak',
      parse: MyStreakDto.fromJson,
    );
  }

  /// `POST /me/push-opened` -- the caller tapped a push carrying [link]
  /// (plan P3-8). Fire-and-forget from the app: the answer is never waited
  /// on by anything the user sees.
  Future<Result<PushOpenedAckDto>> reportPushOpened({required String link}) {
    return _transport.postObject<PushOpenedAckDto>(
      '/me/push-opened',
      body: <String, Object?>{'link': link},
      parse: PushOpenedAckDto.fromJson,
    );
  }

  /// `POST /me/frame-report` -- one app session's frame counts (migration
  /// 0070). Fire-and-forget from the app: nothing the user sees waits on it.
  Future<Result<FrameReportAckDto>> reportFrames(FrameReportDto report) {
    return _transport.postObject<FrameReportAckDto>(
      '/me/frame-report',
      body: report.toJson(),
      parse: FrameReportAckDto.fromJson,
    );
  }

  /// `POST /me/screen-views` -- how many times each screen was opened
  /// since the last report (migration 0093). Sent when the app goes to the
  /// background; nothing the user sees waits on it.
  Future<Result<ScreenViewsAckDto>> reportScreenViews(Map<String, int> opens) {
    return _transport.postObject<ScreenViewsAckDto>(
      '/me/screen-views',
      body: ScreenViewsReportDto(opens: opens).toJson(),
      parse: ScreenViewsAckDto.fromJson,
    );
  }

  /// `GET /me/insights` -- accuracy, patterns and last week's recap (plan
  /// P4-4), computed server-side on every call.
  Future<Result<InsightsDto>> myInsights() {
    return _transport.getObject<InsightsDto>(
      '/me/insights',
      parse: InsightsDto.fromJson,
    );
  }

  /// `GET /me/daily-challenge` -- how much of today's match day the caller
  /// has covered.
  ///
  /// Counts only: the day's fixtures already arrive with the season feed,
  /// so a card that draws "2 of 3" never fetches them twice. The day is the
  /// server's Riyadh day, never re-derived here.
  Future<Result<MyDailyChallengeDto>> myDailyChallenge() {
    return _transport.getObject<MyDailyChallengeDto>(
      '/me/daily-challenge',
      parse: MyDailyChallengeDto.fromJson,
    );
  }

  /// `GET /me/h2h-league` -- the caller's month in the head-to-head league
  /// (migration 0100): the state of the month, the group's table, every
  /// round with the caller's match, and the zones. Computed by the server
  /// on every call; this client decides nothing.
  Future<Result<MyH2hLeagueDto>> myH2hLeague() {
    return _transport.getObject<MyH2hLeagueDto>(
      '/me/h2h-league',
      parse: MyH2hLeagueDto.fromJson,
    );
  }

  /// `GET /me/h2h-league/rounds/{n}` -- one round of the caller's month in
  /// detail (migration 0100): every fixture with the caller's pick, the
  /// opponent's pick only on fixtures that kicked off (the server withholds
  /// the rest), both sides' counts and the points. This client decides
  /// nothing.
  Future<Result<MyH2hRoundDto>> myH2hRound(int round) {
    return _transport.getObject<MyH2hRoundDto>(
      '/me/h2h-league/rounds/$round',
      parse: MyH2hRoundDto.fromJson,
    );
  }

  /// `GET /me/h2h-league/rounds/{n}/matches` -- every match of round [round]
  /// in the caller's group: pairs, stored points and who is ahead. No
  /// prediction of anybody arrives here.
  Future<Result<H2hGroupRoundDto>> myH2hGroupRound(int round) {
    return _transport.getObject<H2hGroupRoundDto>(
      '/me/h2h-league/rounds/$round/matches',
      parse: H2hGroupRoundDto.fromJson,
    );
  }

  /// `GET /me/h2h-league/elite` -- the tables of the four elite groups of the
  /// current month, readable by any player: each group's standings in the
  /// server's order with the caller's own line marked. No match and no
  /// prediction arrives here.
  Future<Result<H2hAdminGroupsDto>> h2hEliteTables() {
    return _transport.getObject<H2hAdminGroupsDto>(
      '/me/h2h-league/elite',
      parse: H2hAdminGroupsDto.fromJson,
    );
  }

  /// `GET /me/h2h-cup` -- the caller's Elite Cup: whether he qualified, his
  /// path, its stages with their day, pairs and results, and the title.
  /// Names, days and figures only; no prediction arrives here.
  Future<Result<MyH2hCupDto>> myH2hCup() {
    return _transport.getObject<MyH2hCupDto>(
      '/me/h2h-cup',
      parse: MyH2hCupDto.fromJson,
    );
  }

  // NK314_01
  /// `GET /me/h2h-cup/board` -- the Elite Cup of the month with the two
  /// players' picks on every fixture (script 312), for any player or
  /// admin. A pick of another player is on the wire only once its
  /// fixture has kicked off; a withheld side is `revealed: false` and
  /// says nothing of whether the player predicted. No cup: no
  /// `month_start` and no paths.
  Future<Result<H2hCupBoardDto>> h2hCupBoard() {
    return _transport.getObject<H2hCupBoardDto>(
      '/me/h2h-cup/board',
      parse: H2hCupBoardDto.fromJson,
    );
  }

  /// `GET /me/badges` -- every catalog badge with the caller's progress and
  /// the moment each held badge was granted.
  ///
  /// Read-only: badges are granted by the server on its own schedule, and
  /// nothing the client sends can grant one.
  Future<Result<MyBadgesDto>> myBadges() {
    return _transport.getObject<MyBadgesDto>(
      '/me/badges',
      parse: MyBadgesDto.fromJson,
    );
  }

  /// `GET /me/notification-preferences` -- the caller's notification
  /// switches; a caller who never changed anything reads the defaults,
  /// all on.
  Future<Result<NotificationPreferencesDto>> myNotificationPreferences() {
    return _transport.getObject<NotificationPreferencesDto>(
      '/me/notification-preferences',
      parse: NotificationPreferencesDto.fromJson,
    );
  }

  /// `PUT /me/notification-preferences` -- stores the caller's switches and
  /// answers what the server stored, which is what the page then shows.
  ///
  /// Only the switches given are sent; the server keeps the others as
  /// stored.
  Future<Result<NotificationPreferencesDto>> updateNotificationPreferences({
    bool? predictionReminder,
    bool? preMatch,
    bool? streakSaver,
    bool? overtaken,
  }) {
    return _transport.putObject<NotificationPreferencesDto>(
      '/me/notification-preferences',
      body: <String, Object?>{
        'schema_version': NotificationPreferencesDto.currentSchemaVersion,
        'prediction_reminder': ?predictionReminder,
        'pre_match': ?preMatch,
        'streak_saver': ?streakSaver,
        'overtaken': ?overtaken,
      },
      parse: NotificationPreferencesDto.fromJson,
    );
  }

  /// `GET /me/favorite-teams` -- the ids of the teams the caller follows.
  Future<Result<FavoriteTeamsDto>> myFavoriteTeams() {
    return _transport.getObject<FavoriteTeamsDto>(
      '/me/favorite-teams',
      parse: FavoriteTeamsDto.fromJson,
    );
  }

  /// `PUT /me/favorite-teams` -- replaces the whole set (at most three) and
  /// answers what the server stored, which is what the page then shows.
  Future<Result<FavoriteTeamsDto>> updateFavoriteTeams({
    required List<String> teamIds,
  }) {
    return _transport.putObject<FavoriteTeamsDto>(
      '/me/favorite-teams',
      body: FavoriteTeamsDto(teamIds: teamIds).toJson(),
      parse: FavoriteTeamsDto.fromJson,
    );
  }
}
