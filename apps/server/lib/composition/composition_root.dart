import 'dart:io';
import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:http/http.dart' as http;
import 'package:infrastructure/infrastructure.dart';
import 'package:meta/meta.dart';
import 'package:server/http/maintenance_gate.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:server/provider_sync/phase_one_rules.dart';
import 'package:shared/shared.dart';

/// The single place where the dependency graph is wired (Application ADR,
/// Section 13). Nothing else in the server constructs infrastructure directly.
///
/// This is the ONLY component permitted to depend on `infrastructure`
/// (Application ADR, Section 8: nothing depends on Infrastructure except the
/// composition root).
final class CompositionRoot {
  CompositionRoot._({
    this.ownerAppMode,
    this.appModeCache,
    required PostgresConnection connection,
    required JwksClient jwksClient,
    required this.checkHealth,
    required this.getLatestBuild,
    required this.setMinSupportedBuild,
    required this.setMinSupportedPlayBuild,
    required this.refuseRetiredBuild,
    required this.authenticateRequest,
    required this.getCurrentUser,
    required this.enrolInOpenSeasons,
    required this.login,
    required this.register,
    required this.notifyNewUserRegistered,
    required this.requestPasswordReset,
    required this.updatePassword,
    required this.verifyRecoveryCode,
    required this.signInWithGoogle,
    required this.refreshSession,
    required this.updateDisplayName,
    required this.updateTimeZoneOffset,
    required this.getMyStreak,
    required this.getMyInsights,
    required this.getMyDailyChallenge,
    required this.getMyBadges,
    required this.getMyNotificationPreferences,
    required this.updateMyNotificationPreferences,
    required this.getMyFavoriteTeams,
    required this.setMyFavoriteTeams,
    required this.resolveExperimentVariant,
    required this.setAvatar,
    required this.clearAvatar,
    required this.readAvatar,
    required this.createCompetition,
    required this.startSeason,
    required this.linkFixtureToRound,
    required this.removeFixtureFromRound,
    required this.joinCompetition,
    required this.getCompetition,
    required this.getRound,
    required this.listCompetitions,
    required this.listCompetitionSeasons,
    required this.getCurrentSeason,
    required this.listSeasonRounds,
    required this.browseRoundFixtures,
    required this.browseSeasonFixtures,
    required this.linkFixtureToSeason,
    required this.removeFixtureFromSeason,
    required this.listCurrentMonthFixtures,
    required this.submitPrediction,
    required this.submitFixturePrediction,
    required this.getMyPrediction,
    required this.listRoundPredictions,
    required this.recordFixtureResult,
    required this.registerFixtureSchedule,
    required this.correctFixtureSchedule,
    required this.scoreFixture,
    required this.readParticipantLedger,
    required this.getSeasonLeaderboard,
    required this.listMySeasonRecords,
    required this.getSeasonFixtureLeaderboard,
    required this.getFixtureScores,
    required this.getFixtureResult,
    required this.getFixturePredictionDistribution,
    required this.listFixturePredictions,
    required this.listPredictionReactions,
    required this.listMyPredictionReactors,
    required this.getPredictionsBoard,
    required this.reactToPrediction,
    required this.removePredictionReaction,
    required this.getLiveStanding,
    required this.adminGetFixtureScores,
    required this.adminCountFixtureScores,
    required this.adminViewPlayerPoints,
    required this.adminAddTeam,
    required this.adminAddLeague,
    required this.sendSupportMessage,
    required this.h2hChat,
    required this.getMySupportThread,
    required this.markMySupportRead,
    required this.getMySupportUnread,
    required this.adminGetSupportInbox,
    required this.adminGetSupportConversation,
    required this.adminReplySupport,
    required this.adminMarkSupportRead,
    required this.adminSetSupportStatus,
    required this.notifySupportMessage,
    required this.sendSupportImage,
    required this.getMySupportImage,
    required this.adminReplySupportImage,
    required this.adminGetSupportImage,
    required this.getHallOfFame,
    required this.getSportingSeasonLeaderboard,
    required this.createGroup,
    required this.getGroup,
    required this.joinGroupByInvite,
    required this.inviteToGroup,
    required this.respondToGroupInvitation,
    required this.listMyGroupInvitations,
    required this.renameGroup,
    required this.changeGroupSystem,
    required this.regenerateInvite,
    required this.leaveGroup,
    required this.removeGroupMember,
    required this.deleteGroup,
    required this.listGroupMembers,
    required this.listMyGroups,
    required this.getGroupLeaderboard,
    required this.getGroupMonthBoard,
    required this.reactToRound,
    required this.removeReaction,
    required this.listRoundReactions,
    required this.postFixtureToLedger,
    required this.reactToFixture,
    required this.removeFixtureReaction,
    required this.listFixtureReactions,
    required this.searchGroupInvitees,
    required this.getGroupActivityFeed,
    required this.listMyNotifications,
    required this.listMyNotificationFeed,
    required this.publishAnnouncement,
    required this.getUnreadCount,
    required this.markNotificationRead,
    required this.markAllNotificationsRead,
    required this.sendPredictionReminders,
    required this.sendPreMatchReminders,
    required this.sendStreakSavers,
    required this.sendIncompleteDayReminders,
    required this.recordPushOpen,
    required this.recordScreenViews,
    required this.recordFrameReport,
    required this.adminGetFrameStats,
    required this.adminGetRetention,
    required this.adminGetChampionCandidates,
    required this.adminCrownMonthChampions,
    required this.adminSetChampionPhoto,
    required this.listMonthChampions,
    required this.adminSetMonthPodium,
    required this.listMonthPodium,
    required this.readChampionPhoto,
    required this.flushNotificationQueue,
    required this.ensureUpcomingMonthlySeasons,
    required this.settleMatchDays,
    required this.getMyH2hLeague,
    required this.getMyH2hMonth,
    required this.getH2hEliteTables,
    required this.getMyH2hCup,
    required this.getOwnerH2hCup,
    required this.getH2hCupBoard,
    required this.getOwnerH2hCupPicks,
    required this.getMyH2hRound,
    required this.getMyH2hGroupRound,
    required this.listH2hRounds,
    required this.approveH2hRound,
    required this.withdrawH2hRound,
    required this.startH2hPilot,
    required this.runH2hRounds,
    required this.closeH2hMonth,
    required this.drawH2hMonth,
    required this.h2hAdminDesk,
    required this.runH2hAbsence,
    required this.h2hAbsenceDesk,
    required this.listH2hInactive,
    required this.runH2hCup,
    required this.seatH2hNewcomers,
    required this.addH2hGroups,
    required this.evaluateBadges,
    required this.providerSyncMode,
    this.listResultExceptions,
    this.syncProviderFixtures,
    this.syncProviderResults,
    this.liveScoreBoard,
    this.refreshLiveScores,
    this.correctLiveScore,
    this.syncMatchDetails,
    this.getMatchDetails,
    this.rescoreUnscoredResults,
    this.recordError,
    this.cacheEpochWatcher,
    this.moveSupportImages,
    this.adminErrorLog,
    this.adminErrorReleases,
    this.recordDeviceSighting,
    this.adminListSharedDevices,
    this.adminListNewPlayers,
    this.autoCrownMonths,
    this.adminSetMonthPrize,
    this.cupChampions,
    this.adminMessagePlayer,
    this.submitAnnouncement,
    this.ownerAnnouncementReview,
    this.autoCrownWeeks,
    this.ownerWeeks,
    this.listWeekChampions,
    this.listWeekPodium,
    this.getWeekBoard,
    this.getGroupWeekBoard,
    // NK418c2_02
    this.readWeekChampionPhoto,
    required this.registerDeviceToken,
    this.deleteMyAccount,
    this.ownerHiddenAccounts,
    this.ownerH2hReserves,
    this.ownerH2hPoints,
    this.ownerResetPassword,
    this.supportPeekPredictions,
    this.ownerPersonLinks,
    this.getCrestManifest,
    this.ownerCrests,
    this.uploadTeamCrest,
    this.ownerNotices,
    this.ownerAuditLog,
    this.adminActivityLog,
    this.ownerAdminActivity,
    this.ownerAuditReader,
    this.listOwnerAudit,
    this.ownerSwitchBoard,
    this.ownerSwitches,
    this.ownerAdmins,
    required this.suspendUser,
    required this.reinstateUser,
    required this.listUsers,
    required this.adminGetUserStats,
    required this.adminRenameUser,
    required this.adminSetFixturesHidden,
    required this.adminListFixtureCopies,
    required this.adminMergeFixtureCopies,
    required this.adminListDuplicateNames,
    required this.listAuditLog,
    required this.viewParticipantLedger,
    required this.exportPlayerDetails,
    required this.exportFonts,
    required this.adminGetParticipantDisplayNames,
    required this.adminListRoundPredictions,
    required this.adminListFixturePredictions,
    required this.adminGetUserFixturePredictions,
    required this.listMyFixturePredictions,
    required this.listMyFixtureScores,
    required this.listMyActiveSeasons,
    required this.listTeams,
    required this.listLeagues,
    required this.listMonthlySeasons,
    required this.adminEmailAccess,
    required this.concealOwnerAccounts,
    this.advanceFriendDuels,
    this.listFriendDuels,
    this.createFriendDuel,
    this.getFriendDuel,
    this.joinFriendDuel,
    this.leaveFriendDuel,
    this.cancelFriendDuel,
    this.friendDuelProfiles,
    this.listAllFriendDuels,
    this.reviewFriendDuel,
    this.moderateFriendDuel,
    this.getFriendDuelRound,
    this.getFriendDuelTies,
    this.getFriendDuelBalance,
    this.moveFriendDuelTeamPlayer,
    this.distributeFriendDuelTeams,
    this.openFriendDuelTeam,
    this.addFriendDuelTeamMember,
    this.startFriendDuelTeamRoom,
    this.removeFriendDuelTeamMember,
    this.getGroupDuelDay,
    this.getGroupDuelStandings,
    this.settleGroupDuels,
  }) : _connection = connection,
       _jwksClient = jwksClient;

  // NOTE: the fields [submitPrediction], [getMyPrediction] and
  // [listRoundPredictions] are declared below alongside the competition
  // use-cases; the private constructor above already requires them so the
  // production graph must wire them, while [forTesting] supplies loud "absent"
  // stand-ins for any prediction slice a given route test does not exercise.

  /// Test-only constructor: builds a root around already-assembled use-cases
  /// (typically wired to in-memory fakes), without opening any real
  /// infrastructure.
  ///
  /// This preserves encapsulation — the production graph is still built solely
  /// via [bootstrap] — while letting route tests exercise the *real* wiring
  /// (`context.read<Future<CompositionRoot>>()` -> `root.<useCase>()`) against
  /// controllable use-cases. We deliberately avoid `implements CompositionRoot`,
  /// which is impossible here because the class is `final`.
  ///
  /// [dispose] is a no-op for roots created this way, since no connection or
  /// JWKS client was opened.
  ///
  /// Every use-case is optional: a route test wires only the slice it
  /// exercises (e.g. the `/health` test provides just [checkHealth]; the `/me`
  /// test provides [authenticateRequest] + [getCurrentUser]). Any use-case not
  /// supplied is replaced by an "absent" stand-in that throws a clear
  /// [StateError] if invoked, so a test that reaches an unwired slice fails
  /// loudly instead of dereferencing null.
  @visibleForTesting
  CompositionRoot.forTesting({
    this.ownerAppMode,
    this.appModeCache,
    CheckHealth? checkHealth,
    GetLatestBuild? getLatestBuild,
    SetMinSupportedBuild? setMinSupportedBuild,
    SetMinSupportedPlayBuild? setMinSupportedPlayBuild,
    RefuseRetiredBuild? refuseRetiredBuild,
    LoginWithPassword? login,
    RegisterWithPassword? register,
    NotifyNewUserRegistered? notifyNewUserRegistered,
    RequestPasswordReset? requestPasswordReset,
    UpdatePassword? updatePassword,
    VerifyRecoveryCode? verifyRecoveryCode,
    SignInWithGoogle? signInWithGoogle,
    RefreshSession? refreshSession,
    AuthenticateRequest? authenticateRequest,
    GetCurrentUser? getCurrentUser,
    EnrolInOpenSeasons? enrolInOpenSeasons,
    UpdateDisplayName? updateDisplayName,
    UpdateTimeZoneOffset? updateTimeZoneOffset,
    GetMyStreak? getMyStreak,
    GetMyInsights? getMyInsights,
    GetMyDailyChallenge? getMyDailyChallenge,
    GetMyBadges? getMyBadges,
    GetMyNotificationPreferences? getMyNotificationPreferences,
    UpdateMyNotificationPreferences? updateMyNotificationPreferences,
    GetMyFavoriteTeams? getMyFavoriteTeams,
    SetMyFavoriteTeams? setMyFavoriteTeams,
    ResolveExperimentVariant? resolveExperimentVariant,
    SetAvatar? setAvatar,
    ClearAvatar? clearAvatar,
    ReadAvatar? readAvatar,
    CreateCompetition? createCompetition,
    StartSeason? startSeason,
    LinkFixtureToRound? linkFixtureToRound,
    RemoveFixtureFromRound? removeFixtureFromRound,
    JoinCompetition? joinCompetition,
    GetCompetition? getCompetition,
    GetRound? getRound,
    ListCompetitions? listCompetitions,
    ListCompetitionSeasons? listCompetitionSeasons,
    GetCurrentSeason? getCurrentSeason,
    ListSeasonRounds? listSeasonRounds,
    BrowseRoundFixtures? browseRoundFixtures,
    BrowseSeasonFixtures? browseSeasonFixtures,
    LinkFixtureToSeason? linkFixtureToSeason,
    RemoveFixtureFromSeason? removeFixtureFromSeason,
    ListCurrentMonthFixtures? listCurrentMonthFixtures,
    SubmitPrediction? submitPrediction,
    SubmitFixturePrediction? submitFixturePrediction,
    GetMyPrediction? getMyPrediction,
    ListRoundPredictions? listRoundPredictions,
    RecordFixtureResult? recordFixtureResult,
    RegisterFixtureSchedule? registerFixtureSchedule,
    CorrectFixtureSchedule? correctFixtureSchedule,
    ScoreFixture? scoreFixture,
    ReadParticipantLedger? readParticipantLedger,
    GetSeasonLeaderboard? getSeasonLeaderboard,
    ListMySeasonRecords? listMySeasonRecords,
    GetSeasonFixtureLeaderboard? getSeasonFixtureLeaderboard,
    GetFixtureScores? getFixtureScores,
    GetFixtureResult? getFixtureResult,
    GetFixturePredictionDistribution? getFixturePredictionDistribution,
    ListFixturePredictions? listFixturePredictions,
    ListPredictionReactions? listPredictionReactions,
    ListMyPredictionReactors? listMyPredictionReactors,
    GetPredictionsBoard? getPredictionsBoard,
    ReactToPrediction? reactToPrediction,
    RemovePredictionReaction? removePredictionReaction,
    GetLiveStanding? getLiveStanding,
    AdminGetFixtureScores? adminGetFixtureScores,
    AdminCountFixtureScores? adminCountFixtureScores,
    AdminViewPlayerPoints? adminViewPlayerPoints,
    AdminAddTeam? adminAddTeam,
    AdminAddLeague? adminAddLeague,
    SendSupportMessage? sendSupportMessage,
    H2hChat? h2hChat,
    GetMySupportThread? getMySupportThread,
    MarkMySupportRead? markMySupportRead,
    GetMySupportUnread? getMySupportUnread,
    AdminGetSupportInbox? adminGetSupportInbox,
    AdminGetSupportConversation? adminGetSupportConversation,
    AdminReplySupport? adminReplySupport,
    AdminMarkSupportRead? adminMarkSupportRead,
    AdminSetSupportStatus? adminSetSupportStatus,
    NotifySupportMessage? notifySupportMessage,
    SendSupportImage? sendSupportImage,
    GetMySupportImage? getMySupportImage,
    AdminReplySupportImage? adminReplySupportImage,
    AdminGetSupportImage? adminGetSupportImage,
    GetHallOfFame? getHallOfFame,
    GetSportingSeasonLeaderboard? getSportingSeasonLeaderboard,
    CreateGroup? createGroup,
    GetGroup? getGroup,
    JoinGroupByInvite? joinGroupByInvite,
    InviteToGroup? inviteToGroup,
    RespondToGroupInvitation? respondToGroupInvitation,
    ListMyGroupInvitations? listMyGroupInvitations,
    RenameGroup? renameGroup,
    ChangeGroupSystem? changeGroupSystem,
    RegenerateInvite? regenerateInvite,
    LeaveGroup? leaveGroup,
    RemoveGroupMember? removeGroupMember,
    DeleteGroup? deleteGroup,
    ListGroupMembers? listGroupMembers,
    ListMyGroups? listMyGroups,
    GetGroupLeaderboard? getGroupLeaderboard,
    GetGroupMonthBoard? getGroupMonthBoard,
    ReactToRound? reactToRound,
    RemoveReaction? removeReaction,
    ListRoundReactions? listRoundReactions,
    PostFixtureToLedger? postFixtureToLedger,
    ReactToFixture? reactToFixture,
    RemoveFixtureReaction? removeFixtureReaction,
    ListFixtureReactions? listFixtureReactions,
    SearchGroupInvitees? searchGroupInvitees,
    GetGroupActivityFeed? getGroupActivityFeed,
    ListMyNotifications? listMyNotifications,
    ListMyNotificationFeed? listMyNotificationFeed,
    PublishAnnouncement? publishAnnouncement,
    GetUnreadCount? getUnreadCount,
    MarkNotificationRead? markNotificationRead,
    MarkAllNotificationsRead? markAllNotificationsRead,
    SendPredictionReminders? sendPredictionReminders,
    SendPreMatchReminders? sendPreMatchReminders,
    SendStreakSavers? sendStreakSavers,
    SendIncompleteDayReminders? sendIncompleteDayReminders,
    RecordPushOpen? recordPushOpen,
    RecordScreenViews? recordScreenViews,
    RecordFrameReport? recordFrameReport,
    AdminGetFrameStats? adminGetFrameStats,
    AdminGetRetention? adminGetRetention,
    AdminGetChampionCandidates? adminGetChampionCandidates,
    AdminCrownMonthChampions? adminCrownMonthChampions,
    AdminSetChampionPhoto? adminSetChampionPhoto,
    ListMonthChampions? listMonthChampions,
    AdminSetMonthPodium? adminSetMonthPodium,
    ListMonthPodium? listMonthPodium,
    ReadChampionPhoto? readChampionPhoto,
    FlushNotificationQueue? flushNotificationQueue,
    EnsureUpcomingMonthlySeasons? ensureUpcomingMonthlySeasons,
    SettleMatchDays? settleMatchDays,
    GetMyH2hLeague? getMyH2hLeague,
    GetMyH2hMonth? getMyH2hMonth,
    GetH2hEliteTables? getH2hEliteTables,
    GetMyH2hCup? getMyH2hCup,
    GetOwnerH2hCup? getOwnerH2hCup,
    GetH2hCupBoard? getH2hCupBoard,
    GetOwnerH2hCupPicks? getOwnerH2hCupPicks,
    GetMyH2hRound? getMyH2hRound,
    GetMyH2hGroupRound? getMyH2hGroupRound,
    ListH2hRounds? listH2hRounds,
    ApproveH2hRound? approveH2hRound,
    WithdrawH2hRound? withdrawH2hRound,
    StartH2hPilot? startH2hPilot,
    RunH2hRounds? runH2hRounds,
    CloseH2hMonth? closeH2hMonth,
    DrawH2hMonth? drawH2hMonth,
    H2hAdminDesk? h2hAdminDesk,
    RunH2hAbsence? runH2hAbsence,
    AdminH2hAbsence? h2hAbsenceDesk,
    ListH2hInactive? listH2hInactive,
    RunH2hCup? runH2hCup,
    SeatH2hNewcomers? seatH2hNewcomers,
    AddH2hGroups? addH2hGroups,
    EvaluateBadges? evaluateBadges,
    this.providerSyncMode = ProviderSyncMode.off,
    this.listResultExceptions,
    this.syncProviderFixtures,
    this.syncProviderResults,
    this.liveScoreBoard,
    this.refreshLiveScores,
    this.correctLiveScore,
    this.syncMatchDetails,
    this.getMatchDetails,
    this.rescoreUnscoredResults,
    this.recordError,
    this.cacheEpochWatcher,
    this.moveSupportImages,
    this.adminErrorLog,
    this.adminErrorReleases,
    this.recordDeviceSighting,
    this.adminListSharedDevices,
    this.adminListNewPlayers,
    this.autoCrownMonths,
    this.adminSetMonthPrize,
    this.cupChampions,
    this.adminMessagePlayer,
    this.submitAnnouncement,
    this.ownerAnnouncementReview,
    this.autoCrownWeeks,
    this.ownerWeeks,
    this.listWeekChampions,
    this.listWeekPodium,
    this.getWeekBoard,
    this.getGroupWeekBoard,
    // NK418c2_03
    this.readWeekChampionPhoto,
    this.deleteMyAccount,
    this.ownerHiddenAccounts,
    this.ownerH2hReserves,
    this.ownerH2hPoints,
    this.ownerResetPassword,
    this.supportPeekPredictions,
    this.ownerPersonLinks,
    this.getCrestManifest,
    this.ownerCrests,
    this.uploadTeamCrest,
    this.ownerNotices,
    this.ownerAuditLog,
    this.adminActivityLog,
    this.ownerAdminActivity,
    this.ownerAuditReader,
    this.listOwnerAudit,
    this.ownerSwitchBoard,
    this.ownerSwitches,
    this.ownerAdmins,
    this.advanceFriendDuels,
    this.listFriendDuels,
    this.createFriendDuel,
    this.getFriendDuel,
    this.joinFriendDuel,
    this.leaveFriendDuel,
    this.cancelFriendDuel,
    this.friendDuelProfiles,
    this.listAllFriendDuels,
    this.reviewFriendDuel,
    this.moderateFriendDuel,
    this.getFriendDuelRound,
    this.getFriendDuelTies,
    this.getFriendDuelBalance,
    this.moveFriendDuelTeamPlayer,
    this.distributeFriendDuelTeams,
    this.openFriendDuelTeam,
    this.addFriendDuelTeamMember,
    this.startFriendDuelTeamRoom,
    this.removeFriendDuelTeamMember,
    this.getGroupDuelDay,
    this.getGroupDuelStandings,
    this.settleGroupDuels,
    RegisterDeviceToken? registerDeviceToken,
    SuspendUser? suspendUser,
    ReinstateUser? reinstateUser,
    ListUsers? listUsers,
    AdminGetUserStats? adminGetUserStats,
    AdminRenameUser? adminRenameUser,
    AdminSetFixturesHidden? adminSetFixturesHidden,
    AdminListFixtureCopies? adminListFixtureCopies,
    AdminMergeFixtureCopies? adminMergeFixtureCopies,
    AdminListDuplicateNames? adminListDuplicateNames,
    ListAuditLog? listAuditLog,
    ViewParticipantLedger? viewParticipantLedger,
    ExportPlayerDetails? exportPlayerDetails,
    PlayerExportFonts? exportFonts,
    AdminGetParticipantDisplayNames? adminGetParticipantDisplayNames,
    AdminListRoundPredictions? adminListRoundPredictions,
    AdminListFixturePredictions? adminListFixturePredictions,
    AdminGetUserFixturePredictions? adminGetUserFixturePredictions,
    ListMyFixturePredictions? listMyFixturePredictions,
    ListMyFixtureScores? listMyFixtureScores,
    ListMyActiveSeasons? listMyActiveSeasons,
    ListTeams? listTeams,
    ListLeagues? listLeagues,
    ListMonthlySeasons? listMonthlySeasons,
    AdminEmailAccess? adminEmailAccess,
    ConcealOwnerAccounts? concealOwnerAccounts,
  }) : checkHealth = checkHealth ?? _absentCheckHealth(),
       adminEmailAccess =
           adminEmailAccess ?? const AdminEmailAccess.alwaysMasked(),
       concealOwnerAccounts =
           concealOwnerAccounts ?? const ConcealOwnerAccounts.none(),
       getLatestBuild = getLatestBuild ?? _absentGetLatestBuild(),
       setMinSupportedBuild =
           setMinSupportedBuild ?? _absentSetMinSupportedBuild(),
       setMinSupportedPlayBuild =
           setMinSupportedPlayBuild ?? _absentSetMinSupportedPlayBuild(),
       refuseRetiredBuild =
           refuseRetiredBuild ??
           RefuseRetiredBuild(
             enabled: false,
             players: const _NoRetiredPlayers(),
           ),
       login = login ?? _absentLogin(),
       register = register ?? _absentRegister(),
       notifyNewUserRegistered =
           notifyNewUserRegistered ?? _absentNotifyNewUserRegistered(),
       requestPasswordReset =
           requestPasswordReset ?? _absentRequestPasswordReset(),
       updatePassword = updatePassword ?? _absentUpdatePassword(),
       verifyRecoveryCode = verifyRecoveryCode ?? _absentVerifyRecoveryCode(),
       signInWithGoogle = signInWithGoogle ?? _absentSignInWithGoogle(),
       refreshSession = refreshSession ?? _absentRefreshSession(),
       authenticateRequest =
           authenticateRequest ?? _absentAuthenticateRequest(),
       getCurrentUser = getCurrentUser ?? _absentGetCurrentUser(),
       enrolInOpenSeasons = enrolInOpenSeasons ?? _absentEnrolInOpenSeasons(),
       updateDisplayName = updateDisplayName ?? _absentUpdateDisplayName(),
       updateTimeZoneOffset =
           updateTimeZoneOffset ?? _absentUpdateTimeZoneOffset(),
       getMyStreak = getMyStreak ?? _absentGetMyStreak(),
       getMyInsights = getMyInsights ?? _absentGetMyInsights(),
       getMyDailyChallenge =
           getMyDailyChallenge ?? _absentGetMyDailyChallenge(),
       getMyBadges = getMyBadges ?? _absentGetMyBadges(),
       getMyNotificationPreferences =
           getMyNotificationPreferences ??
           _absentGetMyNotificationPreferences(),
       updateMyNotificationPreferences =
           updateMyNotificationPreferences ??
           _absentUpdateMyNotificationPreferences(),
       getMyFavoriteTeams = getMyFavoriteTeams ?? _absentGetMyFavoriteTeams(),
       setMyFavoriteTeams = setMyFavoriteTeams ?? _absentSetMyFavoriteTeams(),
       resolveExperimentVariant =
           resolveExperimentVariant ?? _absentResolveExperimentVariant(),
       setAvatar = setAvatar ?? _absentSetAvatar(),
       clearAvatar = clearAvatar ?? _absentClearAvatar(),
       readAvatar = readAvatar ?? _absentReadAvatar(),
       createCompetition = createCompetition ?? _absentCreateCompetition(),
       startSeason = startSeason ?? _absentStartSeason(),
       linkFixtureToRound = linkFixtureToRound ?? _absentLinkFixtureToRound(),
       removeFixtureFromRound =
           removeFixtureFromRound ?? _absentRemoveFixtureFromRound(),
       joinCompetition = joinCompetition ?? _absentJoinCompetition(),
       getCompetition = getCompetition ?? _absentGetCompetition(),
       getRound = getRound ?? _absentGetRound(),
       listCompetitions = listCompetitions ?? _absentListCompetitions(),
       listCompetitionSeasons =
           listCompetitionSeasons ?? _absentListCompetitionSeasons(),
       getCurrentSeason = getCurrentSeason ?? _absentGetCurrentSeason(),
       listSeasonRounds = listSeasonRounds ?? _absentListSeasonRounds(),
       browseRoundFixtures =
           browseRoundFixtures ?? _absentBrowseRoundFixtures(),
       browseSeasonFixtures =
           browseSeasonFixtures ?? _absentBrowseSeasonFixtures(),
       linkFixtureToSeason =
           linkFixtureToSeason ?? _absentLinkFixtureToSeason(),
       removeFixtureFromSeason =
           removeFixtureFromSeason ?? _absentRemoveFixtureFromSeason(),
       listCurrentMonthFixtures =
           listCurrentMonthFixtures ?? _absentListCurrentMonthFixtures(),
       submitPrediction = submitPrediction ?? _absentSubmitPrediction(),
       submitFixturePrediction =
           submitFixturePrediction ?? _absentSubmitFixturePrediction(),
       getMyPrediction = getMyPrediction ?? _absentGetMyPrediction(),
       listRoundPredictions =
           listRoundPredictions ?? _absentListRoundPredictions(),
       recordFixtureResult =
           recordFixtureResult ?? _absentRecordFixtureResult(),
       registerFixtureSchedule =
           registerFixtureSchedule ?? _absentRegisterFixtureSchedule(),
       correctFixtureSchedule =
           correctFixtureSchedule ?? _absentCorrectFixtureSchedule(),
       scoreFixture = scoreFixture ?? _absentScoreFixture(),
       adminGetParticipantDisplayNames =
           adminGetParticipantDisplayNames ??
           _absentAdminGetParticipantDisplayNames(),
       readParticipantLedger =
           readParticipantLedger ?? _absentReadParticipantLedger(),
       getSeasonLeaderboard =
           getSeasonLeaderboard ?? _absentGetSeasonLeaderboard(),
       listMySeasonRecords =
           listMySeasonRecords ?? _absentListMySeasonRecords(),
       getSeasonFixtureLeaderboard =
           getSeasonFixtureLeaderboard ?? _absentGetSeasonFixtureLeaderboard(),
       getFixtureScores = getFixtureScores ?? _absentGetFixtureScores(),
       getFixtureResult = getFixtureResult ?? _absentGetFixtureResult(),
       getFixturePredictionDistribution =
           getFixturePredictionDistribution ??
           _absentGetFixturePredictionDistribution(),
       listFixturePredictions =
           listFixturePredictions ?? _absentListFixturePredictions(),
       listPredictionReactions =
           listPredictionReactions ?? _absentListPredictionReactions(),
       listMyPredictionReactors =
           listMyPredictionReactors ?? _absentListMyPredictionReactors(),
       getPredictionsBoard =
           getPredictionsBoard ?? _absentGetPredictionsBoard(),
       reactToPrediction = reactToPrediction ?? _absentReactToPrediction(),
       removePredictionReaction =
           removePredictionReaction ?? _absentRemovePredictionReaction(),
       getLiveStanding = getLiveStanding ?? _absentGetLiveStanding(),
       adminGetFixtureScores =
           adminGetFixtureScores ?? _absentAdminGetFixtureScores(),
       adminCountFixtureScores =
           adminCountFixtureScores ?? _absentAdminCountFixtureScores(),
       adminViewPlayerPoints =
           adminViewPlayerPoints ?? _absentAdminViewPlayerPoints(),
       adminAddTeam = adminAddTeam ?? _absentAdminAddTeam(),
       adminAddLeague = adminAddLeague ?? _absentAdminAddLeague(),
       sendSupportMessage = sendSupportMessage ?? _absentSendSupportMessage(),
       h2hChat = h2hChat ?? _absentH2hChat(),
       getMySupportThread = getMySupportThread ?? _absentGetMySupportThread(),
       markMySupportRead = markMySupportRead ?? _absentMarkMySupportRead(),
       getMySupportUnread = getMySupportUnread ?? _absentGetMySupportUnread(),
       adminGetSupportInbox =
           adminGetSupportInbox ?? _absentAdminGetSupportInbox(),
       adminGetSupportConversation =
           adminGetSupportConversation ?? _absentAdminGetSupportConversation(),
       adminReplySupport = adminReplySupport ?? _absentAdminReplySupport(),
       adminMarkSupportRead =
           adminMarkSupportRead ?? _absentAdminMarkSupportRead(),
       adminSetSupportStatus =
           adminSetSupportStatus ?? _absentAdminSetSupportStatus(),
       notifySupportMessage =
           notifySupportMessage ?? _absentNotifySupportMessage(),
       sendSupportImage = sendSupportImage ?? _absentSendSupportImage(),
       getMySupportImage = getMySupportImage ?? _absentGetMySupportImage(),
       adminReplySupportImage =
           adminReplySupportImage ?? _absentAdminReplySupportImage(),
       adminGetSupportImage =
           adminGetSupportImage ?? _absentAdminGetSupportImage(),
       getHallOfFame = getHallOfFame ?? _absentGetHallOfFame(),
       getSportingSeasonLeaderboard =
           getSportingSeasonLeaderboard ??
           _absentGetSportingSeasonLeaderboard(),
       createGroup = createGroup ?? _absentCreateGroup(),
       getGroup = getGroup ?? _absentGetGroup(),
       joinGroupByInvite = joinGroupByInvite ?? _absentJoinGroupByInvite(),
       inviteToGroup = inviteToGroup ?? _absentInviteToGroup(),
       respondToGroupInvitation =
           respondToGroupInvitation ?? _absentRespondToGroupInvitation(),
       listMyGroupInvitations =
           listMyGroupInvitations ?? _absentListMyGroupInvitations(),
       renameGroup = renameGroup ?? _absentRenameGroup(),
       changeGroupSystem = changeGroupSystem ?? _absentChangeGroupSystem(),
       regenerateInvite = regenerateInvite ?? _absentRegenerateInvite(),
       leaveGroup = leaveGroup ?? _absentLeaveGroup(),
       removeGroupMember = removeGroupMember ?? _absentRemoveGroupMember(),
       deleteGroup = deleteGroup ?? _absentDeleteGroup(),
       listGroupMembers = listGroupMembers ?? _absentListGroupMembers(),
       listMyGroups = listMyGroups ?? _absentListMyGroups(),
       getGroupLeaderboard =
           getGroupLeaderboard ?? _absentGetGroupLeaderboard(),
       getGroupMonthBoard = getGroupMonthBoard ?? _absentGetGroupMonthBoard(),
       reactToRound = reactToRound ?? _absentReactToRound(),
       removeReaction = removeReaction ?? _absentRemoveReaction(),
       listRoundReactions = listRoundReactions ?? _absentListRoundReactions(),
       postFixtureToLedger =
           postFixtureToLedger ?? _absentPostFixtureToLedger(),
       reactToFixture = reactToFixture ?? _absentReactToFixture(),
       removeFixtureReaction =
           removeFixtureReaction ?? _absentRemoveFixtureReaction(),
       listFixtureReactions =
           listFixtureReactions ?? _absentListFixtureReactions(),
       searchGroupInvitees =
           searchGroupInvitees ?? _absentSearchGroupInvitees(),
       getGroupActivityFeed =
           getGroupActivityFeed ?? _absentGetGroupActivityFeed(),
       listMyNotifications =
           listMyNotifications ?? _absentListMyNotifications(),
       listMyNotificationFeed =
           listMyNotificationFeed ?? _absentListMyNotificationFeed(),
       publishAnnouncement =
           publishAnnouncement ?? _absentPublishAnnouncement(),
       getUnreadCount = getUnreadCount ?? _absentGetUnreadCount(),
       markNotificationRead =
           markNotificationRead ?? _absentMarkNotificationRead(),
       markAllNotificationsRead =
           markAllNotificationsRead ?? _absentMarkAllNotificationsRead(),
       sendPredictionReminders =
           sendPredictionReminders ?? _absentSendPredictionReminders(),
       sendPreMatchReminders =
           sendPreMatchReminders ?? _absentSendPreMatchReminders(),
       sendStreakSavers = sendStreakSavers ?? _absentSendStreakSavers(),
       sendIncompleteDayReminders =
           sendIncompleteDayReminders ?? _absentSendIncompleteDayReminders(),
       recordPushOpen = recordPushOpen ?? _absentRecordPushOpen(),
       recordScreenViews = recordScreenViews ?? _absentRecordScreenViews(),
       recordFrameReport = recordFrameReport ?? _absentRecordFrameReport(),
       adminGetFrameStats = adminGetFrameStats ?? _absentAdminGetFrameStats(),
       adminGetRetention = adminGetRetention ?? _absentAdminGetRetention(),
       adminGetChampionCandidates =
           adminGetChampionCandidates ?? _absentAdminGetChampionCandidates(),
       adminCrownMonthChampions =
           adminCrownMonthChampions ?? _absentAdminCrownMonthChampions(),
       adminSetChampionPhoto =
           adminSetChampionPhoto ?? _absentAdminSetChampionPhoto(),
       listMonthChampions = listMonthChampions ?? _absentListMonthChampions(),
       adminSetMonthPodium =
           adminSetMonthPodium ?? _absentAdminSetMonthPodium(),
       listMonthPodium = listMonthPodium ?? _absentListMonthPodium(),
       readChampionPhoto = readChampionPhoto ?? _absentReadChampionPhoto(),
       flushNotificationQueue =
           flushNotificationQueue ?? _absentFlushNotificationQueue(),
       ensureUpcomingMonthlySeasons =
           ensureUpcomingMonthlySeasons ??
           _absentEnsureUpcomingMonthlySeasons(),
       settleMatchDays = settleMatchDays ?? _absentSettleMatchDays(),
       getMyH2hLeague = getMyH2hLeague ?? _absentGetMyH2hLeague(),
       getMyH2hMonth = getMyH2hMonth ?? _absentGetMyH2hMonth(),
       getH2hEliteTables = getH2hEliteTables ?? _absentGetH2hEliteTables(),
       getMyH2hCup = getMyH2hCup ?? _absentGetMyH2hCup(),
       getOwnerH2hCup = getOwnerH2hCup ?? _absentGetOwnerH2hCup(),
       getH2hCupBoard = getH2hCupBoard ?? _absentGetH2hCupBoard(),
       getOwnerH2hCupPicks =
           getOwnerH2hCupPicks ?? _absentGetOwnerH2hCupPicks(),
       getMyH2hRound = getMyH2hRound ?? _absentGetMyH2hRound(),
       getMyH2hGroupRound = getMyH2hGroupRound ?? _absentGetMyH2hGroupRound(),
       listH2hRounds = listH2hRounds ?? _absentListH2hRounds(),
       approveH2hRound = approveH2hRound ?? _absentApproveH2hRound(),
       withdrawH2hRound = withdrawH2hRound ?? _absentWithdrawH2hRound(),
       startH2hPilot = startH2hPilot ?? _absentStartH2hPilot(),
       runH2hRounds = runH2hRounds ?? _absentRunH2hRounds(),
       closeH2hMonth = closeH2hMonth ?? _absentCloseH2hMonth(),
       drawH2hMonth = drawH2hMonth ?? _absentDrawH2hMonth(),
       h2hAdminDesk = h2hAdminDesk ?? _absentH2hAdminDesk(),
       runH2hAbsence = runH2hAbsence ?? _absentRunH2hAbsence(),
       h2hAbsenceDesk = h2hAbsenceDesk ?? _absentH2hAbsenceDesk(),
       listH2hInactive = listH2hInactive ?? _absentListH2hInactive(),
       runH2hCup = runH2hCup ?? _absentRunH2hCup(),
       seatH2hNewcomers = seatH2hNewcomers ?? _absentSeatH2hNewcomers(),
       addH2hGroups = addH2hGroups ?? _absentAddH2hGroups(),
       evaluateBadges = evaluateBadges ?? _absentEvaluateBadges(),
       registerDeviceToken =
           registerDeviceToken ?? _absentRegisterDeviceToken(),
       suspendUser = suspendUser ?? _absentSuspendUser(),
       reinstateUser = reinstateUser ?? _absentReinstateUser(),
       listUsers = listUsers ?? _absentListUsers(),
       adminGetUserStats = adminGetUserStats ?? _absentAdminGetUserStats(),
       adminRenameUser = adminRenameUser ?? _absentAdminRenameUser(),
       adminSetFixturesHidden =
           adminSetFixturesHidden ?? _absentAdminSetFixturesHidden(),
       adminListFixtureCopies =
           adminListFixtureCopies ??
           AdminListFixtureCopies(merger: _UnwiredFixtureMerger()),
       adminMergeFixtureCopies =
           adminMergeFixtureCopies ??
           AdminMergeFixtureCopies(merger: _UnwiredFixtureMerger()),
       adminListDuplicateNames =
           adminListDuplicateNames ?? _absentAdminListDuplicateNames(),
       listAuditLog = listAuditLog ?? _absentListAuditLog(),
       viewParticipantLedger =
           viewParticipantLedger ?? _absentViewParticipantLedger(),
       exportPlayerDetails =
           exportPlayerDetails ?? _absentExportPlayerDetails(),
       exportFonts = exportFonts ?? const PlayerExportFonts.empty(),
       adminListRoundPredictions =
           adminListRoundPredictions ?? _absentAdminListRoundPredictions(),
       adminListFixturePredictions =
           adminListFixturePredictions ?? _absentAdminListFixturePredictions(),
       adminGetUserFixturePredictions =
           adminGetUserFixturePredictions ??
           _absentAdminGetUserFixturePredictions(),
       listMyFixturePredictions =
           listMyFixturePredictions ?? _absentListMyFixturePredictions(),
       listMyFixtureScores =
           listMyFixtureScores ?? _absentListMyFixtureScores(),
       listMyActiveSeasons =
           listMyActiveSeasons ?? _absentListMyActiveSeasons(),
       listTeams = listTeams ?? _absentListTeams(),
       listLeagues = listLeagues ?? _absentListLeagues(),
       listMonthlySeasons = listMonthlySeasons ?? _absentListMonthlySeasons(),
       _connection = null,
       _jwksClient = null;

  /// Builds a [CheckHealth] wired to a repository that fails if pinged, so an
  /// unwired health slice surfaces immediately in a test.
  /// Backs an "absent" [AuthGateway]: throws if a test reaches the auth
  /// slice it never wired.
  static LoginWithPassword _absentLogin() =>
      LoginWithPassword(_UnwiredAuthGateway());

  /// Backs an "absent" [AuthGateway] for registration.
  static RegisterWithPassword _absentRegister() =>
      RegisterWithPassword(_UnwiredAuthGateway());

  static NotifyNewUserRegistered _absentNotifyNewUserRegistered() =>
      NotifyNewUserRegistered(
        targets: _UnwiredAdminPushTargetReader(),
        sender: const NoopPushSender(),
      );

  static RequestPasswordReset _absentRequestPasswordReset() =>
      RequestPasswordReset(_UnwiredAuthGateway());

  static UpdatePassword _absentUpdatePassword() =>
      UpdatePassword(_UnwiredAuthGateway());

  static VerifyRecoveryCode _absentVerifyRecoveryCode() =>
      VerifyRecoveryCode(_UnwiredAuthGateway());

  static SignInWithGoogle _absentSignInWithGoogle() =>
      SignInWithGoogle(_UnwiredAuthGateway());

  static RefreshSession _absentRefreshSession() =>
      RefreshSession(_UnwiredAuthGateway());

  static CheckHealth _absentCheckHealth() =>
      CheckHealth(_UnwiredHealthRepository());

  /// Backs an "absent" [GetLatestBuild] in [CompositionRoot.forTesting]:
  /// throws if a test reaches the update-check slice it never wired.
  static GetLatestBuild _absentGetLatestBuild() =>
      GetLatestBuild(_UnwiredBuildInfoRepository());

  /// Backs an "absent" [SetMinSupportedBuild] in [CompositionRoot.forTesting]:
  /// throws if a test reaches the update-policy slice it never wired.
  static SetMinSupportedBuild _absentSetMinSupportedBuild() =>
      SetMinSupportedBuild(
        policy: _UnwiredAppUpdatePolicyStore(),
        builds: _UnwiredBuildInfoRepository(),
      );

  /// Backs an "absent" [SetMinSupportedPlayBuild] in
  /// [CompositionRoot.forTesting]: throws if a test reaches the Play
  /// update-policy slice it never wired.
  static SetMinSupportedPlayBuild _absentSetMinSupportedPlayBuild() =>
      SetMinSupportedPlayBuild(
        changes: _UnwiredPlayMinBuildChangeStore(),
        owners: _UnwiredOwnerNotices(),
      );

  /// Builds an [AuthenticateRequest] over a verifier that throws if invoked.
  static AuthenticateRequest _absentAuthenticateRequest() =>
      AuthenticateRequest(_UnwiredTokenVerifier());

  /// Builds a [GetCurrentUser] over a directory that throws if invoked.
  static GetCurrentUser _absentGetCurrentUser() =>
      GetCurrentUser(_UnwiredUserDirectory());

  /// Back the "absent" avatar use-cases over a directory that throws if a
  /// test reaches the avatar slice it never wired.
  static SetAvatar _absentSetAvatar() =>
      SetAvatar(userDirectory: _UnwiredUserDirectory());

  static ClearAvatar _absentClearAvatar() =>
      ClearAvatar(userDirectory: _UnwiredUserDirectory());

  static ReadAvatar _absentReadAvatar() =>
      ReadAvatar(userDirectory: _UnwiredUserDirectory());

  /// Backs an "absent" [EnrolInOpenSeasons] over a repository that throws if
  /// a test reaches the enrolment slice it never wired.
  static EnrolInOpenSeasons _absentEnrolInOpenSeasons() => EnrolInOpenSeasons(
    competitionRepository: _UnwiredCompetitionRepository(),
    idGenerator: _unwiredIdGenerator,
  );

  /// Builds an "absent" [UpdateDisplayName] over a directory that throws
  /// if a test reaches the display-name slice it never wired.
  static UpdateDisplayName _absentUpdateDisplayName() =>
      UpdateDisplayName(userDirectory: _UnwiredUserDirectory());

  /// Builds an "absent" [UpdateTimeZoneOffset] over a directory that throws
  /// if a test reaches the time-zone slice it never wired.
  static UpdateTimeZoneOffset _absentUpdateTimeZoneOffset() =>
      UpdateTimeZoneOffset(userDirectory: _UnwiredUserDirectory());

  /// Builds an "absent" [GetMyStreak] over a repository that throws if a
  /// test reaches the streak slice it never wired.
  static GetMyStreak _absentGetMyStreak() =>
      GetMyStreak(streaks: _UnwiredStreakRepository(), clock: _unwiredClock);

  /// Builds an "absent" [GetMyInsights] over a reader that throws if a
  /// test reaches the insights slice it never wired.
  static GetMyInsights _absentGetMyInsights() => GetMyInsights(
    outcomes: _UnwiredPredictionOutcomeReader(),
    clock: _unwiredClock,
  );

  /// Builds an "absent" [GetMyDailyChallenge] over repositories that throw
  /// if a test reaches the daily-challenge slice it never wired.
  static GetMyDailyChallenge _absentGetMyDailyChallenge() =>
      GetMyDailyChallenge(
        competitionRepository: _unwiredCompetitionRepository,
        dailyChallenges: _UnwiredDailyChallengeRepository(),
        clock: _unwiredClock,
      );

  /// Builds an "absent" [GetMyBadges] over a reader that throws if a test
  /// reaches the badge wall it never wired.
  static GetMyBadges _absentGetMyBadges() =>
      GetMyBadges(badges: _UnwiredPlayerBadgeReader());

  /// Builds an "absent" [GetMyNotificationPreferences] over a repository
  /// that throws if a test reaches the preference slice it never wired.
  static GetMyNotificationPreferences _absentGetMyNotificationPreferences() =>
      GetMyNotificationPreferences(
        preferences: _UnwiredNotificationPreferenceRepository(),
      );

  /// Builds an "absent" [UpdateMyNotificationPreferences] over a repository
  /// that throws if a test reaches the preference slice it never wired.
  static UpdateMyNotificationPreferences
  _absentUpdateMyNotificationPreferences() => UpdateMyNotificationPreferences(
    preferences: _UnwiredNotificationPreferenceRepository(),
  );

  /// Builds an "absent" [GetMyFavoriteTeams] over a repository that throws
  /// if a test reaches the favorite-teams slice it never wired.
  static GetMyFavoriteTeams _absentGetMyFavoriteTeams() =>
      GetMyFavoriteTeams(favorites: _UnwiredFavoriteTeamRepository());

  /// Builds an "absent" [SetMyFavoriteTeams]; see [_absentGetMyFavoriteTeams].
  static SetMyFavoriteTeams _absentSetMyFavoriteTeams() =>
      SetMyFavoriteTeams(favorites: _UnwiredFavoriteTeamRepository());

  /// Builds an "absent" [ResolveExperimentVariant] over a repository that
  /// throws if a test reaches the experiment slice it never wired.
  static ResolveExperimentVariant _absentResolveExperimentVariant() =>
      ResolveExperimentVariant(experiments: _UnwiredExperimentRepository());

  /// A single throwing repository backing every "absent" competition use-case,
  /// so a test that reaches an unwired competition slice fails loudly.
  static final CompetitionRepository _unwiredCompetitionRepository =
      _UnwiredCompetitionRepository();

  static final RulesetProvider _unwiredRulesetProvider =
      _UnwiredRulesetProvider();

  static final IdGenerator _unwiredIdGenerator = _UnwiredIdGenerator();

  static final Clock _unwiredClock = _UnwiredClock();

  static CreateCompetition _absentCreateCompetition() => CreateCompetition(
    repository: _unwiredCompetitionRepository,
    idGenerator: _unwiredIdGenerator,
  );

  static StartSeason _absentStartSeason() => StartSeason(
    repository: _unwiredCompetitionRepository,
    idGenerator: _unwiredIdGenerator,
  );

  static LinkFixtureToRound _absentLinkFixtureToRound() =>
      LinkFixtureToRound(_unwiredCompetitionRepository);

  static RemoveFixtureFromRound _absentRemoveFixtureFromRound() =>
      RemoveFixtureFromRound(
        competitionRepository: _unwiredCompetitionRepository,
        fixtureResultRepository: _unwiredFixtureResultRepository,
      );

  static JoinCompetition _absentJoinCompetition() => JoinCompetition(
    repository: _unwiredCompetitionRepository,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  // Read-only Competition-browse query use-cases (BLOCKER FA-1). Each stand-in
  // is wired to the same loud throwing repository as the write use-cases above,
  // so a route test that reaches an unwired browse slice fails loudly.
  static GetCompetition _absentGetCompetition() =>
      GetCompetition(repository: _unwiredCompetitionRepository);

  static GetRound _absentGetRound() =>
      GetRound(repository: _unwiredCompetitionRepository);

  static ListCompetitions _absentListCompetitions() =>
      ListCompetitions(repository: _unwiredCompetitionRepository);

  static ListCompetitionSeasons _absentListCompetitionSeasons() =>
      ListCompetitionSeasons(repository: _unwiredCompetitionRepository);

  static ListMonthlySeasons _absentListMonthlySeasons() =>
      ListMonthlySeasons(repository: _unwiredCompetitionRepository);

  static GetCurrentSeason _absentGetCurrentSeason() => GetCurrentSeason(
    repository: _unwiredCompetitionRepository,
    clock: _unwiredClock,
  );

  static ListSeasonRounds _absentListSeasonRounds() =>
      ListSeasonRounds(repository: _unwiredCompetitionRepository);

  static BrowseRoundFixtures _absentBrowseRoundFixtures() =>
      BrowseRoundFixtures(
        competitionRepository: _unwiredCompetitionRepository,
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
      );

  static BrowseSeasonFixtures _absentBrowseSeasonFixtures() =>
      BrowseSeasonFixtures(
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
      );

  static LinkFixtureToSeason _absentLinkFixtureToSeason() =>
      LinkFixtureToSeason(
        competitionRepository: _unwiredCompetitionRepository,
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
      );

  static RemoveFixtureFromSeason _absentRemoveFixtureFromSeason() =>
      RemoveFixtureFromSeason(
        competitionRepository: _unwiredCompetitionRepository,
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
        fixtureResultRepository: _unwiredFixtureResultRepository,
      );

  static ListCurrentMonthFixtures _absentListCurrentMonthFixtures() =>
      ListCurrentMonthFixtures(
        competitionRepository: _unwiredCompetitionRepository,
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
        clock: _unwiredClock,
      );

  /// A single throwing repository backing every "absent" prediction use-case,
  /// so a test that reaches an unwired prediction slice fails loudly instead of
  /// touching a real database.
  static final PredictionRepository _unwiredPredictionRepository =
      _UnwiredPredictionRepository();

  static SubmitPrediction _absentSubmitPrediction() => SubmitPrediction(
    predictionRepository: _unwiredPredictionRepository,
    competitionRepository: _unwiredCompetitionRepository,
    fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static GetMyPrediction _absentGetMyPrediction() => GetMyPrediction(
    predictionRepository: _unwiredPredictionRepository,
    competitionRepository: _unwiredCompetitionRepository,
  );

  static ListRoundPredictions _absentListRoundPredictions() =>
      ListRoundPredictions(
        predictionRepository: _unwiredPredictionRepository,
        competitionRepository: _unwiredCompetitionRepository,
      );

  /// Backs the "absent" fixture-prediction use-case, so a test that reaches
  /// an unwired Axiom-4-Amendment prediction slice fails loudly instead of
  /// touching a real database.
  static final FixturePredictionRepository _unwiredFixturePredictionRepository =
      _UnwiredFixturePredictionRepository();

  static SubmitFixturePrediction _absentSubmitFixturePrediction() =>
      SubmitFixturePrediction(
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
        competitionRepository: _unwiredCompetitionRepository,
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
        idGenerator: _unwiredIdGenerator,
        clock: _unwiredClock,
      );

  /// Throwing scoring repositories backing every "absent" scoring use-case, so
  /// a test that reaches an unwired scoring slice fails loudly instead of
  /// touching a real database.
  static final FixtureResultRepository _unwiredFixtureResultRepository =
      _UnwiredFixtureResultRepository();

  static RecordFixtureResult _absentRecordFixtureResult() =>
      RecordFixtureResult(
        resultRepository: _unwiredFixtureResultRepository,
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
        clock: _unwiredClock,
        monthFreeze: _UnwiredFixtureMonthFreeze(),
        owners: _UnwiredOwnerNotices(),
      );

  static final FixtureScheduleRepository _unwiredFixtureScheduleRepository =
      _UnwiredFixtureScheduleRepository();

  static RegisterFixtureSchedule _absentRegisterFixtureSchedule() =>
      RegisterFixtureSchedule(
        repository: _unwiredFixtureScheduleRepository,
        idGenerator: _unwiredIdGenerator,
      );

  static CorrectFixtureSchedule _absentCorrectFixtureSchedule() =>
      CorrectFixtureSchedule(
        _unwiredFixtureScheduleRepository,
        auditRecorder: _absentAuditRecorder(),
        clock: _unwiredClock,
      );

  static final TeamRepository _unwiredTeamRepository = _UnwiredTeamRepository();

  static ListTeams _absentListTeams() =>
      ListTeams(repository: _unwiredTeamRepository);

  static final LeagueRepository _unwiredLeagueRepository =
      _UnwiredLeagueRepository();

  static ListLeagues _absentListLeagues() =>
      ListLeagues(repository: _unwiredLeagueRepository);

  /// Backs the "absent" fixture-scoring use-case, so a test that reaches an
  /// unwired Axiom-4-Amendment scoring slice fails loudly instead of touching
  /// a real database.
  static final FixtureScoreRepository _unwiredFixtureScoreRepository =
      _UnwiredFixtureScoreRepository();

  static ScoreFixture _absentScoreFixture() => ScoreFixture(
    fixturePredictionRepository: _unwiredFixturePredictionRepository,
    resultRepository: _unwiredFixtureResultRepository,
    scoreRepository: _unwiredFixtureScoreRepository,
    rulesetProvider: _unwiredRulesetProvider,
  );

  /// Throwing ledger repositories backing every "absent" ledger use-case, so a
  /// test that reaches an unwired ledger slice fails loudly instead of touching
  /// a real database.
  static final LedgerRepository _unwiredLedgerRepository =
      _UnwiredLedgerRepository();

  /// NK429: where the export's Arabic fonts live on the server image;
  /// the copy from the app's assets is the runner script's step.
  static const String _exportFontsDir = 'assets/fonts';

  /// NK429: a stand-in source that fails loudly, so a test that reaches
  /// the export without wiring it knows at once.
  static final _UnwiredPlayerExportSource _unwiredPlayerExportSource =
      _UnwiredPlayerExportSource();

  static final ParticipantReader _unwiredParticipantReader =
      _UnwiredParticipantReader();

  // Unlike its siblings this one ANSWERS rather than throws. The snapshot is
  // decoration on a board: a root that wires the fixture-leaderboard slice
  // without a snapshot reader should render a board with no arrows, not fail.
  static final RankSnapshotReader _unwiredRankSnapshotReader =
      _EmptyRankSnapshotReader();

  static ReadParticipantLedger _absentReadParticipantLedger() =>
      ReadParticipantLedger(
        participantReader: _unwiredParticipantReader,
        ledgerRepository: _unwiredLedgerRepository,
      );

  /// A single throwing repository backing the "absent" leaderboard use-case, so
  /// a test that reaches an unwired leaderboard slice fails loudly instead of
  /// touching a real database.
  static final LeaderboardRepository _unwiredLeaderboardRepository =
      _UnwiredLeaderboardRepository();

  static GetSeasonLeaderboard _absentGetSeasonLeaderboard() =>
      GetSeasonLeaderboard(
        leaderboardRepository: _unwiredLeaderboardRepository,
        competitionRepository: _unwiredCompetitionRepository,
      );

  /// Backs the "absent" [ListMySeasonRecords] -- throws on use, mirroring
  /// [_absentGetSeasonLeaderboard].
  static ListMySeasonRecords _absentListMySeasonRecords() =>
      ListMySeasonRecords(leaderboardRepository: _unwiredLeaderboardRepository);

  /// Backs the "absent" [GetSeasonFixtureLeaderboard]'s repositories: throws
  /// so a test that reaches this path fails loudly instead of silently
  /// touching a real database — mirrors [_absentGetSeasonLeaderboard].
  static GetSeasonFixtureLeaderboard _absentGetSeasonFixtureLeaderboard() =>
      GetSeasonFixtureLeaderboard(
        competitionRepository: _unwiredCompetitionRepository,
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
        fixtureTotalsReader: _UnwiredFixtureTotalsReader(),
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
        participantReader: _unwiredParticipantReader,
        rankSnapshotReader: _unwiredRankSnapshotReader,
      );

  /// Backs the "absent" [GetFixtureScores]'s repositories: throws so a
  /// test that reaches this path fails loudly instead of silently touching
  /// a real database — mirrors [_absentGetSeasonFixtureLeaderboard].
  static GetFixturePredictionDistribution
  _absentGetFixturePredictionDistribution() => GetFixturePredictionDistribution(
    fixturePredictionRepository: _unwiredFixturePredictionRepository,
  );

  static GetFixtureScores _absentGetFixtureScores() => GetFixtureScores(
    competitionRepository: _unwiredCompetitionRepository,
    fixturePredictionRepository: _unwiredFixturePredictionRepository,
    fixtureScoreRepository: _unwiredFixtureScoreRepository,
  );

  /// Backs the "absent" [ListFixturePredictions]: throws so a test that
  /// reaches it fails loudly instead of touching a real database.
  static ListFixturePredictions _absentListFixturePredictions() =>
      ListFixturePredictions(
        competitionRepository: _unwiredCompetitionRepository,
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
        participantReader: _unwiredParticipantReader,
        clock: _unwiredClock,
      );

  /// Back the "absent" prediction-reaction use-cases (migration 0094):
  /// loud if a test reaches one it did not wire.
  static ListPredictionReactions _absentListPredictionReactions() =>
      ListPredictionReactions(
        reveal: _absentListFixturePredictions(),
        reactions: _UnwiredPredictionReactionRepository(),
      );

  /// Backs the "absent" [ListMyPredictionReactors]: loud if a test
  /// reaches it without wiring it.
  static ListMyPredictionReactors _absentListMyPredictionReactors() =>
      ListMyPredictionReactors(
        reveal: _absentListFixturePredictions(),
        competition: _unwiredCompetitionRepository,
        reactions: _UnwiredPredictionReactionRepository(),
        participants: _unwiredParticipantReader,
      );

  /// Backs the "absent" [GetPredictionsBoard]: its gate and stores
  /// throw, so a test that reaches it without wiring it fails loudly.
  static GetPredictionsBoard _absentGetPredictionsBoard() =>
      GetPredictionsBoard(
        reveal: _absentListFixturePredictions(),
        scores: _unwiredFixtureScoreRepository,
        results: _NoFixtureResults(),
        reactions: _UnwiredPredictionReactionRepository(),
      );

  static ReactToPrediction _absentReactToPrediction() => ReactToPrediction(
    reveal: _absentListFixturePredictions(),
    competition: _unwiredCompetitionRepository,
    reactions: _UnwiredPredictionReactionRepository(),
    notify: CreateNotification(
      notifications: _unwiredNotificationRepository,
      idGenerator: _unwiredIdGenerator,
      clock: _unwiredClock,
    ),
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static RemovePredictionReaction _absentRemovePredictionReaction() =>
      RemovePredictionReaction(
        reveal: _absentListFixturePredictions(),
        reactions: _UnwiredPredictionReactionRepository(),
      );

  /// Backs the "absent" [GetLiveStanding]: loud if a test reaches it.
  static GetLiveStanding _absentGetLiveStanding() => GetLiveStanding(
    competition: _unwiredCompetitionRepository,
    fixturePredictions: _unwiredFixturePredictionRepository,
    totals: _UnwiredFixtureTotalsReader(),
    results: _unwiredFixtureResultRepository,
    rulesets: _unwiredRulesetProvider,
    liveScores: null,
  );

  /// Unlike the other absent use-cases this one is quiet: the result is an
  /// optional enrichment of the scores read, so a test root that did not
  /// wire it simply sees no recorded result (never a real database).
  static GetFixtureResult _absentGetFixtureResult() =>
      GetFixtureResult(results: _NoFixtureResults());

  /// Backs the "absent" [AdminGetFixtureScores]: throws so a test that
  /// reaches this admin-bypass path fails loudly instead of silently
  /// touching a real database — mirrors _absentAdminGetRoundScores.
  static AdminGetFixtureScores _absentAdminGetFixtureScores() =>
      AdminGetFixtureScores(
        fixtureScoreRepository: _unwiredFixtureScoreRepository,
      );

  /// Backs the "absent" [AdminCountFixtureScores]: throws if a test reaches
  /// the counted-fixtures read it never wired.
  static AdminCountFixtureScores _absentAdminCountFixtureScores() =>
      AdminCountFixtureScores(counter: _UnwiredFixtureScoreCounter());

  /// Backs the "absent" [AdminViewPlayerPoints]: throws if a test reaches
  /// the player's points it never wired.
  static AdminViewPlayerPoints _absentAdminViewPlayerPoints() =>
      AdminViewPlayerPoints(
        reader: _UnwiredPlayerPointsReader(),
        auditRecorder: _absentAuditRecorder(),
      );

  /// Backs the "absent" [AdminAddTeam]: throws if a test reaches the
  /// catalog write it never wired.
  static AdminAddTeam _absentAdminAddTeam() => AdminAddTeam(
    writer: _UnwiredTeamCatalogWriter(),
    auditRecorder: _absentAuditRecorder(),
  );

  /// Backs the "absent" [AdminAddLeague]: throws if a test reaches the
  /// league catalog write it never wired.
  static AdminAddLeague _absentAdminAddLeague() => AdminAddLeague(
    writer: _UnwiredLeagueCatalogWriter(),
    auditRecorder: _absentAuditRecorder(),
  );

  /// Backs the "absent" support chat use-cases (script 165): each throws if
  /// a test reaches a support slice it never wired.
  static SendSupportMessage _absentSendSupportMessage() => SendSupportMessage(
    chats: _UnwiredSupportChatRepository(),
    clock: _unwiredClock,
  );

  /// Backs the "absent" group chat (script 281): throws if a test reaches
  /// the chat it never wired.
  static H2hChat _absentH2hChat() =>
      H2hChat(chats: _UnwiredH2hChatRepository(), clock: _unwiredClock);

  static GetMySupportThread _absentGetMySupportThread() =>
      GetMySupportThread(chats: _UnwiredSupportChatRepository());

  static MarkMySupportRead _absentMarkMySupportRead() => MarkMySupportRead(
    chats: _UnwiredSupportChatRepository(),
    clock: _unwiredClock,
  );

  static GetMySupportUnread _absentGetMySupportUnread() =>
      GetMySupportUnread(chats: _UnwiredSupportChatRepository());

  static AdminGetSupportInbox _absentAdminGetSupportInbox() =>
      AdminGetSupportInbox(chats: _UnwiredSupportChatRepository());

  static AdminGetSupportConversation _absentAdminGetSupportConversation() =>
      AdminGetSupportConversation(chats: _UnwiredSupportChatRepository());

  static AdminReplySupport _absentAdminReplySupport() => AdminReplySupport(
    chats: _UnwiredSupportChatRepository(),
    clock: _unwiredClock,
  );

  static AdminMarkSupportRead _absentAdminMarkSupportRead() =>
      AdminMarkSupportRead(
        chats: _UnwiredSupportChatRepository(),
        clock: _unwiredClock,
      );

  static AdminSetSupportStatus _absentAdminSetSupportStatus() =>
      AdminSetSupportStatus(
        chats: _UnwiredSupportChatRepository(),
        clock: _unwiredClock,
      );

  static NotifySupportMessage _absentNotifySupportMessage() =>
      NotifySupportMessage(
        chats: _UnwiredSupportChatRepository(),
        admins: _UnwiredAdminPushTargetReader(),
        sender: const NoopPushSender(),
      );

  static SendSupportImage _absentSendSupportImage() => SendSupportImage(
    images: _UnwiredSupportImageRepository(),
    clock: _unwiredClock,
  );

  static GetMySupportImage _absentGetMySupportImage() =>
      GetMySupportImage(images: _UnwiredSupportImageRepository());

  static AdminReplySupportImage _absentAdminReplySupportImage() =>
      AdminReplySupportImage(
        images: _UnwiredSupportImageRepository(),
        clock: _unwiredClock,
      );

  static AdminGetSupportImage _absentAdminGetSupportImage() =>
      AdminGetSupportImage(images: _UnwiredSupportImageRepository());

  /// Backs the "absent" [GetHallOfFame]: throws so a test that reaches an
  /// unwired Hall of Fame slice fails loudly instead of touching a real
  /// database.
  static GetHallOfFame _absentGetHallOfFame() =>
      GetHallOfFame(leaderboardRepository: _unwiredLeaderboardRepository);

  /// Backs the "absent" [GetSportingSeasonLeaderboard]: its reader and clock
  /// both throw, so a test that reaches it fails loudly.
  static GetSportingSeasonLeaderboard _absentGetSportingSeasonLeaderboard() =>
      GetSportingSeasonLeaderboard(
        reader: _UnwiredSportingSeasonStandingsReader(),
        clock: _unwiredClock,
      );

  /// A single throwing repository backing every "absent" group use-case, so a
  /// test that reaches an unwired group slice fails loudly instead of touching
  /// a real database. The same instance implements BOTH `GroupRepository` AND
  /// `GroupStandingsReader` (the production `PostgresGroupRepository` does too),
  /// so it also backs the absent group-leaderboard read.
  static final _UnwiredGroupRepository _unwiredGroupRepository =
      _UnwiredGroupRepository();

  static final InviteCodeGenerator _unwiredInviteCodeGenerator =
      _UnwiredInviteCodeGenerator();

  static CreateGroup _absentCreateGroup() => CreateGroup(
    repository: _unwiredGroupRepository,
    idGenerator: _unwiredIdGenerator,
    inviteCodeGenerator: _unwiredInviteCodeGenerator,
    clock: _unwiredClock,
  );

  static GetGroup _absentGetGroup() =>
      GetGroup(repository: _unwiredGroupRepository);

  static JoinGroupByInvite _absentJoinGroupByInvite() => JoinGroupByInvite(
    repository: _unwiredGroupRepository,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  /// Backs the "absent" invitation use-cases (0097): loud if a test
  /// reaches them.
  static final GroupInvitationRepository _unwiredGroupInvitations =
      _UnwiredGroupInvitationRepository();

  static InviteToGroup _absentInviteToGroup() => InviteToGroup(
    groups: _unwiredGroupRepository,
    invitations: _unwiredGroupInvitations,
    notify: CreateNotification(
      notifications: _unwiredNotificationRepository,
      idGenerator: _unwiredIdGenerator,
      clock: _unwiredClock,
    ),
    sender: const NoopPushSender(),
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static RespondToGroupInvitation _absentRespondToGroupInvitation() =>
      RespondToGroupInvitation(
        invitations: _unwiredGroupInvitations,
        groups: _unwiredGroupRepository,
        join: _absentJoinGroupByInvite(),
        clock: _unwiredClock,
      );

  static ListMyGroupInvitations _absentListMyGroupInvitations() =>
      ListMyGroupInvitations(invitations: _unwiredGroupInvitations);

  static RenameGroup _absentRenameGroup() =>
      RenameGroup(repository: _unwiredGroupRepository);

  static ChangeGroupSystem _absentChangeGroupSystem() => ChangeGroupSystem(
    repository: _unwiredGroupRepository,
    clock: _unwiredClock,
  );

  static RegenerateInvite _absentRegenerateInvite() => RegenerateInvite(
    repository: _unwiredGroupRepository,
    inviteCodeGenerator: _unwiredInviteCodeGenerator,
  );

  static LeaveGroup _absentLeaveGroup() => LeaveGroup(
    groups: _unwiredGroupRepository,
    roster: _unwiredGroupRepository,
  );

  static RemoveGroupMember _absentRemoveGroupMember() => RemoveGroupMember(
    groups: _unwiredGroupRepository,
    roster: _unwiredGroupRepository,
  );

  static DeleteGroup _absentDeleteGroup() => DeleteGroup(
    groups: _unwiredGroupRepository,
    roster: _unwiredGroupRepository,
  );

  static ListGroupMembers _absentListGroupMembers() =>
      ListGroupMembers(repository: _unwiredGroupRepository);

  static ListMyGroups _absentListMyGroups() =>
      ListMyGroups(repository: _unwiredGroupRepository);

  static GetGroupLeaderboard _absentGetGroupLeaderboard() =>
      GetGroupLeaderboard(
        repository: _unwiredGroupRepository,
        standingsReader: _unwiredGroupRepository,
      );

  /// Backs the "absent" [GetGroupMonthBoard]: loud if a test reaches it.
  static GetGroupMonthBoard _absentGetGroupMonthBoard() => GetGroupMonthBoard(
    groups: _unwiredGroupRepository,
    competition: _unwiredCompetitionRepository,
    fixturePredictions: _unwiredFixturePredictionRepository,
    schedules: _unwiredFixtureScheduleRepository,
    totals: _UnwiredFixtureTotalsReader(),
    participants: _unwiredParticipantReader,
  );

  /// A single throwing reaction repository backing every "absent" Social
  /// reaction use-case, and a throwing feed reader backing the "absent" feed
  /// read, so a test that reaches an unwired social slice fails loudly instead
  /// of touching a real database. The group gate reuses the same
  /// `_unwiredGroupRepository` as the Groups slice.
  static final ReactionRepository _unwiredReactionRepository =
      _UnwiredReactionRepository();

  static final ActivityFeedReader _unwiredActivityFeedReader =
      _UnwiredActivityFeedReader();
  static final FixtureLedgerRepository _unwiredFixtureLedgerRepository =
      _UnwiredFixtureLedgerRepository();
  static final FixtureReactionRepository _unwiredFixtureReactionRepository =
      _UnwiredFixtureReactionRepository();

  static ReactToRound _absentReactToRound() => ReactToRound(
    reactions: _unwiredReactionRepository,
    groups: _unwiredGroupRepository,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static RemoveReaction _absentRemoveReaction() => RemoveReaction(
    reactions: _unwiredReactionRepository,
    groups: _unwiredGroupRepository,
  );

  static ListRoundReactions _absentListRoundReactions() => ListRoundReactions(
    reactions: _unwiredReactionRepository,
    groups: _unwiredGroupRepository,
  );

  static PostFixtureToLedger _absentPostFixtureToLedger() =>
      PostFixtureToLedger(
        fixtureScoreRepository: _unwiredFixtureScoreRepository,
        fixtureLedgerRepository: _unwiredFixtureLedgerRepository,
        idGenerator: _unwiredIdGenerator,
        clock: _unwiredClock,
      );

  static ReactToFixture _absentReactToFixture() => ReactToFixture(
    reactions: _unwiredFixtureReactionRepository,
    groups: _unwiredGroupRepository,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static RemoveFixtureReaction _absentRemoveFixtureReaction() =>
      RemoveFixtureReaction(
        reactions: _unwiredFixtureReactionRepository,
        groups: _unwiredGroupRepository,
      );

  static ListFixtureReactions _absentListFixtureReactions() =>
      ListFixtureReactions(
        reactions: _unwiredFixtureReactionRepository,
        groups: _unwiredGroupRepository,
      );

  /// Backs the "absent" [SearchGroupInvitees]: loud if a test reaches it.
  static SearchGroupInvitees _absentSearchGroupInvitees() =>
      SearchGroupInvitees(players: _UnwiredInviteeDirectory());

  static GetGroupActivityFeed _absentGetGroupActivityFeed() =>
      GetGroupActivityFeed(
        feed: _unwiredActivityFeedReader,
        groups: _unwiredGroupRepository,
      );

  /// A single throwing notification repository backing every "absent"
  /// Notifications use-case, so a test that reaches an unwired notification
  /// slice fails loudly instead of touching a real database. The three
  /// recipient-facing use-cases (`ListMyNotifications`/`GetUnreadCount`/
  /// `MarkNotificationRead`) are the only client-callable notification surface
  /// (decision #4 — creation is server-triggered only, no client route).
  static final NotificationRepository _unwiredNotificationRepository =
      _UnwiredNotificationRepository();

  /// Backs the "absent" [EnsureUpcomingMonthlySeasons]: its repository
  /// throws, so a test that reaches it fails loudly.
  static EnsureUpcomingMonthlySeasons _absentEnsureUpcomingMonthlySeasons() =>
      EnsureUpcomingMonthlySeasons(
        repository: _unwiredCompetitionRepository,
        idGenerator: _unwiredIdGenerator,
      );

  /// Backs the "absent" [SettleMatchDays]: its store throws, so a test that
  /// reaches it fails loudly.
  static SettleMatchDays _absentSettleMatchDays() =>
      SettleMatchDays(store: _UnwiredMatchDaySettlementStore());

  /// Backs every "absent" head-to-head use-case: one stand-in for all four
  /// ports, which throws, so a test that reaches a slice it never wired
  /// fails loudly.
  static final _UnwiredH2h _unwiredH2h = _UnwiredH2h();

  static GetMyH2hLeague _absentGetMyH2hLeague() => GetMyH2hLeague(
    leagues: _unwiredH2h,
    rounds: _unwiredH2h,
    sheets: _unwiredH2h,
    profiles: _UnwiredWeeklyLeagueProfileReader(),
    clock: _unwiredClock,
  );

  static GetMyH2hCup _absentGetMyH2hCup() => GetMyH2hCup(
    cups: _UnwiredH2hCups(),
    profiles: _UnwiredWeeklyLeagueProfileReader(),
    clock: _unwiredClock,
  );

  static GetOwnerH2hCup _absentGetOwnerH2hCup() => GetOwnerH2hCup(
    cups: _UnwiredH2hCups(),
    rounds: _unwiredH2h,
    profiles: _UnwiredWeeklyLeagueProfileReader(),
    clock: _unwiredClock,
  );

  // NK313_02
  static GetOwnerH2hCupPicks _absentGetOwnerH2hCupPicks() =>
      GetOwnerH2hCupPicks(
        cups: _UnwiredH2hCups(),
        picks: _UnwiredH2hCupOwnerPickReader(),
        profiles: _UnwiredWeeklyLeagueProfileReader(),
        clock: _unwiredClock,
      );

  // NK312_03
  static GetH2hCupBoard _absentGetH2hCupBoard() => GetH2hCupBoard(
    cups: _UnwiredH2hCups(),
    picks: _UnwiredH2hCupPickReader(),
    profiles: _UnwiredWeeklyLeagueProfileReader(),
    clock: _unwiredClock,
  );

  static GetH2hEliteTables _absentGetH2hEliteTables() => GetH2hEliteTables(
    groups: AdminGetH2hGroups(
      leagues: _unwiredH2h,
      rounds: _unwiredH2h,
      sheets: _unwiredH2h,
      profiles: _UnwiredWeeklyLeagueProfileReader(),
      clock: _unwiredClock,
    ),
  );

  static GetMyH2hMonth _absentGetMyH2hMonth() => GetMyH2hMonth(
    league: _absentGetMyH2hLeague(),
    rounds: _unwiredH2h,
    clock: _unwiredClock,
  );

  static GetMyH2hGroupRound _absentGetMyH2hGroupRound() =>
      GetMyH2hGroupRound(league: _absentGetMyH2hLeague(), sheets: _unwiredH2h);

  static GetMyH2hRound _absentGetMyH2hRound() => GetMyH2hRound(
    league: _absentGetMyH2hLeague(),
    fixtures: _UnwiredH2hFixtures(),
    clock: _unwiredClock,
  );

  static ListH2hRounds _absentListH2hRounds() => ListH2hRounds(
    rounds: _unwiredH2h,
    leagues: _unwiredH2h,
    clock: _unwiredClock,
  );

  static ApproveH2hRound _absentApproveH2hRound() => ApproveH2hRound(
    rounds: _unwiredH2h,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static WithdrawH2hRound _absentWithdrawH2hRound() =>
      WithdrawH2hRound(rounds: _unwiredH2h);

  static StartH2hPilot _absentStartH2hPilot() => StartH2hPilot(
    leagues: _unwiredH2h,
    source: _unwiredH2h,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static RunH2hRounds _absentRunH2hRounds() => RunH2hRounds(
    rounds: _unwiredH2h,
    leagues: _unwiredH2h,
    idGenerator: _unwiredIdGenerator,
  );

  static CloseH2hMonth _absentCloseH2hMonth() => CloseH2hMonth(
    leagues: _unwiredH2h,
    rounds: _unwiredH2h,
    sheets: _unwiredH2h,
    events: _UnwiredGamificationEventSink(),
    idGenerator: _unwiredIdGenerator,
  );

  static DrawH2hMonth _absentDrawH2hMonth() => DrawH2hMonth(
    leagues: _unwiredH2h,
    source: _unwiredH2h,
    idGenerator: _unwiredIdGenerator,
  );

  /// Backs the "absent" [H2hAdminDesk]: every port throws, so a test
  /// that reaches an admin slice it never wired fails loudly.
  static H2hAdminDesk _absentH2hAdminDesk() => H2hAdminDesk(
    groups: AdminGetH2hGroups(
      leagues: _unwiredH2h,
      rounds: _unwiredH2h,
      sheets: _unwiredH2h,
      profiles: _UnwiredWeeklyLeagueProfileReader(),
      clock: _unwiredClock,
    ),
    groupRound: AdminGetH2hGroupRound(
      leagues: _unwiredH2h,
      rounds: _unwiredH2h,
      sheets: _unwiredH2h,
      profiles: _UnwiredWeeklyLeagueProfileReader(),
      clock: _unwiredClock,
    ),
    player: AdminGetH2hPlayer(month: _absentGetMyH2hMonth()),
    controls: AdminH2hControls(
      controls: _UnwiredH2hControls(),
      leagues: _unwiredH2h,
      rounds: _unwiredH2h,
      reports: _UnwiredH2hControls(),
      profiles: _UnwiredWeeklyLeagueProfileReader(),
      runRounds: _absentRunH2hRounds(),
      runAbsence: _absentRunH2hAbsence(),
      runCup: _absentRunH2hCup(),
      closeMonth: _absentCloseH2hMonth(),
      drawMonth: _absentDrawH2hMonth(),
      idGenerator: _unwiredIdGenerator,
      clock: _unwiredClock,
      // NKSEC12C_01
      owners: _UnwiredOwnerNotices(),
    ),
  );

  /// Backs the "absent" [RunH2hAbsence] (0189): every port throws.
  static RunH2hAbsence _absentRunH2hAbsence() => RunH2hAbsence(
    leagues: _unwiredH2h,
    rounds: _unwiredH2h,
    sheets: _unwiredH2h,
    moves: _UnwiredH2hSeatMoves(),
    sender: const NoopPushSender(),
    idGenerator: _unwiredIdGenerator,
  );

  /// Backs the "absent" [RunH2hCup] (0190): every port throws.
  static RunH2hCup _absentRunH2hCup() => RunH2hCup(
    cups: _UnwiredH2hCups(),
    rounds: _unwiredH2h,
    leagues: _unwiredH2h,
    sheets: _unwiredH2h,
    idGenerator: _unwiredIdGenerator,
  );

  /// Backs the "absent" [SeatH2hNewcomers] (0213): every port throws.
  static SeatH2hNewcomers _absentSeatH2hNewcomers() => SeatH2hNewcomers(
    newcomers: _UnwiredH2hNewcomers(),
    leagues: _unwiredH2h,
    rounds: _unwiredH2h,
    idGenerator: _unwiredIdGenerator,
  );

  /// Backs the "absent" [ListH2hInactive] (NK388): its reader throws.
  static ListH2hInactive _absentListH2hInactive() => ListH2hInactive(
    reader: _UnwiredH2hInactiveReader(),
    clock: _unwiredClock,
  );

  /// Backs the "absent" [AdminH2hAbsence] (0189): every port throws.
  static AdminH2hAbsence _absentH2hAbsenceDesk() => AdminH2hAbsence(
    leagues: _unwiredH2h,
    rounds: _unwiredH2h,
    sheets: _unwiredH2h,
    moves: _UnwiredH2hSeatMoves(),
    profiles: _UnwiredWeeklyLeagueProfileReader(),
    sender: const NoopPushSender(),
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
    // NKSEC12B_01
    owners: _UnwiredOwnerNotices(),
  );

  /// Backs the "absent" [AddH2hGroups]: every port throws, so a test
  /// that reaches it without wiring it fails loudly.
  static AddH2hGroups _absentAddH2hGroups() => AddH2hGroups(
    leagues: _unwiredH2h,
    extension: _UnwiredH2hGroupExtension(),
    controls: _UnwiredH2hControls(),
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  /// Backs the "absent" [EvaluateBadges]: its reader throws, so a test that
  /// reaches it fails loudly.
  static EvaluateBadges _absentEvaluateBadges() => EvaluateBadges(
    progress: _UnwiredBadgeProgressReader(),
    events: _UnwiredGamificationEventSink(),
    idGenerator: _unwiredIdGenerator,
  );

  /// Backs an "absent" [SendPredictionReminders]: the reminder sweep is
  /// never exercised by a route test, and a silent no-op would hide a
  /// wiring bug in the one test that does reach it.
  static SendPredictionReminders _absentSendPredictionReminders() =>
      SendPredictionReminders(
        reminders: _UnwiredPredictionReminderRepository(),
        sender: const NoopPushSender(),
        preferences: _UnwiredNotificationPreferenceRepository(),
      );

  /// Backs an "absent" [SendPreMatchReminders]: like the reminder sweep,
  /// never reached by a route test, and loud if one ever does.
  static SendPreMatchReminders _absentSendPreMatchReminders() =>
      SendPreMatchReminders(
        reminders: _UnwiredPreMatchReminderRepository(),
        budget: _UnwiredPredictionReminderRepository(),
        sender: const NoopPushSender(),
      );

  /// Backs an "absent" [SendStreakSavers]: never reached by a route test.
  static SendStreakSavers _absentSendStreakSavers() => SendStreakSavers(
    savers: _UnwiredStreakSaverRepository(),
    streaks: _UnwiredStreakRepository(),
    budget: _UnwiredPredictionReminderRepository(),
    sender: const NoopPushSender(),
  );

  /// Backs an "absent" [SendIncompleteDayReminders]: never reached by a
  /// route test.
  static SendIncompleteDayReminders _absentSendIncompleteDayReminders() =>
      SendIncompleteDayReminders(
        reminders: _UnwiredIncompleteDayReminderRepository(),
        sender: const NoopPushSender(),
      );

  /// Builds an "absent" [RecordPushOpen] over a repository that throws if a
  /// test reaches the slice it never wired.
  static RecordPushOpen _absentRecordPushOpen() =>
      RecordPushOpen(opens: _UnwiredPushOpenRepository(), clock: _unwiredClock);

  /// Builds an "absent" [RecordScreenViews]: loud if a test reaches it
  /// without wiring it.
  static RecordScreenViews _absentRecordScreenViews() => RecordScreenViews(
    views: _UnwiredScreenViewRepository(),
    clock: _unwiredClock,
  );

  /// Builds an "absent" [RecordFrameReport]: loud if a test reaches it
  /// without wiring it.
  static RecordFrameReport _absentRecordFrameReport() => RecordFrameReport(
    reports: _UnwiredFrameReportRepository(),
    clock: _unwiredClock,
  );

  /// Builds an "absent" [AdminGetFrameStats]: loud if a test reaches it
  /// without wiring it.
  static AdminGetFrameStats _absentAdminGetFrameStats() => AdminGetFrameStats(
    reports: _UnwiredFrameReportRepository(),
    clock: _unwiredClock,
  );

  /// Builds an "absent" [AdminGetRetention]: loud if a test reaches it
  /// without wiring it.
  static AdminGetRetention _absentAdminGetRetention() => AdminGetRetention(
    reader: _UnwiredRetentionReader(),
    clock: _unwiredClock,
  );

  /// The final board behind the "absent" champion use-cases: loud if a test
  /// reaches it without wiring it.
  static MonthFinalBoard _unwiredChampionBoard() => MonthFinalBoard(
    fixtureTotalsReader: _UnwiredFixtureTotalsReader(),
    participantReader: _unwiredParticipantReader,
  );

  /// Builds an "absent" [AdminGetChampionCandidates]: loud if a test reaches
  /// it without wiring it.
  static AdminGetChampionCandidates _absentAdminGetChampionCandidates() =>
      AdminGetChampionCandidates(
        champions: _UnwiredMonthChampionRepository(),
        board: _unwiredChampionBoard(),
        clock: _unwiredClock,
      );

  /// Builds an "absent" [AdminCrownMonthChampions]: loud if a test reaches
  /// it without wiring it.
  static AdminCrownMonthChampions _absentAdminCrownMonthChampions() =>
      AdminCrownMonthChampions(
        champions: _UnwiredMonthChampionRepository(),
        board: _unwiredChampionBoard(),
        clock: _unwiredClock,
        // NKSEC03B_02: the owner seats a forced crowning asks for.
        owners: _UnwiredOwnerNotices(),
      );

  /// Builds an "absent" [AdminSetChampionPhoto]: loud if a test reaches it
  /// without wiring it.
  static AdminSetChampionPhoto _absentAdminSetChampionPhoto() =>
      AdminSetChampionPhoto(
        champions: _UnwiredMonthChampionRepository(),
        clock: _unwiredClock,
      );

  /// Builds an "absent" [ListMonthChampions]: loud if a test reaches it
  /// without wiring it.
  static ListMonthChampions _absentListMonthChampions() =>
      ListMonthChampions(champions: _UnwiredMonthChampionRepository());

  /// Builds an "absent" [AdminSetMonthPodium] (0191): loud if a test
  /// reaches it without wiring it.
  static AdminSetMonthPodium _absentAdminSetMonthPodium() =>
      AdminSetMonthPodium(
        champions: _UnwiredMonthChampionRepository(),
        podium: _UnwiredMonthPodiumRepository(),
        board: _unwiredChampionBoard(),
        clock: _unwiredClock,
      );

  /// Builds an "absent" [ListMonthPodium] (0191): it reads an empty
  /// podium, so `GET /champions` keeps working in a test root.
  static ListMonthPodium _absentListMonthPodium() =>
      ListMonthPodium(podium: _UnwiredMonthPodiumRepository());

  /// Builds an "absent" [ReadChampionPhoto]: loud if a test reaches it
  /// without wiring it.
  static ReadChampionPhoto _absentReadChampionPhoto() =>
      ReadChampionPhoto(champions: _UnwiredMonthChampionRepository());

  /// Backs an "absent" [FlushNotificationQueue]: like the reminder sweep,
  /// never reached by a route test, and loud if one ever does.
  static FlushNotificationQueue _absentFlushNotificationQueue() =>
      FlushNotificationQueue(
        queue: _UnwiredNotificationQueue(),
        sender: const NoopPushSender(),
      );

  /// Backs an "absent" [RegisterDeviceToken]: a test that reaches the
  /// device-token slice without wiring it has a wiring bug, and a silent
  /// no-op would hide it. Separate from the notification repository -- a
  /// different table (notification.device_tokens), not the aggregate.
  static final DeviceTokenRepository _unwiredDeviceTokenRepository =
      _UnwiredDeviceTokenRepository();

  static RegisterDeviceToken _absentRegisterDeviceToken() =>
      RegisterDeviceToken(deviceTokens: _unwiredDeviceTokenRepository);

  static ListMyNotifications _absentListMyNotifications() =>
      ListMyNotifications(notifications: _unwiredNotificationRepository);

  /// A single throwing announcement repository backing every "absent"
  /// announcement use-case, so a test that reaches the broadcast slice
  /// without wiring it fails loudly instead of touching a real database.
  static final AnnouncementRepository _unwiredAnnouncementRepository =
      _UnwiredAnnouncementRepository();

  static ListMyNotificationFeed _absentListMyNotificationFeed() =>
      ListMyNotificationFeed(
        list: _absentListMyNotifications(),
        announcements: _unwiredAnnouncementRepository,
        profiles: _UnwiredWeeklyLeagueProfileReader(),
      );

  static PublishAnnouncement _absentPublishAnnouncement() =>
      PublishAnnouncement(
        announcements: _unwiredAnnouncementRepository,
        create: CreateNotification(
          notifications: _unwiredNotificationRepository,
          idGenerator: _unwiredIdGenerator,
          clock: _unwiredClock,
        ),
        sender: const NoopPushSender(),
        idGenerator: _unwiredIdGenerator,
        clock: _unwiredClock,
        queue: _UnwiredNotificationQueue(),
      );

  static GetUnreadCount _absentGetUnreadCount() =>
      GetUnreadCount(notifications: _unwiredNotificationRepository);

  static MarkNotificationRead _absentMarkNotificationRead() =>
      MarkNotificationRead(
        notifications: _unwiredNotificationRepository,
        clock: _unwiredClock,
      );

  static MarkAllNotificationsRead _absentMarkAllNotificationsRead() =>
      MarkAllNotificationsRead(
        notifications: _unwiredNotificationRepository,
        clock: _unwiredClock,
      );

  /// Throwing admin repositories backing every "absent" Admin Panel use-case,
  /// so a test that reaches an unwired admin slice fails loudly instead of
  /// touching a real database. The user-sanction path (`SuspendUser`/
  /// `ReinstateUser`) and the support-read path (`ViewParticipantLedger`) both
  /// record to the audit trail, so their stand-ins share one throwing
  /// `AuditRecorder` over a throwing `_UnwiredAuditLogRepository`; the support
  /// read reuses the same throwing participant reader + ledger repository as the
  /// Ledger slice.
  static final UserAdminRepository _unwiredUserAdminRepository =
      _UnwiredUserAdminRepository();

  static final AuditLogRepository _unwiredAuditLogRepository =
      _UnwiredAuditLogRepository();

  static AuditRecorder _absentAuditRecorder() => AuditRecorder(
    auditLog: _unwiredAuditLogRepository,
    idGenerator: _unwiredIdGenerator,
    clock: _unwiredClock,
  );

  static SuspendUser _absentSuspendUser() => SuspendUser(
    users: _unwiredUserAdminRepository,
    auditRecorder: _absentAuditRecorder(),
  );

  static ReinstateUser _absentReinstateUser() => ReinstateUser(
    users: _unwiredUserAdminRepository,
    auditRecorder: _absentAuditRecorder(),
  );

  static ListUsers _absentListUsers() => ListUsers(
    users: _unwiredUserAdminRepository,
    emailAccess: const AdminEmailAccess.alwaysMasked(),
  );

  static AdminGetUserStats _absentAdminGetUserStats() =>
      AdminGetUserStats(users: _unwiredUserAdminRepository);

  static AdminRenameUser _absentAdminRenameUser() => AdminRenameUser(
    userDirectory: _UnwiredUserDirectory(),
    auditRecorder: _absentAuditRecorder(),
    owners: _UnwiredOwnerNotices(),
  );

  static AdminSetFixturesHidden _absentAdminSetFixturesHidden() =>
      AdminSetFixturesHidden(
        store: _UnwiredFixtureVisibilityStore(),
        auditRecorder: _absentAuditRecorder(),
      );

  static AdminListDuplicateNames _absentAdminListDuplicateNames() =>
      AdminListDuplicateNames(names: _UnwiredDuplicateNameReader());

  static ListAuditLog _absentListAuditLog() =>
      ListAuditLog(auditLog: _unwiredAuditLogRepository);

  static ViewParticipantLedger _absentViewParticipantLedger() =>
      ViewParticipantLedger(
        participantReader: _unwiredParticipantReader,
        ledgerRepository: _unwiredLedgerRepository,
        auditRecorder: _absentAuditRecorder(),
      );

  /// NK429: the owner's one-player export stands in for tests that
  /// never touch it; invoking it means the wiring was forgotten.
  static ExportPlayerDetails _absentExportPlayerDetails() =>
      ExportPlayerDetails(
        users: _unwiredUserAdminRepository,
        source: _unwiredPlayerExportSource,
        owners: _UnwiredOwnerNotices(),
        auditRecorder: _absentAuditRecorder(),
      );
  static AdminListRoundPredictions _absentAdminListRoundPredictions() =>
      AdminListRoundPredictions(
        competitionRepository: _unwiredCompetitionRepository,
        predictionRepository: _unwiredPredictionRepository,
        auditRecorder: _absentAuditRecorder(),
      );

  static AdminListFixturePredictions _absentAdminListFixturePredictions() =>
      AdminListFixturePredictions(
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
        fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
        auditRecorder: _absentAuditRecorder(),
        clock: _unwiredClock,
      );

  static AdminGetUserFixturePredictions
  _absentAdminGetUserFixturePredictions() => AdminGetUserFixturePredictions(
    userAdminRepository: _unwiredUserAdminRepository,
    fixturePredictionRepository: _unwiredFixturePredictionRepository,
    fixtureScheduleRepository: _unwiredFixtureScheduleRepository,
    fixtureResultRepository: _unwiredFixtureResultRepository,
    fixtureScoreRepository: _unwiredFixtureScoreRepository,
    auditRecorder: _absentAuditRecorder(),
    clock: _unwiredClock,
  );

  static ListMyFixtureScores _absentListMyFixtureScores() =>
      ListMyFixtureScores(reader: _UnwiredMyFixtureScoreReader());

  static ListMyFixturePredictions _absentListMyFixturePredictions() =>
      ListMyFixturePredictions(
        fixturePredictionRepository: _unwiredFixturePredictionRepository,
      );

  static ListMyActiveSeasons _absentListMyActiveSeasons() =>
      ListMyActiveSeasons(
        competitionRepository: _unwiredCompetitionRepository,
        clock: _unwiredClock,
      );

  /// The Postgres connection owned by a production root. Null for roots built
  /// via [CompositionRoot.forTesting], which own no infrastructure.
  final PostgresConnection? _connection;

  /// The JWKS client owned by a production root, closed on [dispose]. Null for
  /// test roots.
  final JwksClient? _jwksClient;

  /// The health use-case, ready to be invoked by routes.
  final CheckHealth checkHealth;

  /// Reports the newest published Android build, ready to be invoked by
  /// routes.
  final GetLatestBuild getLatestBuild;

  /// Sets or clears the oldest supported Android build (backs
  /// `PUT /admin/app/min-build`, migration 0113).
  final SetMinSupportedBuild setMinSupportedBuild;

  /// Sets or clears the oldest supported Google Play build (backs
  /// `PUT /admin/app/min-play-build`, migration 0206, script 253).
  final SetMinSupportedPlayBuild setMinSupportedPlayBuild;

  /// Whether a request naming no build comes from a player on a build older
  /// than the head-to-head tab, refused by `bearerAuth` while
  /// `NUKHBA_REFUSE_RETIRED_BUILDS` is on (scripts 149-150).
  final RefuseRetiredBuild refuseRetiredBuild;

  /// Logs in with email/password, exchanging credentials for a session.
  final LoginWithPassword login;

  /// Registers a new email/password account.
  final RegisterWithPassword register;

  /// Best-effort operational push after a new account is registered.
  final NotifyNewUserRegistered notifyNewUserRegistered;

  final RequestPasswordReset requestPasswordReset;
  final UpdatePassword updatePassword;

  /// Trades the code of a reset e-mail for a recovery token (backs
  /// `POST /auth/password-reset/verify`).
  final VerifyRecoveryCode verifyRecoveryCode;

  /// Signs in with a Google ID token (backs `POST /auth/google`).
  final SignInWithGoogle signInWithGoogle;

  /// Renews a session from its refresh token (backs `POST /auth/refresh`).
  final RefreshSession refreshSession;

  /// Changes the caller's own display name (backs `PATCH /me/display-name`).
  final UpdateDisplayName updateDisplayName;

  /// Records the caller's own offset from UTC (backs `POST /me/time-zone`).
  /// Notification timing only — no day boundary is derived from it.
  final UpdateTimeZoneOffset updateTimeZoneOffset;

  /// Counts the caller's run of completed match days (backs
  /// `GET /me/streak`). Derived from the event stream on every read.
  final GetMyStreak getMyStreak;

  /// The caller's accuracy, patterns and last week's recap (backs
  /// `GET /me/insights`, plan P4-4).
  final GetMyInsights getMyInsights;

  /// Reports how much of today's match day the caller has covered (backs
  /// `GET /me/daily-challenge`). Computed per request over the caller's
  /// active seasons; nothing is stored.
  final GetMyDailyChallenge getMyDailyChallenge;

  /// Reads the caller's badge wall: every catalog badge, progress and grant
  /// moment (backs `GET /me/badges`). Read-only; the evaluator grants.
  final GetMyBadges getMyBadges;

  /// Reads the caller's notification switches, defaults when never changed
  /// (backs `GET /me/notification-preferences`).
  final GetMyNotificationPreferences getMyNotificationPreferences;

  /// Stores the caller's notification switches (backs
  /// `PUT /me/notification-preferences`). The reminder sweep reads them.
  final UpdateMyNotificationPreferences updateMyNotificationPreferences;

  /// Reads the teams the caller follows (backs `GET /me/favorite-teams`).
  final GetMyFavoriteTeams getMyFavoriteTeams;

  /// Replaces the teams the caller follows, at most three (backs
  /// `PUT /me/favorite-teams`).
  final SetMyFavoriteTeams setMyFavoriteTeams;

  /// Decides which arm of a flagged experiment a user is in (P1-8).
  ///
  /// Backend-only and, as of P1-8, deliberately unreferenced: the
  /// machinery ships before the first experiment so that starting one is a
  /// flag row and a call site, not a three-layer change. Do not delete it
  /// as dead code.
  final ResolveExperimentVariant resolveExperimentVariant;

  /// Establishes the request principal from an `Authorization` header.
  final AuthenticateRequest authenticateRequest;

  /// Resolves the canonical [User] for a verified principal (backs `/me`).
  final GetCurrentUser getCurrentUser;

  /// Puts the caller into whatever contest is running, on every `/me`.
  final EnrolInOpenSeasons enrolInOpenSeasons;

  /// Sets or replaces the caller's own profile picture.
  final SetAvatar setAvatar;

  /// Removes the caller's own profile picture.
  final ClearAvatar clearAvatar;

  /// Serves a user's stored picture -- the only path image bytes travel.
  final ReadAvatar readAvatar;

  /// Creates a competition (admin-only command).
  final CreateCompetition createCompetition;

  /// Starts a season under a competition (admin-only command).
  final StartSeason startSeason;

  /// Links a fixture to an open round (admin-only command).
  final LinkFixtureToRound linkFixtureToRound;
  final RemoveFixtureFromRound removeFixtureFromRound;

  /// Enrols the calling user into a season (any authenticated user).
  final JoinCompetition joinCompetition;

  /// Reads a single competition by id (any authenticated user; the browse
  /// detail read — BLOCKER FA-1). Read-only, no side effect.
  final GetCompetition getCompetition;

  /// Reads a single round by id (any authenticated user; renders a round's
  /// status/deadline before the prediction form — BLOCKER FA-1).
  final GetRound getRound;

  /// Lists the browsable public competition catalogue (any authenticated user;
  /// the discovery read — BLOCKER FA-1). Never a points/write path.
  final ListCompetitions listCompetitions;

  /// Lists the monthly contest seasons (label `MM/YYYY`) across every
  /// competition, newest first -- the months an admin files fixtures
  /// into. Any authenticated user.
  final ListMonthlySeasons listMonthlySeasons;

  /// Lists a competition's seasons ordered by label (any authenticated user;
  /// the browse navigation step competition → season — BLOCKER FA-1 / DEFECT
  /// AD-2). The domain has no "current/active season" concept, so a multi-season
  /// competition must be browsed season-by-season. Read-only, no side effect.
  final ListCompetitionSeasons listCompetitionSeasons;

  /// Resolves the single "current" monthly season of a competition (any
  /// authenticated user; 7.7 step 4). Computed fresh from `start_at`/`end_at`
  /// against "now" -- never a stored/persisted flag. Absent for the current
  /// month is a legitimate `null`, never an error.
  final GetCurrentSeason getCurrentSeason;

  /// Lists a season's rounds in sequence order (any authenticated user; the
  /// browse navigation step competition → season → round — BLOCKER FA-1).
  final ListSeasonRounds listSeasonRounds;

  /// Lists a round's fixtures in matchday order, each enriched with its
  /// schedule identity (team names + kickoff), for the prediction-form
  /// render (any authenticated user; Session decision 2026-08-07 widened
  /// the former `ListRoundFixtures` read instead of a new endpoint). This is
  /// the Competition-context browse read, distinct from the Prediction phase's
  /// internal `PredictionRepository.listRoundFixtures`.
  final BrowseRoundFixtures browseRoundFixtures;

  /// Lists a season's fixtures in display order, each enriched with its
  /// schedule identity (team names + kickoff), for the per-fixture
  /// prediction browse read (any authenticated user; Axiom 4 Amendment — the
  /// season-scoped sibling of [browseRoundFixtures], since a fixture's
  /// prediction belongs to its season directly via `SeasonFixture`, never a
  /// round). Read-only, no side effect.
  final BrowseSeasonFixtures browseSeasonFixtures;

  /// Links a fixture to a season (admin-only command; Axiom 4 Amendment —
  /// the per-fixture sibling of [linkFixtureToRound]).
  final LinkFixtureToSeason linkFixtureToSeason;

  /// Removes a fixture from a season (admin-only command), refusing once the
  /// fixture carries any prediction or a recorded result — see
  /// [RemoveFixtureFromSeason] for why those are hard refusals.
  final RemoveFixtureFromSeason removeFixtureFromSeason;

  /// The current-month fixture feed: every public competition's current
  /// (calendar-month) season, fixtures flattened into one ordered list --
  /// the Monthly Competitions home read (project-context.md section 9).
  /// Read-only, no side effect.
  final ListCurrentMonthFixtures listCurrentMonthFixtures;

  /// Submits (or idempotently amends) the caller's prediction for a round.
  final SubmitPrediction submitPrediction;

  /// Submits (or idempotently amends) the caller's prediction for a single
  /// fixture (Axiom 4 Amendment; per-fixture sibling of [submitPrediction]).
  final SubmitFixturePrediction submitFixturePrediction;

  /// Reads the caller's own prediction for a round (any status; self-read).
  final GetMyPrediction getMyPrediction;

  /// Lists every participant's prediction for a locked round (visibility-gated).
  final ListRoundPredictions listRoundPredictions;

  /// Records the actual result of a fixture (admin-only ingestion; the Axiom-3
  /// football seam).
  final RecordFixtureResult recordFixtureResult;

  final RegisterFixtureSchedule registerFixtureSchedule;

  final CorrectFixtureSchedule correctFixtureSchedule;

  /// Scores every prediction recorded for a single fixture (Axiom 4
  /// Amendment; "ScoreFixture replaces ScoreRound" — per-fixture sibling of
  /// scoreRound, admin-only, computed and written server-side).
  final ScoreFixture scoreFixture;

  final AdminGetParticipantDisplayNames adminGetParticipantDisplayNames;

  static AdminGetParticipantDisplayNames
  _absentAdminGetParticipantDisplayNames() => AdminGetParticipantDisplayNames(
    participantReader: _unwiredParticipantReader,
  );

  /// Reads a participant's projected balance / append-only entry stream
  /// (self-read only — a caller sees only a participant they own).
  final ReadParticipantLedger readParticipantLedger;

  /// Reads a season's ranked standings — its leaderboard (a read-side projection
  /// over the append-only ledger; season-membership gated, never a points
  /// write — Axioms 1/5).
  final GetSeasonLeaderboard getSeasonLeaderboard;

  /// Reads the caller's own season-by-season record (`GET /me/seasons`) --
  /// one row per season they have played, scoped to their own user id by the
  /// use-case, never a points write.
  final ListMySeasonRecords listMySeasonRecords;

  /// Reads a season's live, "monthly" fixture leaderboard (Axiom 4
  /// Amendment; a read-side projection aggregating every already-computed
  /// per-fixture score for the season, live/partial by construction — never
  /// gated on the season being finished; season-membership gated only).
  final GetSeasonFixtureLeaderboard getSeasonFixtureLeaderboard;
  final GetFixtureScores getFixtureScores;

  /// The recorded final score of a fixture, for display beside the scores
  /// (backs the `result_*` fields of `GET .../fixtures/{id}/scores`).
  final GetFixtureResult getFixtureResult;

  /// Reads the aggregated home/away win shares displayed on fixture cards.
  final GetFixturePredictionDistribution getFixturePredictionDistribution;

  /// Everyone's predictions for one fixture, revealed only after kickoff
  /// (backs `GET /seasons/{id}/fixtures/{fixtureId}/predictions`).
  final ListFixturePredictions listFixturePredictions;

  /// The reactions every prediction for a fixture received (backs
  /// `GET /seasons/{id}/fixtures/{fixtureId}/reactions`, migration 0094).
  final ListPredictionReactions listPredictionReactions;

  /// Who reacted to the caller's own prediction for a fixture (backs
  /// `GET /seasons/{id}/fixtures/{fixtureId}/my-reactors`, migration
  /// 0094).
  final ListMyPredictionReactors listMyPredictionReactors;

  /// The players' predictions board of a day in one read: each
  /// fixture's predictions, scores, result and reactions behind the
  /// predictions' own kickoff gate (backs
  /// `GET /seasons/{id}/predictions-board`).
  final GetPredictionsBoard getPredictionsBoard;

  /// Reacts to another player's prediction (backs `PUT /seasons/{id}/
  /// fixtures/{fixtureId}/predictions/{participantId}/reaction`).
  final ReactToPrediction reactToPrediction;

  /// Takes a reaction back (backs `DELETE` of the same path).
  final RemovePredictionReaction removePredictionReaction;

  /// While a season's matches are in play: points and month place as if
  /// they ended now (backs `GET /seasons/{id}/live`).
  final GetLiveStanding getLiveStanding;

  /// Admin fixture-scores read — same shape as [getFixtureScores] but
  /// without the participant-of-season gate (added so an admin can
  /// investigate a user's complaint on any fixture regardless of the
  /// admin's own season membership).
  final AdminGetFixtureScores adminGetFixtureScores;

  /// How many players were scored on each of many fixtures, in one query
  /// (backs `GET /admin/fixture-score-counts`, batch 156).
  final AdminCountFixtureScores adminCountFixtureScores;

  /// One player's points in one month, from the fixture ledger, audited
  /// (backs `GET /admin/users/{id}/points`, batch 146b, audit C-01).
  final AdminViewPlayerPoints adminViewPlayerPoints;

  /// Adds a club to the team catalog, audited (backs `POST /admin/teams`,
  /// script 91, migration 0173).
  final AdminAddTeam adminAddTeam;

  /// Adds a league to the league catalog, audited (backs
  /// `POST /admin/leagues`, script 139, migration 0183).
  final AdminAddLeague adminAddLeague;

  /// A player writes to Nukhbaa support (backs `POST /me/support/messages`,
  /// script 165, migration 0187).
  final SendSupportMessage sendSupportMessage;

  /// The chat of the caller's head-to-head group (backs
  /// `/me/h2h-league/chat`, script 281, migration 0216).
  final H2hChat h2hChat;

  /// A page of the caller's own support chat (backs
  /// `GET /me/support/messages`, script 165).
  final GetMySupportThread getMySupportThread;

  /// The caller read support's answers (backs `POST /me/support/read`,
  /// script 165).
  final MarkMySupportRead markMySupportRead;

  /// Support's answers the caller has not read (backs
  /// `GET /me/support/unread`, script 165).
  final GetMySupportUnread getMySupportUnread;

  /// The admins' support inbox (backs
  /// `GET /admin/support/conversations`, script 165).
  final AdminGetSupportInbox adminGetSupportInbox;

  /// One support conversation for an admin (backs
  /// `GET /admin/support/conversations/{id}`, script 165).
  final AdminGetSupportConversation adminGetSupportConversation;

  /// An admin answers as "Nukhbaa support" (backs
  /// `POST /admin/support/conversations/{id}/messages`, script 165).
  final AdminReplySupport adminReplySupport;

  /// An admin read a player's messages (backs
  /// `POST /admin/support/conversations/{id}/read`, script 165).
  final AdminMarkSupportRead adminMarkSupportRead;

  /// Closes, archives or reopens a conversation (backs
  /// `PATCH /admin/support/conversations/{id}`, script 165).
  final AdminSetSupportStatus adminSetSupportStatus;

  /// Rings the other side's phone for a support message (after the
  /// support routes answer, script 165).
  final NotifySupportMessage notifySupportMessage;

  /// A player sends support a picture (backs `POST /me/support/images`,
  /// script 168, migration 0188).
  final SendSupportImage sendSupportImage;

  /// A picture of the caller's own support chat (backs
  /// `GET /me/support/messages/{id}/image`, script 168).
  final GetMySupportImage getMySupportImage;

  /// An admin answers with a picture (backs
  /// `POST /admin/support/conversations/{id}/images`, script 168).
  final AdminReplySupportImage adminReplySupportImage;

  /// A picture of one support conversation for an admin (backs
  /// `GET /admin/support/conversations/{id}/messages/{messageId}/image`).
  final AdminGetSupportImage adminGetSupportImage;

  /// Reads the platform-wide, all-time standings (the Hall of Fame) — a
  /// read-side projection over the SAME append-only ledger aggregated across
  /// every season (Axiom 5); visible to any authenticated user, unlike the
  /// season board.
  final GetHallOfFame getHallOfFame;

  /// Reads the current sporting season's standings: the monthly boards from
  /// September to August summed per user.
  final GetSportingSeasonLeaderboard getSportingSeasonLeaderboard;

  /// Creates a new private group (any authenticated user; the creator becomes
  /// the sole owner, owner membership written atomically — Groups decision #2).
  final CreateGroup createGroup;

  /// Reads a single group + its member count (member-only visibility gate, no
  /// existence oracle — Groups decision #3).
  final GetGroup getGroup;

  /// Joins a group via its shareable invite code (any authenticated user;
  /// zero-friction instant join, idempotent — Groups decision #2/#3).
  final JoinGroupByInvite joinGroupByInvite;

  /// A member invites a player found by name to a friends' league (backs
  /// `POST /groups/{id}/invitations`, migration 0097).
  final InviteToGroup inviteToGroup;

  /// The invited player accepts (joins) or declines (backs
  /// `POST /groups/invitations/{id}/accept|decline`).
  final RespondToGroupInvitation respondToGroupInvitation;

  /// The caller's own invitations (backs `GET /groups/invitations`).
  final ListMyGroupInvitations listMyGroupInvitations;

  /// Renames a group (owner-only, per-group `GroupRole` gate in the use-case —
  /// Groups decision #2).
  final RenameGroup renameGroup;

  /// Changes the system a group competes in (owner-only — Groups
  /// decision #2; sqd10, docs/handoff/group-system-change-plan.md).
  final ChangeGroupSystem changeGroupSystem;

  /// Regenerates a group's invite code, revoking the previously-shared link
  /// (owner-only — Groups decision #2/#3).
  final RegenerateInvite regenerateInvite;

  /// A member leaves a league (`DELETE /groups/{id}/members/me`, audit M-26).
  final LeaveGroup leaveGroup;

  /// The owner removes a member (`DELETE /groups/{id}/members/{userId}`).
  final RemoveGroupMember removeGroupMember;

  /// The owner deletes a league (`DELETE /groups/{id}`).
  final DeleteGroup deleteGroup;

  /// Lists a group's members (member-only visibility gate, no existence oracle —
  /// Groups decision #3).
  final ListGroupMembers listGroupMembers;

  /// Lists every group the caller belongs to ("My Groups") — an OWNERSHIP
  /// read (mirror of [readParticipantLedger]'s "only my own ledger" shape),
  /// NOT the per-group member-only gate [listGroupMembers]/[getGroup] use.
  final ListMyGroups listMyGroups;

  /// Reads a group's ranked standings for a season — the season leaderboard
  /// projection filtered to the group's membership (member-only; NO new points
  /// source, NO new ranking logic — Groups decision #4, Axiom 5).
  final GetGroupLeaderboard getGroupLeaderboard;

  /// The friends' league: a group's month board from the per-fixture
  /// scores, ranked among its members (backs
  /// `GET /groups/{id}/seasons/{seasonId}/month-board`).
  final GetGroupMonthBoard getGroupMonthBoard;

  /// Records (or idempotently changes) a member's emoji reaction to a
  /// round-result within a group (any authenticated user, member-gated;
  /// Tier-3 — a failure never blocks a Tier-1 core operation — Social
  /// decisions #1/#2/#4).
  final ReactToRound reactToRound;

  /// Removes the caller's own reaction to a round-result within a group
  /// (member-gated, idempotent — Social decision #2).
  final RemoveReaction removeReaction;

  /// Lists a round-result's reactions within a group (member-gated read —
  /// Social decision #3).
  final ListRoundReactions listRoundReactions;

  /// Posts a scored fixture to the append-only Ledger (Axiom 4 Amendment;
  /// admin-only, enforced inside the use-case — the per-fixture sibling of
  /// postRoundToLedger).
  final PostFixtureToLedger postFixtureToLedger;

  /// Reacts (or changes a reaction) to a fixture-result within a group
  /// (member-gated — Axiom 4 Amendment; the per-fixture sibling of
  /// [reactToRound]).
  final ReactToFixture reactToFixture;

  /// Removes the caller's own reaction to a fixture-result within a group
  /// (member-gated, idempotent — Axiom 4 Amendment; the per-fixture sibling
  /// of [removeReaction]).
  final RemoveFixtureReaction removeFixtureReaction;

  /// Lists a fixture-result's reactions within a group (member-gated read —
  /// Axiom 4 Amendment; the per-fixture sibling of [listRoundReactions]).
  final ListFixtureReactions listFixtureReactions;

  /// Finds players to invite to a friends' league by name (backs
  /// `GET /groups/invitees`).
  final SearchGroupInvitees searchGroupInvitees;

  /// Reads a group's activity feed — a pure read projection over already-
  /// ratified data (member-gated; NO table, NEVER a source of truth — Social
  /// decision #2).
  final GetGroupActivityFeed getGroupActivityFeed;

  /// Lists the caller's OWN notifications, newest-first (recipient-only —
  /// Notifications decision #4; no membership check). The recipient is bound
  /// from the verified token, never a body/path.
  final ListMyNotifications listMyNotifications;

  /// The same inbox read as [listMyNotifications], with any admin-announcement
  /// text already resolved so the client renders a readable row rather than a
  /// bare kind token. This is what `GET /notifications` serves.
  final ListMyNotificationFeed listMyNotificationFeed;

  /// Publishes one admin instruction to every active user (admin-only; the
  /// audience is resolved server-side, never from the request body).
  final PublishAnnouncement publishAnnouncement;

  /// An admin's announcement: an owner seat's published at once, anyone
  /// else's held for review (`POST /admin/announcements`, script 290,
  /// migration 0220). Null in tests that do not provide one.
  // NK290_11
  final SubmitAnnouncement? submitAnnouncement;

  /// The owners' review of the held announcements (`/owner/announcements`,
  /// script 290). Null in tests that do not provide one.
  final OwnerAnnouncementReview? ownerAnnouncementReview;

  /// Reads the caller's OWN unread-notification count (recipient-only badge
  /// count — Notifications decision #4).
  final GetUnreadCount getUnreadCount;

  /// Marks the caller's OWN notification read (recipient-only, idempotent; a
  /// foreign/unknown id is refused identically as `notification.not_found` with
  /// no existence oracle — Notifications decision #4). The one client-safe
  /// Tier-3 mutation.
  final MarkNotificationRead markNotificationRead;

  /// Marks every one of the caller's OWN unread notifications read: the
  /// inbox was opened (backs `POST /notifications/read_all`).
  final MarkAllNotificationsRead markAllNotificationsRead;

  /// Reminds everyone who has not predicted, three hours before the day's
  /// first kickoff. Driven by the scheduler, never by a request.
  final SendPredictionReminders sendPredictionReminders;

  /// Pushes the followers of a team whose match starts soon and who have
  /// not predicted it (plan P3-4a). Driven by the scheduler.
  final SendPreMatchReminders sendPreMatchReminders;

  /// Warns a player whose run breaks at the next kickoff (plan P3-4b).
  /// Driven by the scheduler.
  final SendStreakSavers sendStreakSavers;

  /// Tells a player who predicted part of today's matches how many are
  /// still open (batch 117). Driven by the scheduler.
  final SendIncompleteDayReminders sendIncompleteDayReminders;

  /// Records a tap on a push (backs `POST /me/push-opened`, plan P3-8).
  final RecordPushOpen recordPushOpen;

  /// Keeps which screens a player opened (backs `POST /me/screen-views`,
  /// migration 0093).
  final RecordScreenViews recordScreenViews;

  /// Keeps one app session's frame counts (backs `POST /me/frame-report`,
  /// migration 0070).
  final RecordFrameReport recordFrameReport;

  /// Frame smoothness across every device, for the admin dashboard (backs
  /// `GET /admin/frame-stats`, migration 0070).
  final AdminGetFrameStats adminGetFrameStats;

  /// Do players come back: play per week and players by the week of their
  /// first active day (backs `GET /admin/retention`, migration 0069).
  final AdminGetRetention adminGetRetention;

  /// The crowning preview of a month (backs `GET /admin/champions/{id}`,
  /// migration 0077).
  final AdminGetChampionCandidates adminGetChampionCandidates;

  /// Crowns a month's champion(s) (backs `POST /admin/champions/{id}`).
  final AdminCrownMonthChampions adminCrownMonthChampions;

  /// A champion's celebration picture (backs
  /// `POST /admin/champions/{id}/photos/{userId}`).
  final AdminSetChampionPhoto adminSetChampionPhoto;

  /// Every crowned champion (backs `GET /champions`).
  final ListMonthChampions listMonthChampions;

  /// Fixes a crowned month's podium, its second and third places (0191;
  /// backs `POST /admin/champions/{id}/podium`).
  final AdminSetMonthPodium adminSetMonthPodium;

  /// Every crowned month's podium (0191; read by `GET /champions`).
  final ListMonthPodium listMonthPodium;

  /// A champion's picture bytes (backs
  /// `GET /champions/{id}/photos/{userId}`).
  final ReadChampionPhoto readChampionPhoto;

  /// Delivers the pushes deferred out of quiet hours once their time has
  /// come (P3-2). Driven by the scheduler, never by a request.
  final FlushNotificationQueue flushNotificationQueue;

  /// Creates the next monthly contest a week before it starts. Driven by
  /// the scheduler, never by a request.
  final EnsureUpcomingMonthlySeasons ensureUpcomingMonthlySeasons;

  /// Freezes each finished Riyadh match day for the streak calendar. Driven
  /// by the scheduler, never by a request.
  final SettleMatchDays settleMatchDays;

  /// Reads the caller's head-to-head month: table, rounds, zones (backs
  /// `GET /me/h2h-league`, migration 0100).
  final GetMyH2hLeague getMyH2hLeague;

  /// The caller's head-to-head month for the screen: the group reading
  /// with each round's phase, first kickoff and shown result, and the days
  /// left (backs `GET /me/h2h-league`).
  final GetMyH2hMonth getMyH2hMonth;

  /// The tables of the four elite groups, readable by every player (backs
  /// `GET /me/h2h-league/elite`).
  final GetH2hEliteTables getH2hEliteTables;

  /// The caller's Elite Cup: qualified or not, the path, the stages with
  /// their day, pairs and results, and the title (backs `GET /me/h2h-cup`).
  final GetMyH2hCup getMyH2hCup;

  /// The whole Elite Cup of a month for the owners' page (backs
  /// `GET /owner/h2h-cup`, script 304).
  final GetOwnerH2hCup getOwnerH2hCup;

  /// The whole Elite Cup of the month for any player or admin, a pick of
  /// another player only once its fixture has kicked off (backs
  /// `GET /me/h2h-cup/board`, script 312). Wired with the masking reader
  /// port alone: the owners' unmasked port is never injected here.
  final GetH2hCupBoard getH2hCupBoard;

  /// The whole Elite Cup of a month with every player's picks, nothing
  /// withheld, for the owners alone (backs `GET /owner/h2h-cup/picks`,
  /// script 313). Wired with the unmasked reader port, which no other
  /// use-case receives.
  final GetOwnerH2hCupPicks getOwnerH2hCupPicks;

  /// One head-to-head round of the caller in detail; the opponent's picks
  /// only on fixtures that kicked off by the server clock (backs
  /// `GET /me/h2h-league/rounds/{n}`).
  final GetMyH2hRound getMyH2hRound;

  /// Every match of one round in the caller's head-to-head group (backs
  /// `GET /me/h2h-league/rounds/{n}/matches`).
  final GetMyH2hGroupRound getMyH2hGroupRound;

  /// Lists a month's head-to-head rounds and the days that may be
  /// approved next (backs `GET /admin/h2h/rounds`). Admin only.
  final ListH2hRounds listH2hRounds;

  /// Approves a day as the next head-to-head round (backs
  /// `POST /admin/h2h/rounds`). Admin only.
  final ApproveH2hRound approveH2hRound;

  /// Withdraws the last head-to-head round before it starts (backs
  /// `DELETE /admin/h2h/rounds/{id}`). Admin only.
  final WithdrawH2hRound withdrawH2hRound;

  /// Draws the hidden pilot month (backs `POST /admin/h2h/pilot`).
  /// Admin only.
  final StartH2hPilot startH2hPilot;

  /// Approves due regular days and locks started head-to-head rounds.
  /// Driven by the scheduler, never by a request.
  final RunH2hRounds runH2hRounds;

  /// Judges each finished head-to-head month into the event stream.
  /// Driven by the scheduler, never by a request.
  final CloseH2hMonth closeH2hMonth;

  /// Draws each head-to-head month once it opens. Driven by the
  /// scheduler, never by a request.
  final DrawH2hMonth drawH2hMonth;

  /// The admin's desk over the head-to-head league: every group of a
  /// month, a round of one group, one player's month, and the controls
  /// (settings, excluded days, late seats, report, log, a manual run of
  /// the jobs). Backs `/admin/h2h/groups`, `/players`, `/controls`,
  /// `/settings`, `/exclusions`, `/seats`, `/report` and `/jobs`. Admin
  /// only.
  final H2hAdminDesk h2hAdminDesk;

  /// Relegation for absence (NK183, migration 0189): the warning after a
  /// second consecutive absence and the seat swaps an hour before the next
  /// round. Driven by the scheduler, never by a request. The swaps are off
  /// when the host sets `NUKHBA_H2H_ABSENCE_RELEGATION=off` (warnings
  /// still go out).
  final RunH2hAbsence runH2hAbsence;

  /// The Elite Cup (NK185, migration 0190): the qualifiers once the 19
  /// rounds are judged, the stages on the next qualifying days, the
  /// decisions and the titles. Driven by the scheduler, never by a request.
  /// Off when the host sets `NUKHBA_H2H_CUP=off`.
  ///
  /// From December 2026 a league that has not played its 19 rounds by its
  /// month's end goes on into the next month before its cup (NK279,
  /// migration 0215); `NUKHBA_H2H_CYCLE_OVERRUN=off` makes every day a round
  /// of its own month and judges every month at its end again.
  final RunH2hCup runH2hCup;

  /// New players (NK277, migration 0213; NK388, migration 0229): a player
  /// joins at his first real prediction a group that plays, from the next
  /// round not started, and a player back from absence the same way.
  /// December 2026 on; driven by the scheduler. Off when the host sets
  /// `NUKHBA_H2H_NEWCOMERS=off`.
  final SeatH2hNewcomers seatH2hNewcomers;

  /// The admin's desk for relegation for absence: the watch list, the next
  /// substitutes, the swaps, a relegation by hand and a round excused.
  /// Backs `/admin/h2h/absence`, `/admin/h2h/relegations` and
  /// `/admin/h2h/excusals`. Admin only.
  final AdminH2hAbsence h2hAbsenceDesk;

  /// NK388: the group of the absent and the registered who never predicted,
  /// a count and a list that plays no round. Backs
  /// `GET /admin/h2h/inactive`. Admin only.
  final ListH2hInactive listH2hInactive;

  /// Adds groups to the head-to-head month open now: the players
  /// waiting for a seat, most days of predictions first, twenty to a
  /// group (backs `POST /admin/h2h/extra-groups`). Admin only.
  final AddH2hGroups addH2hGroups;

  /// Awards each catalog badge a player has earned and not yet been given.
  /// Driven by the scheduler, never by a request.
  final EvaluateBadges evaluateBadges;

  /// Automatic fixtures/results mode (`NUKHBA_PROVIDER_SYNC`); `off` when
  /// no provider key is configured.
  final ProviderSyncMode providerSyncMode;

  /// Adds the provider's selected fixtures; null while the sync is off.
  final SyncProviderFixtures? syncProviderFixtures;

  /// Records the provider's results; null while the sync is off.
  final SyncProviderResults? syncProviderResults;

  /// Running scores for the fixtures feed (display only); null in tests
  /// that do not provide one.
  final LiveScoreBoard? liveScoreBoard;

  /// Refreshes [liveScoreBoard]; null while the sync is off.
  final RefreshLiveScores? refreshLiveScores;

  /// Lets an admin correct a running score the provider has wrong (a goal
  /// ruled out by VAR the feed still counts); null in tests that do not
  /// provide one.
  final AdminCorrectLiveScore? correctLiveScore;

  /// The matches the results sync left for an admin; null in tests that do not
  /// provide one.
  final ListResultExceptions? listResultExceptions;

  /// Reads the story of each finished match from Highlightly (script 118);
  /// null while the provider sync is off or Highlightly has no key.
  final SyncMatchDetails? syncMatchDetails;

  /// The match details page's read (`GET /fixtures/{id}/details`); null in
  /// tests that do not provide one.
  final GetMatchDetails? getMatchDetails;

  /// Finishes the scoring of recorded results whose scoring failed after
  /// the result was written (migration 0080); null in tests that do not
  /// provide one.
  final RescoreUnscoredResults? rescoreUnscoredResults;

  /// Keeps one occurrence of an error in the error log (migration 0087):
  /// every 5xx the server answers and every scheduled job that fails. Null
  /// in tests that do not provide one, so nothing is recorded there.
  final RecordError? recordError;

  /// Records the phone an account opens the app on (`GET /me`, migration
  /// 0197, script 200). Null in tests that do not provide one.
  final RecordDeviceSighting? recordDeviceSighting;

  /// The phones more than one account was seen on
  /// (`GET /admin/shared-devices`, script 200), admin-only. Null in tests
  /// that do not provide one.
  final AdminListSharedDevices? adminListSharedDevices;

  /// The players who joined recently (`GET /admin/new-players`, script
  /// 202), admin-only. Null in tests that do not provide one.
  final AdminListNewPlayers? adminListNewPlayers;

  /// The accounts the owner admin hid from every board
  /// (`/owner/hidden-accounts`, script 258, migration 0207), the owner
  /// admin alone. Null in tests that do not provide one.
  final OwnerHiddenAccounts? ownerHiddenAccounts;

  /// The owner's reserves of the head-to-head league
  /// (`/owner/h2h-reserves`). Null in tests that do not provide one.
  final OwnerH2hReserves? ownerH2hReserves;

  /// The owner's added league points (`/owner/h2h-points`). Null in tests
  /// that do not provide one.
  final OwnerH2hPoints? ownerH2hPoints;

  /// The owner admin's reset of a lost password: a temporary one, set
  /// from the app (`POST /owner/password-resets/{id}`, script 439). Null
  /// without NUKHBA_SUPABASE_SERVICE_KEY and in tests that do not provide
  /// one.
  final OwnerResetPassword? ownerResetPassword;

  /// Support reads one player's predictions of the matches not yet started,
  /// from his conversation, with a reason; audited, and the player is told
  /// (`POST /admin/support/conversations/{id}/predictions`, script 261,
  /// migration 0208). Admin only. Null in tests that do not provide one.
  final SupportPeekPredictions? supportPeekPredictions;

  /// One person's accounts, linked by the owner admin alone: the main and
  /// the second count, the others are hidden (`/owner/person-links`,
  /// script 263, migration 0209). Null in tests that do not provide one.
  final OwnerPersonLinks? ownerPersonLinks;

  /// The owners' hand on the admins (`/owner/admins`, script 294,
  /// migration 0223). Null in tests that do not provide one.
  // NK294_07
  final OwnerAdmins? ownerAdmins;

  /// The club crests the app may show (`GET /crests`, script 265,
  /// migration 0210), any signed-in user. Null in tests that do not
  /// provide one.
  final GetCrestManifest? getCrestManifest;

  /// The club crests, managed by an owner seat alone (`/owner/crests`,
  /// script 265, moved by script 287). Null in tests that do not provide
  /// one.
  final OwnerCrests? ownerCrests;

  /// A team's crest uploaded by an owner seat alone (script 397b, wired by
  /// 399a; its route comes with 399b). Null in tests that do not provide
  /// one.
  final UploadTeamCrest? uploadTeamCrest;

  /// The app's mode in the owners' hands (`/owner/mode`, script 292,
  /// migration 0222). Null in tests that do not provide one.
  // NK292_08
  final OwnerAppMode? ownerAppMode;

  /// The app's mode as the root middleware reads it before every request,
  /// ten seconds at most (`maintenanceGate`, script 292). Null in tests:
  /// nothing is refused.
  final AppModeCache? appModeCache;

  /// The owner seats, for the `/owner` gate (script 287, migration 0217):
  /// anyone else gets the answer of a path with no route. Null in tests
  /// that do not provide one, and then nobody passes the gate.
  // NK287_05
  final OwnerNotices? ownerNotices;

  /// Whether an admin may read another account's e-mail in full: the
  /// owner seats only, everyone else gets it masked (R4, decision d5).
  /// [forTesting] masks for everyone unless a test wires the seats.
  // NKSEC06B_03
  final AdminEmailAccess adminEmailAccess;

  /// The owner's accounts hidden from the other admins' lists (NK453).
  final ConcealOwnerAccounts concealOwnerAccounts;

  /// The owners' own audit log (script 287, migration 0219): every change
  /// made under `/owner`, apart from the admins' log. Null in tests that do
  /// not provide one.
  final OwnerAuditLog? ownerAuditLog;

  // NK300_09
  /// Every change an admin made, kept for the owners (script 300,
  /// migration 0224). Null in tests that do not provide one.
  final AdminActivityLog? adminActivityLog;

  /// The owners' read of it (`/owner/admin-activity`, script 300). Null in
  /// tests that do not provide one.
  final OwnerAdminActivity? ownerAdminActivity;

  // NK343_01
  /// The owners' read of their own actions, the port behind
  /// `/owner/audit` (script 343, plan 339 to 348). Null in tests that do
  /// not provide one.
  final OwnerAuditReader? ownerAuditReader;

  /// The use-case behind `GET /owner/audit`: what the owner seats did, on
  /// the owner page and inside the admins' tools. Null in tests that do not
  /// provide one, and then the route answers `503`.
  final ListOwnerAudit? listOwnerAudit;

  /// The owners' switches and their hands on them (`/owner/switches`,
  /// script 289, migration 0218): first the month's crowning. Null in tests
  /// that do not provide one.
  // NK289_07
  final OwnerSwitchBoard? ownerSwitchBoard;

  /// The owners' switches, read on every request by the writes they stop:
  /// the predictions and the chat (script 291, migration 0221). Null in
  /// tests that do not provide them, and then nothing is stopped.
  // NK291_05
  final OwnerSwitches? ownerSwitches;

  /// Crowns each month by itself once its last match is over (script 204,
  /// migration 0199); null in tests that do not provide one.
  final AutoCrownMonths? autoCrownMonths;

  /// Moves the friend duel rooms to their final and their champion
  /// (migrations 0235, 0236, 0240); null in tests that do not provide one.
  final AdvanceFriendDuels? advanceFriendDuels;

  /// A group member's list of friend duel rooms (migration 0235, fdl17a);
  /// null in tests that do not provide one.
  final ListFriendDuels? listFriendDuels;

  /// Opens a friend duel room (fdl17a); null in tests that do not provide one.
  final CreateFriendDuel? createFriendDuel;

  /// A friend duel room's page (fdl17a); null in tests that do not provide one.
  final GetFriendDuel? getFriendDuel;

  /// One round of a friend duel room with its picks (fdl26b3c); null in
  /// tests that do not provide one.
  final GetFriendDuelRound? getFriendDuelRound;

  /// The knockout ties of a team room (tlg07b); null in tests that do not
  /// provide one.
  final GetFriendDuelTies? getFriendDuelTies;

  /// How even the teams of a team room are (tlg10e1); null in tests that do
  /// not provide one.
  final GetFriendDuelBalance? getFriendDuelBalance;

  /// The organizer moves a player to another team (tlg10e3); null in tests
  /// that do not provide one.
  final MoveFriendDuelTeamPlayer? moveFriendDuelTeamPlayer;

  /// The organizer has the players distributed (tlg10e3); null in tests that
  /// do not provide one.
  final DistributeFriendDuelTeams? distributeFriendDuelTeams;

  /// The organizer starts a full team room (tlg10e4); null in tests that do
  /// not provide one.
  final StartFriendDuelTeamRoom? startFriendDuelTeamRoom;

  /// Takes a seat in a friend duel room, and tells the owner when the last
  /// seat fills (fdl17a); null in tests that do not provide one.
  final JoinFriendDuel? joinFriendDuel;

  /// Gives a seat in a friend duel room back (fdl17a); null in tests that do
  /// not provide one.
  final LeaveFriendDuel? leaveFriendDuel;

  /// Cancels a friend duel room before the owner approves it (fdl17a); null in
  /// tests that do not provide one.
  final CancelFriendDuel? cancelFriendDuel;

  /// Names the creator and the champion of the rooms a route lists (fdl17a);
  /// null in tests that do not provide one.
  final WeeklyLeagueProfileReader? friendDuelProfiles;

  /// The owner's list of every friend duel room of every group (fdl20a); null
  /// in tests that do not provide one.
  final ListAllFriendDuels? listAllFriendDuels;

  /// The owner approves or rejects a full friend duel room (fdl20a); null in
  /// tests that do not provide one.
  final ReviewFriendDuel? reviewFriendDuel;

  /// The owner suspends, resumes or deletes a friend duel room (fdl21a); null
  /// in tests that do not provide one.
  final ModerateFriendDuel? moderateFriendDuel;

  // NKtmd09c1
  /// A member of the group opens and leads a team of a team room (tmd09c1);
  /// null in tests that do not provide one.
  final OpenFriendDuelTeam? openFriendDuelTeam;

  /// The leader of a team adds a member of the group to it (tmd09c1); null in
  /// tests that do not provide one.
  final AddFriendDuelTeamMember? addFriendDuelTeamMember;

  /// The leader takes a player out of the team, or the player leaves it
  /// (tmd09c1); null in tests that do not provide one.
  final RemoveFriendDuelTeamMember? removeFriendDuelTeamMember;

  /// Crowns each week by itself once its last match is over (script 416,
  /// migration 0231); null in tests that do not provide one.
  final AutoCrownWeeks? autoCrownWeeks;

  /// The owners' page of the weekly contest (`/owner/weeks`, script 417c):
  /// the latest weeks, one week, the owner's crowning of a week and its
  /// celebration picture. Null in tests that do not provide one.
  // NK417c_06
  final OwnerWeeks? ownerWeeks;

  /// The champions of the weeks as the players read them (`GET /weeks`,
  /// script 418c1). Null in tests that do not provide one.
  // NK418c1_01
  final ListWeekChampions? listWeekChampions;

  /// The podium of those weeks, the decoration beside the champions. Null in
  /// tests that do not provide one.
  final ListWeekPodium? listWeekPodium;

  /// A week's board as the players read it (`GET /weeks/{week}`). Null in
  /// tests that do not provide one.
  final GetWeekBoard? getWeekBoard;

  /// A group's week board, the week board narrowed to its members
  /// (`GET /groups/{id}/week-board/{week}`, sqd06). Null in tests that do not
  /// provide one.
  final GetGroupWeekBoard? getGroupWeekBoard;

  /// The duels of one written day of a `duels` group
  /// (`GET /groups/{id}/duels-day/{day}`, sqd08e); null in tests
  /// that do not provide one.
  final GetGroupDuelDay? getGroupDuelDay;

  /// The standings of one cycle of a `duels` group
  /// (`GET /groups/{id}/duels-standings`, sqd08e); null in tests
  /// that do not provide one.
  final GetGroupDuelStandings? getGroupDuelStandings;

  /// Settles the ready days of every `duels` group once per run
  /// (sqd08e, the scheduler `group_duel_scheduler.dart`); null in
  /// tests that do not provide one.
  final Future<Result<GroupDuelSettleRun>> Function({required DateTime now})?
  settleGroupDuels;

  /// The celebration picture of a player crowned or placed in a week, as
  /// bytes (`GET /weeks/{week}/photos/{user}`, script 418c2). Null in tests
  /// that do not provide one.
  // NK418c2_04
  final ReadWeekChampionPhoto? readWeekChampionPhoto;

  /// Sets the prize a month will be crowned with
  /// (`PUT /admin/champions/{id}/prize`, script 204), admin-only. Null in
  /// tests that do not provide one.
  final AdminSetMonthPrize? adminSetMonthPrize;

  /// The champions of the Elite Cup and their pictures (`/cup-champions`,
  /// `/admin/cup-champions`, script 240). Null in tests that do not provide
  /// one.
  final CupChampions? cupChampions;

  /// Support writes first to a player
  /// (`POST /admin/support/players/{id}/messages`, script 202), admin-only.
  /// Null in tests that do not provide one.
  final AdminMessagePlayer? adminMessagePlayer;

  /// Drops the read caches when a write made outside this server (the
  /// SQL Editor) moved the cache epoch (migration 0194). Null in test
  /// roots, where nothing is held for hours.
  final CacheEpochWatcher? cacheEpochWatcher;

  /// Moves up to 20 support pictures from the database to Storage
  /// (script 199). Null without NUKHBA_SUPABASE_SERVICE_KEY and in
  /// test roots: the pictures then stay where they are.
  final Future<Result<int>> Function()? moveSupportImages;

  /// The error log, for owner seat holders (backs `/admin/errors`, migrations
  /// 0087 and 0088); null in tests that do not provide one.
  final AdminErrorLog? adminErrorLog;

  /// The error log by release and by file (backs `/admin/error-releases`,
  /// migration 0087); null in tests that do not provide one.
  final AdminErrorReleases? adminErrorReleases;

  /// Registers the caller's OWN device token for push delivery. Self-only:
  /// the owner is bound from the verified principal, never a body field.
  final RegisterDeviceToken registerDeviceToken;

  /// Deletes the caller's own account (backs `DELETE /me/account`,
  /// migration 0178, audit M-05); null in tests that do not provide one.
  final DeleteMyAccount? deleteMyAccount;

  /// Suspends a user — the reversible admin sanction (admin-only, gated inside
  /// the use-case; a mandatory reason feeds the immutable audit record — Admin
  /// Panel decisions OPEN-A #1 / OPEN-B). The genuinely-new domain capability of
  /// the phase.
  final SuspendUser suspendUser;

  /// Reinstates a suspended user — the mirror of [suspendUser] (admin-only,
  /// mandatory reason, audited — decision OPEN-A #1).
  final ReinstateUser reinstateUser;

  /// Browses platform users by an optional email-contains search — the admin
  /// find-a-user flow feeding [suspendUser]/[reinstateUser] (admin-only).
  final ListUsers listUsers;

  /// The platform-wide user counts (`GET /admin/user-stats`) — a real
  /// aggregate over EVERY row, never [listUsers]'s bounded browse page.
  final AdminGetUserStats adminGetUserStats;

  /// Renames a player (`POST /admin/users/{id}/display-name`): admin-only,
  /// mandatory reason, audited; a name another player holds is refused.
  final AdminRenameUser adminRenameUser;

  /// Hides fixtures from the players or shows them again
  /// (`POST /admin/fixture-visibility`, migration 0098): admin-only,
  /// audited per fixture; nothing is deleted.
  final AdminSetFixturesHidden adminSetFixturesHidden;

  /// A fixture and the other copies of its match
  /// (`GET /admin/fixtures/{id}/copies`, migration 0176, script 95).
  final AdminListFixtureCopies adminListFixtureCopies;

  /// Merges a copy of a match into the copy kept, or previews it
  /// (`POST /admin/fixtures/{id}/merge`, migration 0176, script 95).
  final AdminMergeFixtureCopies adminMergeFixtureCopies;

  /// The display names more than one account carries
  /// (`GET /admin/duplicate-names`), admin-only.
  final AdminListDuplicateNames adminListDuplicateNames;

  /// Reads the append-only admin audit trail, newest-first (admin-only — the
  /// trail is itself a privileged surface; decision OPEN-B).
  final ListAuditLog listAuditLog;

  /// The narrow cross-user read-for-support: an admin reads a SINGLE
  /// participant's ledger by explicit id, the read itself audited (admin-only;
  /// never a bulk/export view — decision OPEN-A #3).
  final ViewParticipantLedger viewParticipantLedger;

  /// The owner's one-player export (NK429); never the mobile route's
  /// own caller, the owner seat alone.
  final ExportPlayerDetails exportPlayerDetails;

  /// The Arabic fonts of the export's PDF (NK429); empty disables the
  /// PDF (Excel always works).
  final PlayerExportFonts exportFonts;

  /// The admin round-report bulk read: every participant's raw prediction for
  /// one scored round, itself audited (admin-only — mirrors
  /// [viewParticipantLedger]'s no-silent-exemption rule).
  final AdminListRoundPredictions adminListRoundPredictions;

  /// The admin fixture-report bulk read: every participant's raw prediction
  /// for one fixture, itself audited (admin-only — mirrors
  /// [adminListRoundPredictions], but carries no fixture-status gate).
  final AdminListFixturePredictions adminListFixturePredictions;

  /// Reads the prediction history of exactly one selected platform user,
  /// itself audited and scoped by user id.
  final AdminGetUserFixturePredictions adminGetUserFixturePredictions;

  /// Lists the caller's own aggregated fixture-prediction history — every
  /// per-fixture prediction they have ever submitted, across every fixture
  /// and season, newest first. Always the caller's own forecasts; no
  /// season-membership gate.
  final ListMyFixturePredictions listMyFixturePredictions;

  /// The caller's own grade, points and final score for every prediction
  /// that has a score or a recorded result, in one read (backs
  /// `GET /me/fixture-scores`, script 75).
  final ListMyFixtureScores listMyFixtureScores;

  /// Lists every season [principal] is an active participant in right now
  /// (participant-scoped analogue of [listMyFixturePredictions]; the client
  /// fans out per season to [browseSeasonFixtures]).
  final ListMyActiveSeasons listMyActiveSeasons;

  /// Lists the Football Data team catalog (backs `GET /teams`), so a client
  /// can resolve a fixture's team ids into a display name + crest without
  /// hardcoding either client-side. Any authenticated user.
  final ListTeams listTeams;

  /// Lists the Football Data league catalog (backs `GET /leagues`).
  final ListLeagues listLeagues;

  /// Builds the graph from process environment, failing fast on misconfig.
  static Future<CompositionRoot> bootstrap(Map<String, String> env) async {
    final config = _require(PostgresConfig.fromEnv(env), 'Postgres config');
    final authConfig = _require(
      AuthConfig.fromEnv(env),
      'Supabase auth config',
    );

    final connectionResult = await PostgresConnection.open(config);
    final connection = switch (connectionResult) {
      Ok<PostgresConnection>(:final value) => value,
      Err<PostgresConnection>(:final error) => throw StateError(
        'Cannot start: $error',
      ),
    };

    // Health slice.
    final checkHealth = CheckHealth(PostgresHealthRepository(connection));

    // Platform update-check slice: reads the newest published Android build
    // from GitHub Releases, with the oldest build still supported (0113).
    // Public/unauthenticated, like health. One GitHub reader, so the admin's
    // "make the newest the minimum" sees the release the players see.
    // NUKHBA_GITHUB_TOKEN, optional, lifts GitHub's 60 calls an hour.
    // Each APK's address moves to the web mirror (nukhbaa.app/apk/) once
    // the mirror serves it: GitHub's download host is slow in Yemen
    // (script 144). NUKHBA_APK_MIRROR=off keeps GitHub's addresses.
    final buildInfo = MirroredBuildInfoRepository(
      GithubBuildInfoRepository(
        http.Client(),
        token: env['NUKHBA_GITHUB_TOKEN'],
      ),
      http.Client(),
      base: MirroredBuildInfoRepository.baseFrom(env),
    );
    // One cached store for the update check and the admin's button (script
    // 148): the update check is asked on every launch and return.
    final appUpdatePolicy = CachedAppUpdatePolicyStore(
      PostgresAppUpdatePolicyStore(connection),
    );
    // The Google Play build's own minimum (script 253, migration 0206),
    // held the same way: the APK's is the newest APK, a number the Play
    // bundle never carries.
    final playPolicyStore = PostgresPlayUpdatePolicyStore(connection);
    final playUpdatePolicy = CachedAppUpdatePolicyStore(playPolicyStore);
    final getLatestBuild = GetLatestBuild(
      buildInfo,
      policy: appUpdatePolicy,
      playPolicy: playUpdatePolicy,
    );
    final setMinSupportedBuild = SetMinSupportedBuild(
      policy: appUpdatePolicy,
      builds: buildInfo,
    );
    // The owner's change of that minimum (migration 0234, sec02): written
    // and recorded in one transaction, then held in the cache the update
    // gate reads, so the gate follows the change at once.
    final playMinBuildChanges = CacheRefreshingPlayMinBuildChanges(
      playPolicyStore,
      playUpdatePolicy,
    );

    // Identity slice: JWKS-backed ES256 verifier (+ HS256 legacy fallback) and
    // the Postgres-backed canonical user directory.
    final jwksClient = JwksClient(authConfig.jwksUri);
    const jwksWarmupAttempts = 3;
    Result<void>? jwksWarmResult;
    for (var attempt = 1; attempt <= jwksWarmupAttempts; attempt++) {
      jwksWarmResult = await jwksClient.warmUp();
      if (jwksWarmResult is Ok<void>) break;
      if (attempt < jwksWarmupAttempts) {
        await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
    if (jwksWarmResult is Err<void>) {
      throw StateError(
        'Cannot start: failed to warm JWKS cache after '
        '$jwksWarmupAttempts attempts: ${jwksWarmResult.error}',
      );
    }
    final verifier = CachedTokenVerifier(
      SupabaseJwtVerifier(authConfig, jwksClient),
    );
    // Script 192: every cache below is held until written -- each row is
    // read once and read again only when this server writes it (or after
    // this bound, for an edit made outside the server, the SQL Editor). A
    // restart of the server drops them all.
    const holdUntilWritten = Duration(hours: 6);

    // The players' names on every board, held until a rename (script 192):
    // the directory below is how every rename and deletion is written.
    final participantReader = CachedParticipantReader(
      PostgresParticipantReader(connection),
      ttl: holdUntilWritten,
    );
    final directory = CachedUserDirectory(
      PostgresUserDirectory(connection),
      onNameChanged: participantReader.forgetNames,
    );

    // Identity slice (continued): email/password auth proxy, backed by
    // the existing SupabaseAuthClient adapted to the AuthGateway port.
    final authGateway = SupabaseAuthGateway(
      SupabaseAuthClient(config: authConfig, httpClient: http.Client()),
    );
    final login = LoginWithPassword(authGateway);
    final register = RegisterWithPassword(authGateway);
    final requestPasswordReset = RequestPasswordReset(authGateway);
    final updatePassword = UpdatePassword(authGateway);
    final verifyRecoveryCode = VerifyRecoveryCode(authGateway);
    final signInWithGoogle = SignInWithGoogle(authGateway);
    final refreshSession = RefreshSession(authGateway);

    // NK439_02: the owner's reset of a lost password needs the project's
    // secret key; without it the route answers 503.
    final SupabaseAdminPasswordSetter? passwordSetter =
        SupabaseAdminPasswordSetter.fromEnv(env, http.Client());

    // Competition slice: the Postgres-backed repository, the configured
    // ruleset provider (the placeholder-free Scoring seam), and the shared
    // id/clock adapters. Every competition use-case is wired here so nothing
    // else in the server constructs infrastructure.
    final competitionRepository = PostgresCompetitionRepository(connection);
    const rulesetProvider = ConfiguredRulesetProvider();
    final idGenerator = UuidIdGenerator();
    const clock = SystemClock();

    // Prediction slice: the platform's highest-volume integrity-critical write
    // path, kept on its own Postgres-backed repository (aggregate separate from
    // Competition, Database ADR §2.1). Each use-case also reads the Competition
    // repository (round/participant resolution) without contending on its
    // writes. Points are never wired here — Scoring is a later phase.
    final predictionRepository = PostgresPredictionRepository(connection);

    // Axiom 4 Amendment: the per-fixture Prediction context, its own
    // Postgres-backed repository (kept separate, same reasoning as
    // predictionRepository above).
    final fixturePredictionRepository = PostgresFixturePredictionRepository(
      connection,
    );

    // The batched win-share read behind the current-month feed. Its own tiny
    // adapter rather than another method on the repository above -- see
    // FixturePredictionTallyReader for why.
    final fixturePredictionTallyReader = CachedFixturePredictionTallyReader(
      PostgresFixturePredictionTallyReader(connection),
      ttl: holdUntilWritten,
    );

    // Scoring slice: its own Postgres-backed adapters over the scoring.* tables
    // (the actual-result seam — Axiom 3 option (a) — and the server-computed
    // round scores). ScoreRound reuses the competition + prediction repos
    // (round/ruleset/participant resolution + the one prediction per round) and
    // the pure domain scoring service; points are written server-side only
    // (Axioms 2/5). GetRoundScores gates the read to a scored round.
    final fixtureResultRepository = PostgresFixtureResultRepository(connection);

    // Axiom 4 Amendment: the per-fixture Scoring context, its own
    // Postgres-backed repository.
    // A player's own points (GET /me/fixture-scores), held until a result
    // or a score is written (script 192).
    // The head-to-head sheet read once for every route (script db03e):
    // held 5 minutes, dropped when a score or a result is written and
    // when the cache epoch moves.
    final h2hRoundStatus = H2hRoundStatusCache();
    final h2hSheetSource = PostgresH2hSheetReader(
      connection,
      roundStatus: h2hRoundStatus,
    );
    final h2hSheets = CachedH2hSheetReader(
      sheets: h2hSheetSource,
      outcomes: h2hSheetSource,
      roundStatus: h2hRoundStatus,
      // Egress (2026-12-22, the owner): a player's screen may read every
      // group of the month, so a sheet is held 5 minutes, not 60 seconds.
      ttl: const Duration(minutes: 5),
    );
    // egr06: finished rounds' attendance, for the scheduled absence job
    // alone; the admin's desk and manual run read the plain store.
    final h2hJobMoves = CachedH2hAttendanceStore(
      PostgresH2hSeatMoveStore(connection),
    );
    // egr14a: a finished cup, read once for the scheduled jobs.
    final h2hJobCups = CachedFinishedH2hCupStore(
      PostgresH2hCupStore(connection),
    );
    // egr10: the two board sums, held 10 minutes and dropped on a score, on
    // a result and when the cache epoch moves; a suspended or hidden account
    // leaves the boards within that time. One month cache for the month
    // board, the live standing and the groups (audit L-43, script 201).
    // Crownings read Postgres directly.
    final fixtureTotals = CachedFixtureTotalsReader(
      PostgresFixtureTotalsReader(connection),
    );
    final weekTotals = CachedWeekTotalsReader(
      PostgresWeekTotalsReader(connection),
    );
    // sqd06: the week board and the groups' week boards share the span's
    // fixtures, held a minute; a crowning reads Postgres directly.
    final weekFixtures = CachedWeekFixtureReader(
      PostgresWeekFixtureReader(connection),
    );
    // egr04: the daily rank snapshot behind the movement arrows, held 30
    // minutes. pg_cron writes it, not the server, so no write here drops it.
    final rankSnapshots = CachedRankSnapshotReader(
      PostgresRankSnapshotReader(connection),
    );
    final myFixtureScoreReader = CachedMyFixtureScoreReader(
      PostgresMyFixtureScoreReader(connection),
      ttl: holdUntilWritten,
    );
    final fixtureScoreRepository = CachedFixtureScoreRepository(
      PostgresFixtureScoreRepository(connection),
      ttl: holdUntilWritten,
      onWritten: () {
        myFixtureScoreReader.forget();
        h2hSheets.forget();
        fixtureTotals.forget();
        weekTotals.forget();
      },
    );

    // One schedule cache for every reader (the feed, the boards and a
    // player's history): each fixture held on its own until a write drops
    // it (script 155; the history kept a copy of its own until then).
    // Read fresh at every scoring: a suspended account takes no sole
    // exact bonus and is left out of the live view (2026-11-01).
    final suspendedPredictors = PostgresSuspendedPredictorsReader(connection);
    // The boards of a match leave a suspended or hidden account out, as
    // the standings do (script 261); held a minute, never read by scoring.
    final offBoardParticipants = PostgresOffBoardParticipants(connection);

    final fixtureScheduleRepository = CachedFixtureScheduleRepository(
      PostgresFixtureScheduleRepository(connection),
      ttl: holdUntilWritten,
      maxEntries: 8192,
    );

    // The players' read routes (a fixture's scores, its predictions, the day
    // board) ask for the same fixture's season link, predictions and result
    // all at once when a match ends; these read-only decorators answer them
    // from one query each (2026-10-12, after 150-180 requests queued for
    // the pool on 2026-10-11). Writers -- submitting a prediction, the
    // admin's links, scoring -- keep the plain repositories; a result is
    // written through fixtureResultReads (RecordFixtureResult), which drops
    // that fixture, so the result reads are held until then (script 155).
    final fixturePredictionReads = CachedFixturePredictionReads(
      fixturePredictionRepository,
      linkTtl: holdUntilWritten,
      predictionsTtl: holdUntilWritten,
    );
    final fixtureResultReads = CachedFixtureResultReads(
      fixtureResultRepository,
      ttl: holdUntilWritten,
      onWritten: () {
        myFixtureScoreReader.forget();
        h2hSheets.forget();
        fixtureTotals.forget();
        weekTotals.forget();
      },
    );

    // A player's own history (GET /me/fixture-predictions): every
    // prediction ever sent, then the schedule of each of those fixtures --
    // the two reads that returned the most rows when the Supabase egress
    // quota was exceeded (2026-10-23, script 138). The player's own writes
    // go through predictionHistory and drop that history at once, and the
    // win-share split of the fixture written (script 155); hiding a fixture
    // or merging copies drops the schedules (forgetSchedules).
    final predictionHistory = CachedPredictionHistory(
      fixturePredictionRepository,
      ttl: holdUntilWritten,
      // A player's first prediction in a new month: whose participant it
      // is, so only that player's history is dropped (script 201).
      userOfParticipant: (ParticipantId participant) async {
        final found = await participantReader.findParticipantById(participant);
        return found is Ok<Participant?> ? found.value?.userId.value : null;
      },
      onFixtureWritten: (FixtureRef fixture) {
        fixturePredictionTallyReader.forgetFixture(fixture);
        fixturePredictionReads.forgetFixture(fixture);
      },
    );
    void forgetSchedules() {
      fixtureScheduleRepository.forget();
      // egr06: a hidden or merged fixture changes attendance.
      h2hJobMoves.forget();
    }

    // Football Data slice: read-only team catalog backing `GET /teams`
    // (previously unwired schema — `football_data.teams`, migration
    // `0013_football_data.sql`), so a client can resolve a fixture's team ids
    // into a display name + crest without hardcoding either client-side.
    // Held until an admin adds a club (CacheClearingTeamCatalogWriter) or
    // a write outside the server moves the cache epoch (script 196): the
    // whole catalog was read every 10 minutes, 405 rows (script 201).
    final teamRepository = CachedTeamRepository(
      PostgresTeamRepository(connection),
      ttl: holdUntilWritten,
    );

    // Ledger slice: its own Postgres-backed adapters over the ledger.* tables
    // (the append-only PointEntry stream). PostRoundToLedger reads the scored
    // round (competition repo, gated on RoundStatus.scored) + its already-
    // persisted scores (score repo) and appends one round_score credit per
    // participant, idempotently on the ratified dedupe key (Axioms 2/4/5).
    // ReadParticipantLedger resolves a participant by id (the narrow
    // ParticipantReader port, over competition.participants) to gate the read
    // to a self-owned participant, then projects the balance / lists the stream.
    final ledgerRepository = PostgresLedgerRepository(connection);
    // participantReader: built with the directory above (script 192).

    // Leaderboards slice: a read-only Postgres-backed adapter over the
    // season-scoped projection VIEW leaderboard.season_standings (a SUM(amount)
    // over the append-only ledger — never a second points source, Axiom 5).
    // GetSeasonLeaderboard reads the unranked projection + gates the read to a
    // member of the season (competition repo) and ranks it in the pure domain.
    final leaderboardRepository = PostgresLeaderboardRepository(connection);

    // Groups slice: a single Postgres-backed adapter over the group.* tables
    // (`PostgresGroupRepository` implements BOTH `GroupRepository` AND
    // `GroupStandingsReader`, so the same instance backs the group commands and
    // the group-leaderboard read). Groups are an orthogonal social container
    // (decision #1: NO competition/round/prediction/leaderboard object gains a
    // group ref). The invite code is server-generated via a crypto-strong
    // adapter (`UuidInviteCodeGenerator`, `dart:math` `Random.secure` — §3: no
    // new dependency). The group leaderboard reuses the ratified
    // `leaderboard.season_standings` VIEW intersected with group membership
    // (decision #4 — no new points source), ranked by the pure domain in the
    // use-case. Owner-authority (rename/regenerate) is a per-group `GroupRole`
    // gate inside the use-case, never the platform role.
    final groupRepository = PostgresGroupRepository(connection);
    final inviteCodeGenerator = UuidInviteCodeGenerator();

    // Social slice (Tier-3, peripheral, rebuildable — NEVER a source of truth;
    // Database ADR §3 / Deployment ADR §Tier-3). One Postgres-backed adapter
    // over the single new stored surface `social.reactions`
    // (`PostgresReactionRepository`) plus a pure read-projection reader for the
    // Activity Feed (`PostgresActivityFeedReader` — NO table, decision #2). All
    // social use-cases reuse the ratified group member gate
    // (`group.not_a_member`, no existence oracle — decision #3) via the same
    // `groupRepository` the Groups slice uses; the author is bound from the
    // verified token inside each use-case, never a body (Security ADR §2).
    // Social carries NO points (Axiom 5) and NO open-graph edge (ADR-001); a
    // Social failure is confined to its endpoint and never blocks a Tier-1
    // core operation (decision #4).
    final reactionRepository = PostgresReactionRepository(connection);
    final fixtureLedgerRepository = PostgresFixtureLedgerRepository(connection);
    final fixtureReactionRepository = PostgresFixtureReactionRepository(
      connection,
    );
    final activityFeedReader = PostgresActivityFeedReader(connection);

    // Notifications slice (Tier-3, peripheral, rebuildable — NEVER a source of
    // truth; Database ADR §3 / Deployment ADR §Tier-3). One Postgres-backed
    // adapter over the single new stored surface `notification.notifications`
    // (`PostgresNotificationRepository`). Only the three RECIPIENT-facing
    // use-cases are wired to a client route (decision #4: the read/mark surface
    // is recipient-only — a notification's recipient must equal the verified
    // principal; there is NO group/season membership check and NO client route
    // that creates a notification). Each recipient use-case binds the recipient
    // from the verified token, never a body (Security ADR §2); a foreign/unknown
    // id is refused identically as `notification.not_found` (no existence
    // oracle — mirror of the Ledger self-read). Notifications carries NO points
    // (Axiom 5) and NO open-graph edge (ADR-001); a failure is confined to its
    // endpoint and never blocks a Tier-1 core operation (decision #4).
    //
    // NOTE (composition gap — recorded in §4, not silently ignored): the three
    // server-side creation commands (`CreateNotification` + `NotifyRoundScored`/
    // `NotifyGroupMemberJoined`/`NotifyReactionReceived`) are complete and
    // exported by the application layer, but are NOT client-callable and so are
    // deliberately NOT wired here — they must be invoked as best-effort Tier-3
    // effects at the ScoreRound/JoinGroup/ReactToRound composition edges. That
    // trigger-edge wiring is a separate, explicit step tracked in §4; this
    // bootstrap wires only the recipient-facing read/mark surface that has an
    // HTTP route.
    final notificationRepository = PostgresNotificationRepository(connection);

    // Push delivery. A missing/unparsable service account degrades to a
    // no-op sender rather than refusing to boot: Tier-3 (ADR 0007 §2.4),
    // and a server that cannot remind is still a server that can score.
    final pushSender =
        FcmPushSender.tryParse(env['FIREBASE_SERVICE_ACCOUNT_JSON']) ??
        const NoopPushSender();
    final deviceTokenRepository = CachedDeviceTokenRepository(
      PostgresDeviceTokenRepository(connection),
    );
    final announcementRepository = PostgresAnnouncementRepository(connection);
    // The close-name hint (script 263): the push and the new players
    // name the accounts that share a new one's first and last name.
    final accountNames = PostgresAccountNameDirectory(connection);
    final crestCatalog = PostgresCrestCatalog(connection);
    // One adapter for the manifest and the upload: an upload drops the
    // held list, so the new crest shows at the next start of the app.
    final teamCrestLinks = PostgresTeamCrestLinks(connection);
    final String crestRef = (env['NUKHBA_SUPABASE_PROJECT_REF'] ?? '').trim();
    final String? crestBase = crestRef.isEmpty
        ? null
        : crestsPublicBase(crestRef);
    final notifyNewUserRegistered = NotifyNewUserRegistered(
      targets: PostgresAdminPushTargetReader(connection),
      sender: pushSender,
      names: accountNames,
    );
    // The support chat (script 165, migration 0187). With the secret
    // key its pictures go to Storage (script 199, migration 0196).
    final SupabaseStorageImageStore? supportImages =
        SupabaseStorageImageStore.fromEnv(env, http.Client());
    final supportChats = PostgresSupportChatRepository(
      connection,
      images: supportImages,
    );
    // The one deferred-push queue: the exact-hit announcement and the admin
    // broadcast fill it in quiet hours, the flush sweep empties it.
    final notificationQueue = PostgresNotificationQueue(connection);

    // Admin slice (phase 11). The ONE new stored surface is the append-only
    // `admin.audit_log` (migration 0010); the user sanction toggles the
    // EXISTING `identity.users.status` (no new user table — decision §2 #1,
    // reuse over duplication). A single audit-write path (`AuditRecorder`,
    // reusing the shared `idGenerator`/`clock`) is shared by every audited
    // admin use-case, so the trail is written one way (Security ADR §2.4). The
    // support read (`ViewParticipantLedger`) reuses the same `participantReader`
    // + `ledgerRepository` already built for the Ledger slice above (decision
    // §2 #1); it is a DIFFERENT gate from `ReadParticipantLedger` (admin cross-
    // user read, itself audited — decision OPEN-A #3), never a duplicate.
    // Suspend/reinstate write identity.users through this repository, so it
    // drops the user from the per-request cache in `directory` at once.
    final userAdminRepository = UserCacheEvictingAdminRepository(
      PostgresUserAdminRepository(connection),
      onUserChanged: directory.forget,
    );
    final auditLogRepository = PostgresAuditLogRepository(connection);
    final auditRecorder = AuditRecorder(
      auditLog: auditLogRepository,
      idGenerator: idGenerator,
      clock: clock,
    );

    // Automatic fixtures/results (phase 1): football-data.org serves the
    // Premier League, Champions League, Bundesliga, La Liga and Serie A;
    // Highlightly the Roshan League, Europa League and League Cup. Off unless
    // NUKHBA_PROVIDER_SYNC (shadow|on) and at least one provider key are set;
    // a rule whose provider has no key is skipped. Results go through the same
    // RecordFixtureResult + ScoreFixture pair as the admin endpoint, under a
    // service principal; `root` is bound below.
    final highlightlyKey = (env['NUKHBA_HIGHLIGHTLY_API_KEY'] ?? '').trim();
    final footballDataKey = (env['NUKHBA_FOOTBALL_DATA_API_KEY'] ?? '').trim();
    final providers = <String, FootballDataProvider>{
      if (highlightlyKey.isNotEmpty)
        highlightlySource: HighlightlyFootballDataProvider(
          apiKey: highlightlyKey,
        ),
      if (footballDataKey.isNotEmpty)
        footballDataSource: FootballDataOrgProvider(apiKey: footballDataKey),
    };
    final providerSyncMode = providers.isEmpty
        ? ProviderSyncMode.off
        : ProviderSyncMode.parse(env['NUKHBA_PROVIDER_SYNC']);
    // Running scores for the fixtures feed (display only), refreshed by the
    // provider scheduler; empty until a poll fills it.
    // The admins' corrections lie over the provider's figures: players and
    // the result sync see the corrected score, the poll keeps writing the
    // provider's (2026-10-18, a goal ruled out the feed kept counting).
    final providerLiveScores = InMemoryLiveScoreBoard();
    final liveScoreCorrections = InMemoryLiveScoreCorrections();
    // hard03b: each correction an admin makes or takes back is also appended
    // to football_data.live_score_corrections (migration 0232), and the ones
    // still standing are loaded back here, so a deploy during a match no
    // longer forgets them. The board and the result sync keep reading the
    // memory store above.
    final liveScoreCorrectionJournal = PostgresLiveScoreCorrectionJournal(
      connection,
    );
    final restoredCorrections = await RestoreLiveScoreCorrections(
      journal: liveScoreCorrectionJournal,
      corrections: liveScoreCorrections,
      clock: clock,
      keepFor: liveScoreCorrections.keepFor,
    ).call();
    switch (restoredCorrections) {
      case Err<int>(:final error):
        // ignore: avoid_print
        print(
          '[live-score-corrections] not restored: '
          '${error.code} ${error.message}',
        );
      case Ok<int>(:final value):
        if (value > 0) {
          // ignore: avoid_print
          print('[live-score-corrections] restored $value');
        }
    }
    final liveScoreBoard = CorrectedLiveScoreBoard(
      raw: providerLiveScores,
      corrections: liveScoreCorrections,
    );
    RefreshLiveScores? refreshLiveScores;
    late final CompositionRoot root;
    // Scores one fixture again and posts it to the ledger as the service
    // principal: the same two steps every result recorder runs after the
    // write, both idempotent. The rescore sweep uses it, and so does a
    // kickoff brought forward on a fixture already scored (C-03), which turns
    // the predictions sent in between into late ones.
    Future<Result<void>> rescoreFixture({required String fixtureId}) async {
      const principal = AuthenticatedUser(
        userId: UserId(_providerSyncUserId),
        role: PlatformRole.service,
      );
      final scored = await root.scoreFixture(
        principal: principal,
        fixtureId: fixtureId,
      );
      if (scored is Err<List<ParticipantFixtureScore>>) {
        return Result.err(scored.error);
      }
      final posted = await root.postFixtureToLedger(
        principal: principal,
        fixtureId: fixtureId,
      );
      if (posted is Err<List<FixturePointEntry>>) {
        return Result.err(posted.error);
      }
      return const Result.ok(null);
    }

    final rescoreEarlierKickoff = RescoreEarlierKickoff(
      resultRepository: fixtureResultRepository,
      rescore: rescoreFixture,
    );
    SyncProviderFixtures? syncProviderFixtures;
    SyncProviderResults? syncProviderResults;
    // Why each late match has no result (R04a); empty while the sync is off.
    final resultExceptions = ResultExceptionBoard();
    // The story of each finished match (script 118): read from Highlightly
    // once its result is recorded, shown on the match details page.
    final matchDetailsStore = PostgresMatchDetailsStore(connection);
    SyncMatchDetails? syncMatchDetails;
    if (providerSyncMode != ProviderSyncMode.off) {
      final syncStore = PostgresProviderSyncStore(connection);
      final syncLeagues = PostgresLeagueRepository(connection);
      const systemPrincipal = AuthenticatedUser(
        userId: UserId(_providerSyncUserId),
        role: PlatformRole.service,
      );
      // The daily selection (scripts 189-190): the strongest matches of the
      // seven leagues besides the Premier League and the Champions League,
      // day by day. NUKHBA_DAILY_MINIMUM: unset or `shadow` is the trial
      // (scored and logged, nothing added), `on` adds, `off` is the club
      // rules alone. The tables are read through the same adapters as the
      // schedules, so football-data.org keeps its spacing and Highlightly
      // its count of what is left.
      final dailyMode = DailySelectionMode.parse(env['NUKHBA_DAILY_MINIMUM']);
      final dailySelection = dailyMode == DailySelectionMode.off
          ? null
          : DailyFixtureSelection(
              mode: dailyMode,
              leagues: dailySelectionLeagues,
              bigClubRefs: dailySelectionBigClubs,
              derbies: matchDetailsScope.derbies,
              policy: dailySelectionPolicy,
              tables: LeagueTables(
                sources: <String, LeagueStandingsSource>{
                  for (final entry in providers.entries)
                    if (entry.value case final LeagueStandingsSource source)
                      entry.key: source,
                },
                store: PostgresLeagueStandingsStore(connection),
                identities: syncStore,
              ),
              identities: syncStore,
              dayFixtures: PostgresH2hRoundStore(connection).dayFixtures,
              log: PostgresDailySelectionLog(connection),
              // The owner seats, by account id (script 285, migration 0217).
              alert: OwnerShortDayAlert(
                owner: OwnerInbox(
                  owners: PostgresOwnerRegistry(connection),
                  announcements: announcementRepository,
                  notify: CreateNotification(
                    notifications: notificationRepository,
                    idGenerator: idGenerator,
                    clock: clock,
                  ),
                  idGenerator: idGenerator,
                  clock: clock,
                ),
              ),
            );
      syncProviderFixtures = SyncProviderFixtures(
        providers: providers,
        store: syncStore,
        leagueRepository: syncLeagues,
        teamRepository: teamRepository,
        competitionRepository: competitionRepository,
        fixtureScheduleRepository: fixtureScheduleRepository,
        // Its links drop the season's cached fixture list (script 192).
        fixturePredictionRepository: fixturePredictionReads,
        idGenerator: idGenerator,
        rules: phaseOneRules,
        // Highlightly allows 100 requests a day and they are wanted for
        // results; two days of schedules still sees every day twice. Once
        // the daily selection adds matches (`on`) it compares the leagues on
        // the same days, so Highlightly is asked about the third day too (6
        // more a day; the schedule calls still stop with 25 left for the
        // results). The trial keeps the two days, so nothing it does changes
        // what the players get (script 191): it chooses today and tomorrow.
        daysBySource: dailyMode == DailySelectionMode.on
            ? const <String, int>{}
            : const <String, int>{highlightlySource: 2},
        dailySelection: dailySelection,
        rescoreEarlierKickoff: rescoreEarlierKickoff,
      );
      refreshLiveScores = RefreshLiveScores(
        providers: providers,
        store: syncStore,
        leagueRepository: syncLeagues,
        rules: phaseOneRules,
        board: liveScoreBoard,
        // Highlightly's 100 daily requests are kept for results.
        liveSources: const {footballDataSource},
      );
      syncProviderResults = SyncProviderResults(
        // The reserve the schedule calls keep is for results: theirs is an
        // adapter of its own that keeps none. Sharing one, a stop at the
        // reserve stopped results too (review of 2026-10-16).
        providers: <String, FootballDataProvider>{
          ...providers,
          if (highlightlyKey.isNotEmpty)
            highlightlySource: HighlightlyFootballDataProvider(
              apiKey: highlightlyKey,
              quotaReserve: 0,
            ),
        },
        store: syncStore,
        leagueRepository: syncLeagues,
        rules: phaseOneRules,
        corrections: liveScoreCorrections,
        exceptions: resultExceptions,
        // The last look at a match before its result is recorded: a kickoff
        // brought forward that the fixtures sync never saw moves here, so
        // ScoreFixture grades from the real one (C-03).
        kickoffFollower: FollowProviderKickoff(
          fixtureScheduleRepository: fixtureScheduleRepository,
          competitionRepository: competitionRepository,
          rescoreEarlierKickoff: rescoreEarlierKickoff,
        ),
        recorder:
            ({
              required String fixtureId,
              required int homeGoals,
              required int awayGoals,
            }) async {
              final recorded = await root.recordFixtureResult(
                principal: systemPrincipal,
                fixtureId: fixtureId,
                homeGoals: homeGoals,
                awayGoals: awayGoals,
              );
              if (recorded is Err<FixtureResult>) {
                return Result.err(recorded.error);
              }
              final scored = await root.scoreFixture(
                principal: systemPrincipal,
                fixtureId: fixtureId,
              );
              if (scored is Err<List<ParticipantFixtureScore>>) {
                return Result.err(scored.error);
              }
              // Third step, the one the admin flow also runs:
              // ScoreFixture fills scoring.fixture_scores, which the
              // boards sum (PostgresFixtureTotalsReader); the ledger
              // keeps each point movement, which an admin's view of
              // a player's points reads (PostgresPlayerPointsReader).
              // PostFixtureToLedger is idempotent.
              final posted = await root.postFixtureToLedger(
                principal: systemPrincipal,
                fixtureId: fixtureId,
              );
              if (posted is Err<List<FixturePointEntry>>) {
                return Result.err(posted.error);
              }
              return const Result.ok(null);
            },
      );
      if (highlightlyKey.isNotEmpty) {
        // Details come last on the shared daily quota: both adapters stop
        // with 40 requests left, for the schedules and the results.
        syncMatchDetails = SyncMatchDetails(
          store: matchDetailsStore,
          source: HighlightlyMatchDetailsSource(apiKey: highlightlyKey),
          lister: HighlightlyFootballDataProvider(
            apiKey: highlightlyKey,
            quotaReserve: 40,
          ),
          leagueIds: matchDetailsLeagueIds,
          scope: matchDetailsScope,
        );
      }
    }

    // Reactions on a prediction (migration 0094) stand behind the
    // predictions' own gate: whoever may see a prediction may react to it.
    final predictionReveal = ListFixturePredictions(
      competitionRepository: competitionRepository,
      fixturePredictionRepository: fixturePredictionReads,
      fixtureScheduleRepository: fixtureScheduleRepository,
      participantReader: participantReader,
      clock: clock,
      offBoard: offBoardParticipants,
    );
    final predictionReactions = PostgresPredictionReactionRepository(
      connection,
    );

    final submitFixturePrediction = SubmitFixturePrediction(
      // Its writes drop the player's cached history (script 138).
      fixturePredictionRepository: predictionHistory,
      // One account per match on one phone (script 200).
      installFixtureClaims: PostgresInstallFixtureClaims(connection),
      competitionRepository: competitionRepository,
      fixtureScheduleRepository: fixtureScheduleRepository,
      idGenerator: idGenerator,
      clock: clock,
      gamificationEventSink: PostgresGamificationEventSink(connection),
      dailyChallengeRepository: PostgresDailyChallengeRepository(connection),
    );

    return root = CompositionRoot._(
      connection: connection,
      jwksClient: jwksClient,
      checkHealth: checkHealth,
      getLatestBuild: getLatestBuild,
      setMinSupportedBuild: setMinSupportedBuild,
      // Owner seats only, for a recorded reason (decision d1, sec02).
      setMinSupportedPlayBuild: SetMinSupportedPlayBuild(
        changes: playMinBuildChanges,
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      refuseRetiredBuild: RefuseRetiredBuild(
        enabled: RefuseRetiredBuild.switchedOn(
          env['NUKHBA_REFUSE_RETIRED_BUILDS'],
        ),
        players: CachedRetiredBuildReader(
          PostgresRetiredBuildReader(connection),
        ),
      ),
      authenticateRequest: AuthenticateRequest(verifier, directory: directory),
      getCurrentUser: GetCurrentUser(directory),
      enrolInOpenSeasons: EnrolInOpenSeasons(
        competitionRepository: competitionRepository,
        idGenerator: idGenerator,
      ),
      login: login,
      register: register,
      notifyNewUserRegistered: notifyNewUserRegistered,
      requestPasswordReset: requestPasswordReset,
      updatePassword: updatePassword,
      verifyRecoveryCode: verifyRecoveryCode,
      signInWithGoogle: signInWithGoogle,
      refreshSession: refreshSession,
      updateDisplayName: UpdateDisplayName(userDirectory: directory),
      updateTimeZoneOffset: UpdateTimeZoneOffset(userDirectory: directory),
      getMyStreak: GetMyStreak(
        streaks: PostgresStreakRepository(connection),
        clock: clock,
      ),
      getMyInsights: GetMyInsights(
        outcomes: PostgresPredictionOutcomeReader(connection),
        clock: clock,
      ),
      getMyDailyChallenge: GetMyDailyChallenge(
        competitionRepository: competitionRepository,
        dailyChallenges: PostgresDailyChallengeRepository(connection),
        clock: clock,
      ),
      getMyBadges: GetMyBadges(badges: PostgresPlayerBadgeReader(connection)),
      getMyNotificationPreferences: GetMyNotificationPreferences(
        preferences: PostgresNotificationPreferenceRepository(connection),
      ),
      updateMyNotificationPreferences: UpdateMyNotificationPreferences(
        preferences: PostgresNotificationPreferenceRepository(connection),
      ),
      getMyFavoriteTeams: GetMyFavoriteTeams(
        favorites: PostgresFavoriteTeamRepository(connection),
      ),
      setMyFavoriteTeams: SetMyFavoriteTeams(
        favorites: PostgresFavoriteTeamRepository(connection),
      ),
      resolveExperimentVariant: ResolveExperimentVariant(
        experiments: PostgresExperimentRepository(connection),
      ),
      setAvatar: SetAvatar(userDirectory: directory),
      clearAvatar: ClearAvatar(userDirectory: directory),
      readAvatar: ReadAvatar(userDirectory: directory),
      sendPredictionReminders: SendPredictionReminders(
        reminders: PostgresPredictionReminderRepository(connection),
        sender: pushSender,
        preferences: PostgresNotificationPreferenceRepository(connection),
      ),
      sendPreMatchReminders: SendPreMatchReminders(
        reminders: PostgresPreMatchReminderRepository(connection),
        budget: PostgresPredictionReminderRepository(connection),
        sender: pushSender,
      ),
      sendStreakSavers: SendStreakSavers(
        savers: PostgresStreakSaverRepository(connection),
        streaks: PostgresStreakRepository(connection),
        budget: PostgresPredictionReminderRepository(connection),
        sender: pushSender,
      ),
      sendIncompleteDayReminders: SendIncompleteDayReminders(
        reminders: PostgresIncompleteDayReminderRepository(connection),
        sender: pushSender,
      ),
      recordPushOpen: RecordPushOpen(
        opens: PostgresPushOpenRepository(connection),
        clock: clock,
      ),
      recordScreenViews: RecordScreenViews(
        views: PostgresScreenViewRepository(connection),
        clock: clock,
      ),
      recordFrameReport: RecordFrameReport(
        reports: PostgresFrameReportRepository(connection),
        clock: clock,
      ),
      // Every kept error may alert the owners (migration 0089): a new
      // critical error, a new error in a fresh release, more than 20 an
      // hour, a fixed error that came back -- at most once an hour each.
      // Every read cache below is held for hours (script 192); a write
      // made in the SQL Editor drops them all within a minute (0194).
      moveSupportImages: supportImages == null
          ? null
          : supportChats.moveStoredImages,
      cacheEpochWatcher: CacheEpochWatcher(
        reader: PostgresCacheEpochReader(connection),
        flush: () {
          directory.forgetAll();
          participantReader.forgetNames();
          fixtureScheduleRepository.forget();
          fixturePredictionReads.forget();
          predictionHistory.forget();
          fixturePredictionTallyReader.forget();
          fixtureResultReads.forget();
          fixtureScoreRepository.forget();
          myFixtureScoreReader.forget();
          h2hSheets.forget();
          fixtureTotals.forget();
          weekTotals.forget();
          rankSnapshots.forget();
          // egr06: an edit in the SQL Editor.
          h2hJobMoves.forget();
          h2hJobCups.forget();
          teamRepository.invalidate();
        },
      ),
      recordError: RecordError(
        errors: PostgresErrorLogRepository(connection),
        clock: clock,
        alerts: AlertAdminsOfError(
          alerts: PostgresErrorAlertRepository(connection),
          targets: PostgresAdminPushTargetReader(connection),
          sender: pushSender,
          clock: clock,
        ),
      ),
      // The phones the accounts are played from (script 200).
      recordDeviceSighting: RecordDeviceSighting(
        sightings: PostgresDeviceSightings(connection),
        // NKgac01: no gate, so a phone takes any number of accounts (the
        // owner, 2026-12-27). Passing PostgresInstallAccountGate here brings
        // the limit of two back.
      ),
      adminListSharedDevices: AdminListSharedDevices(
        devices: PostgresDeviceSightings(connection),
      ),
      // The new-player push opens this list; support writes first from it
      // (script 202).
      adminListNewPlayers: AdminListNewPlayers(
        players: PostgresNewPlayerReader(connection),
        names: accountNames,
      ),
      // The club crests (script 265, migration 0210): one list for the app
      // and the owner, held five minutes and dropped by his changes; the
      // files are erased with the project's secret key.
      getCrestManifest: GetCrestManifest(
        catalog: crestCatalog,
        baseUrl: crestBase,
        teamLinks: teamCrestLinks,
      ),
      // The app's mode in the owners' hands (script 292, migration 0222).
      ownerAppMode: OwnerAppMode(
        store: PostgresAppModeStore(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      appModeCache: AppModeCache(PostgresAppModeStore(connection)),
      // NK453a: the owner's phone accounts, hidden from the other admins.
      concealOwnerAccounts: ConcealOwnerAccounts(
        phones: PostgresOwnerPhoneReader(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // NKSEC06B_04: the owner seats read e-mail in full, nobody else.
      adminEmailAccess: AdminEmailAccess(
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // The /owner gate's seats and the owners' own audit log (script 287).
      ownerNotices: OwnerInbox(
        owners: PostgresOwnerRegistry(connection),
        announcements: announcementRepository,
        notify: CreateNotification(
          notifications: notificationRepository,
          idGenerator: idGenerator,
          clock: clock,
        ),
        idGenerator: idGenerator,
        clock: clock,
      ),
      ownerAuditLog: PostgresOwnerAuditLog(connection),
      // What the admins changed, for the owners (script 300).
      adminActivityLog: PostgresAdminActivityLog(connection),
      ownerAdminActivity: OwnerAdminActivity(
        log: PostgresAdminActivityLog(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // The owners' own audit log, read at last (script 343, plan 339 to 348).
      ownerAuditReader: PostgresOwnerAuditReader(connection),
      listOwnerAudit: ListOwnerAudit(
        reader: PostgresOwnerAuditReader(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // The owners' stops on the predictions and the chat (script 291).
      ownerSwitches: PostgresOwnerSwitches(connection),
      // The owners' switch board (script 289): the same rows the crowning
      // guard reads on every run.
      ownerSwitchBoard: OwnerSwitchBoard(
        settings: PostgresOwnerSwitches(connection),
        rollouts: PostgresOwnerSwitches(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      ownerCrests: OwnerCrests(
        catalog: crestCatalog,
        files:
            SupabaseCrestFiles.fromEnv(env, http.Client()) ??
            const _UnwiredCrestFiles(),
        baseUrl: crestBase,
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // A team's crest uploaded by an owner seat (scripts 397b and 399a,
      // migration 0230): the file goes to the bucket `crests` with the
      // project's secret key; without it the upload is refused.
      uploadTeamCrest: UploadTeamCrest(
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        files:
            SupabaseCrestFiles.fromEnv(env, http.Client()) ??
            const _UnwiredCrestUploader(),
        links: teamCrestLinks,
      ),
      // The owners' hand on the admins (script 294, migration 0223).
      ownerAdmins: OwnerAdmins(
        roster: PostgresAdminRoster(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // One person's accounts, linked by the owner admin alone (script
      // 263, migration 0209).
      ownerPersonLinks: OwnerPersonLinks(
        store: PostgresPersonLinkStore(connection),
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // The owner admin alone hides an account from every board -- first
      // the account Google Play's reviewers sign in with (script 258,
      // migration 0207).
      ownerH2hPoints: OwnerH2hPoints(
        store: PostgresH2hOwnerPointsStore(connection),
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        idGenerator: idGenerator,
      ),
      ownerH2hReserves: OwnerH2hReserves(
        roster: PostgresH2hReserveRoster(connection),
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        idGenerator: idGenerator,
      ),
      ownerHiddenAccounts: OwnerHiddenAccounts(
        store: PostgresHiddenAccountStore(connection),
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // The owner admin alone sets a temporary password for an account that
      // lost its own, from the app (script 439).
      ownerResetPassword: passwordSetter == null
          ? null
          : OwnerResetPassword(
              setter: passwordSetter,
              users: directory,
              owner: OwnerInbox(
                owners: PostgresOwnerRegistry(connection),
                announcements: announcementRepository,
                notify: CreateNotification(
                  notifications: notificationRepository,
                  idGenerator: idGenerator,
                  clock: clock,
                ),
                idGenerator: idGenerator,
                clock: clock,
              ),
            ),
      // The month crowns itself once its last match is over, as the owner,
      // through the admin's own crowning and podium (script 204, migration
      // 0199); the owner alone is told, in his inbox. The board is read
      // uncached, as for a crowning by hand.
      autoCrownMonths: AutoCrownMonths(
        // The owners' stop on the crowning, read every run (script 286).
        guard: CrowningGuard(
          switches: PostgresOwnerSwitches(connection),
          owners: OwnerInbox(
            owners: PostgresOwnerRegistry(connection),
            announcements: announcementRepository,
            notify: CreateNotification(
              notifications: notificationRepository,
              idGenerator: idGenerator,
              clock: clock,
            ),
            idGenerator: idGenerator,
            clock: clock,
          ),
        ),
        accountAges: PostgresAccountAgeReader(connection),
        store: PostgresMonthCrownStore(connection),
        champions: PostgresMonthChampionRepository(connection),
        board: MonthFinalBoard(
          fixtureTotalsReader: PostgresFixtureTotalsReader(connection),
          participantReader: participantReader,
        ),
        crown: AdminCrownMonthChampions(
          champions: PostgresMonthChampionRepository(connection),
          board: MonthFinalBoard(
            fixtureTotalsReader: PostgresFixtureTotalsReader(connection),
            participantReader: participantReader,
          ),
          clock: clock,
          // NKSEC03B_03: the server crowns as the owner seat, which a crowning
          // past unscored fixtures asks for (sec03).
          owners: OwnerInbox(
            owners: PostgresOwnerRegistry(connection),
            announcements: announcementRepository,
            notify: CreateNotification(
              notifications: notificationRepository,
              idGenerator: idGenerator,
              clock: clock,
            ),
            idGenerator: idGenerator,
            clock: clock,
          ),
        ),
        setPodium: AdminSetMonthPodium(
          champions: PostgresMonthChampionRepository(connection),
          podium: PostgresMonthPodiumRepository(connection),
          board: MonthFinalBoard(
            fixtureTotalsReader: PostgresFixtureTotalsReader(connection),
            participantReader: participantReader,
          ),
          clock: clock,
        ),
        rescore: rescoreFixture,
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // The week crowns itself once its last match is over, as the owner
      // (script 416, migration 0231); the owner alone is told, in his
      // inbox. The board is read uncached: a crowning never stands on the
      // cached readers that only draw the board.
      autoCrownWeeks: AutoCrownWeeks(
        // The owners' stop on the week's crowning, read every run.
        switches: PostgresOwnerSwitches(connection),
        store: PostgresWeekCrownStore(connection),
        champions: PostgresWeekChampionRepository(connection),
        podium: PostgresWeekPodiumRepository(connection),
        notices: PostgresWeekCrownNoticeStore(connection),
        board: WeekFinalBoard(
          weekFixtureReader: PostgresWeekFixtureReader(connection),
          weekTotalsReader: PostgresWeekTotalsReader(connection),
          participantReader: participantReader,
        ),
        rescore: rescoreFixture,
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // The owners' page of the weekly contest (script 417c): the owner seat
      // alone reads the weeks and crowns one that is over; the week_crowning
      // switch stops the server's crowning only, so it is not read here.
      ownerWeeks: OwnerWeeks(
        champions: PostgresWeekChampionRepository(connection),
        podium: PostgresWeekPodiumRepository(connection),
        store: PostgresWeekCrownStore(connection),
        board: WeekFinalBoard(
          weekFixtureReader: PostgresWeekFixtureReader(connection),
          weekTotalsReader: PostgresWeekTotalsReader(connection),
          participantReader: participantReader,
        ),
        owner: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        clock: clock,
      ),
      // The weekly contest as the players read it (script 418c1): the
      // champions and the podium of the crowned weeks, and a week's board.
      // The board is for display, so it reads the cached week readers; a
      // crowning keeps to the direct ones above.
      // NK418c1_06
      listWeekChampions: ListWeekChampions(
        champions: PostgresWeekChampionRepository(connection),
      ),
      listWeekPodium: ListWeekPodium(
        podium: PostgresWeekPodiumRepository(connection),
      ),
      getWeekBoard: GetWeekBoard(
        weekFinalBoard: WeekFinalBoard(
          weekFixtureReader: weekFixtures,
          weekTotalsReader: weekTotals,
          participantReader: participantReader,
        ),
      ),
      // The picture a week's champion or podium place was crowned with
      // (script 418c2).
      // NK418c2_05
      readWeekChampionPhoto: ReadWeekChampionPhoto(
        champions: PostgresWeekChampionRepository(connection),
      ),
      adminSetMonthPrize: AdminSetMonthPrize(
        champions: PostgresMonthChampionRepository(connection),
        store: PostgresMonthCrownStore(connection),
        clock: clock,
      ),
      cupChampions: CupChampions(
        champions: PostgresCupChampionRepository(connection),
        clock: clock,
      ),
      adminMessagePlayer: AdminMessagePlayer(
        opener: PostgresSupportConversationOpener(connection),
        reply: AdminReplySupport(chats: supportChats, clock: clock),
      ),
      // The one reading of a prediction before kickoff (script 261);
      // silent, owner only (script 327).
      supportPeekPredictions: SupportPeekPredictions(
        chats: supportChats,
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        predictions: fixturePredictionRepository,
        schedules: fixtureScheduleRepository,
        clock: clock,
      ),
      adminErrorReleases: AdminErrorReleases(
        reader: PostgresErrorReleaseReader(connection),
        // NKSEC09C
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      adminErrorLog: AdminErrorLog(
        errors: PostgresErrorLogAdminRepository(connection),
        // NKSEC09B
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        auditRecorder: auditRecorder,
        clock: clock,
      ),
      adminGetFrameStats: AdminGetFrameStats(
        reports: PostgresFrameReportRepository(connection),
        clock: clock,
      ),
      adminGetRetention: AdminGetRetention(
        reader: PostgresRetentionReader(connection),
        clock: clock,
      ),
      // The final board reads the totals uncached: a crowning must never
      // stand on a figure up to 30 seconds old.
      adminGetChampionCandidates: AdminGetChampionCandidates(
        champions: PostgresMonthChampionRepository(connection),
        board: MonthFinalBoard(
          fixtureTotalsReader: PostgresFixtureTotalsReader(connection),
          participantReader: participantReader,
        ),
        clock: clock,
        crownStore: PostgresMonthCrownStore(connection),
      ),
      adminCrownMonthChampions: AdminCrownMonthChampions(
        champions: PostgresMonthChampionRepository(connection),
        board: MonthFinalBoard(
          fixtureTotalsReader: PostgresFixtureTotalsReader(connection),
          participantReader: participantReader,
        ),
        clock: clock,
        // NKSEC03B_04: a crowning past unscored fixtures is for an owner seat
        // alone (sec03).
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        // While the crowning is off, only an owner crowns (script 286).
        guard: CrowningGuard(
          switches: PostgresOwnerSwitches(connection),
          owners: OwnerInbox(
            owners: PostgresOwnerRegistry(connection),
            announcements: announcementRepository,
            notify: CreateNotification(
              notifications: notificationRepository,
              idGenerator: idGenerator,
              clock: clock,
            ),
            idGenerator: idGenerator,
            clock: clock,
          ),
        ),
      ),
      adminSetChampionPhoto: AdminSetChampionPhoto(
        champions: PostgresMonthChampionRepository(connection),
        clock: clock,
      ),
      listMonthChampions: ListMonthChampions(
        champions: PostgresMonthChampionRepository(connection),
      ),
      adminSetMonthPodium: AdminSetMonthPodium(
        champions: PostgresMonthChampionRepository(connection),
        podium: PostgresMonthPodiumRepository(connection),
        board: MonthFinalBoard(
          fixtureTotalsReader: PostgresFixtureTotalsReader(connection),
          participantReader: participantReader,
        ),
        clock: clock,
      ),
      listMonthPodium: ListMonthPodium(
        podium: PostgresMonthPodiumRepository(connection),
      ),
      readChampionPhoto: ReadChampionPhoto(
        champions: PostgresMonthChampionRepository(connection),
      ),
      flushNotificationQueue: FlushNotificationQueue(
        queue: notificationQueue,
        sender: pushSender,
      ),
      ensureUpcomingMonthlySeasons: EnsureUpcomingMonthlySeasons(
        repository: competitionRepository,
        idGenerator: idGenerator,
      ),
      advanceFriendDuels: AdvanceFriendDuels(
        store: PostgresFriendDuelStore(connection),
        sheets: PostgresFriendDuelSheetReader(connection),
        switches: PostgresOwnerSwitches(connection),
        days: PostgresFriendDuelDayStore(connection),
        // NKtlg05d: a team room is played as a two-leg knockout.
        knockout: AdvanceFriendDuelKnockout(
          store: PostgresFriendDuelStore(connection),
          sheets: PostgresFriendDuelSheetReader(connection),
          teams: PostgresFriendDuelTeamStore(connection),
          ties: PostgresFriendDuelTieStore(connection),
          months: PostgresFriendDuelMonthReader(connection),
          clock: clock,
          ids: idGenerator,
        ),
      ),
      // NKfdl17a
      // The players' side of the friend duel rooms: the routes arrive with
      // fdl17b to fdl19, behind the owners' `friend_duels` switch.
      friendDuelProfiles: PostgresWeeklyLeagueProfileReader(connection),
      listFriendDuels: ListFriendDuels(
        groups: groupRepository,
        store: PostgresFriendDuelStore(connection),
      ),
      createFriendDuel: CreateFriendDuel(
        groups: groupRepository,
        store: PostgresFriendDuelStore(connection),
        idGenerator: idGenerator,
        clock: clock,
      ),
      getFriendDuel: GetFriendDuel(
        store: PostgresFriendDuelStore(connection),
        // NKtmd09d1
        teams: PostgresFriendDuelTeamStore(connection),
        // NKtlg11b2 page
        ties: PostgresFriendDuelTieStore(connection),
        sheets: PostgresFriendDuelSheetReader(connection),
        groups: groupRepository,
        profiles: PostgresWeeklyLeagueProfileReader(connection),
        clock: clock,
      ),
      // NKtlg07b
      getFriendDuelTies: GetFriendDuelTies(
        store: PostgresFriendDuelStore(connection),
        groups: groupRepository,
        ties: PostgresFriendDuelTieStore(connection),
      ),
      // NKtlg10e1
      getFriendDuelBalance: GetFriendDuelBalance(
        store: PostgresFriendDuelStore(connection),
        groups: groupRepository,
        teams: PostgresFriendDuelTeamStore(connection),
        strengths: PostgresFriendDuelStrengthReader(connection),
        clock: clock,
      ),
      // NKtlg10e3
      moveFriendDuelTeamPlayer: MoveFriendDuelTeamPlayer(
        rooms: PostgresFriendDuelStore(connection),
        groups: groupRepository,
        teams: PostgresFriendDuelTeamStore(connection),
        roster: PostgresFriendDuelRosterStore(connection),
        clock: clock,
      ),
      distributeFriendDuelTeams: DistributeFriendDuelTeams(
        rooms: PostgresFriendDuelStore(connection),
        groups: groupRepository,
        teams: PostgresFriendDuelTeamStore(connection),
        roster: PostgresFriendDuelRosterStore(connection),
        strengths: PostgresFriendDuelStrengthReader(connection),
        clock: clock,
      ),
      // NKtlg10e4
      startFriendDuelTeamRoom: StartFriendDuelTeamRoom(
        rooms: PostgresFriendDuelStore(connection),
        groups: groupRepository,
        teams: PostgresFriendDuelTeamStore(connection),
        strengths: PostgresFriendDuelStrengthReader(connection),
        starter: PostgresFriendDuelTeamStore(connection),
        clock: clock,
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      getFriendDuelRound: GetFriendDuelRound(
        room: GetFriendDuel(
          store: PostgresFriendDuelStore(connection),
          teams: PostgresFriendDuelTeamStore(connection),
          // NKtlg11b2 round
          ties: PostgresFriendDuelTieStore(connection),
          sheets: PostgresFriendDuelSheetReader(connection),
          groups: groupRepository,
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          clock: clock,
        ),
        picks: PostgresFriendDuelPickReader(connection),
        clock: clock,
      ),
      joinFriendDuel: JoinFriendDuel(
        groups: groupRepository,
        store: PostgresFriendDuelStore(connection),
        clock: clock,
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      leaveFriendDuel: LeaveFriendDuel(
        store: PostgresFriendDuelStore(connection),
        clock: clock,
      ),
      cancelFriendDuel: CancelFriendDuel(
        groups: groupRepository,
        store: PostgresFriendDuelStore(connection),
        clock: clock,
      ),
      // NKfdl20a
      // The owner's side of the friend duel rooms: the routes arrive with
      // fdl20b and fdl20c, behind the owner gate.
      listAllFriendDuels: ListAllFriendDuels(
        store: PostgresFriendDuelStore(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      reviewFriendDuel: ReviewFriendDuel(
        store: PostgresFriendDuelStore(connection),
        // NKtmd07
        teams: PostgresFriendDuelTeamStore(connection),
        // NKtlg13
        knockout: AdvanceFriendDuelKnockout(
          store: PostgresFriendDuelStore(connection),
          sheets: PostgresFriendDuelSheetReader(connection),
          teams: PostgresFriendDuelTeamStore(connection),
          ties: PostgresFriendDuelTieStore(connection),
          months: PostgresFriendDuelMonthReader(connection),
          clock: clock,
          ids: idGenerator,
        ),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        clock: clock,
      ),
      // NKtmd09c1
      // The team side of a team room: its routes arrive with tmd09c2 to
      // tmd09c4, behind the owners' `friend_duels` switch.
      openFriendDuelTeam: OpenFriendDuelTeam(
        groups: groupRepository,
        rooms: PostgresFriendDuelStore(connection),
        teams: PostgresFriendDuelTeamStore(connection),
        idGenerator: idGenerator,
        clock: clock,
      ),
      addFriendDuelTeamMember: AddFriendDuelTeamMember(
        groups: groupRepository,
        rooms: PostgresFriendDuelStore(connection),
        teams: PostgresFriendDuelTeamStore(connection),
        clock: clock,
      ),
      removeFriendDuelTeamMember: RemoveFriendDuelTeamMember(
        groups: groupRepository,
        rooms: PostgresFriendDuelStore(connection),
        teams: PostgresFriendDuelTeamStore(connection),
        clock: clock,
      ),
      // NKfdl21a
      // The owner suspends, resumes or deletes a room: the suspend route
      // arrives with fdl21a, resume and delete with fdl21b, behind the owner
      // gate.
      moderateFriendDuel: ModerateFriendDuel(
        store: PostgresFriendDuelStore(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        clock: clock,
      ),
      settleMatchDays: SettleMatchDays(
        store: PostgresMatchDaySettlementStore(connection),
      ),
      getMyH2hMonth: GetMyH2hMonth(
        league: GetMyH2hLeague(
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          sheets: h2hSheets,
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          clock: clock,
        ),
        rounds: PostgresH2hRoundStore(connection),
        clock: clock,
      ),
      getOwnerH2hCupPicks: GetOwnerH2hCupPicks(
        cups: PostgresH2hCupStore(connection),
        picks: PostgresH2hCupPickReader(connection),
        profiles: PostgresWeeklyLeagueProfileReader(connection),
        clock: clock,
      ),
      getH2hCupBoard: GetH2hCupBoard(
        cups: PostgresH2hCupStore(connection),
        picks: PostgresH2hCupPickReader(connection),
        profiles: PostgresWeeklyLeagueProfileReader(connection),
        clock: clock,
      ),
      getOwnerH2hCup: GetOwnerH2hCup(
        cups: PostgresH2hCupStore(connection),
        rounds: PostgresH2hRoundStore(connection),
        profiles: PostgresWeeklyLeagueProfileReader(connection),
        clock: clock,
      ),
      getMyH2hCup: GetMyH2hCup(
        cups: PostgresH2hCupStore(connection),
        profiles: PostgresWeeklyLeagueProfileReader(connection),
        clock: clock,
      ),
      getH2hEliteTables: GetH2hEliteTables(
        groups: AdminGetH2hGroups(
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          sheets: h2hSheets,
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          clock: clock,
        ),
      ),
      getMyH2hGroupRound: GetMyH2hGroupRound(
        league: GetMyH2hLeague(
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          sheets: h2hSheets,
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          clock: clock,
        ),
        sheets: h2hSheets,
      ),
      getMyH2hRound: GetMyH2hRound(
        league: GetMyH2hLeague(
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          sheets: h2hSheets,
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          clock: clock,
        ),
        fixtures: PostgresH2hRoundFixtureReader(connection),
        clock: clock,
      ),
      getMyH2hLeague: GetMyH2hLeague(
        leagues: PostgresH2hLeagueStore(connection),
        rounds: PostgresH2hRoundStore(connection),
        sheets: h2hSheets,
        profiles: PostgresWeeklyLeagueProfileReader(connection),
        clock: clock,
        vacancies: PostgresH2hVacancyStore(connection),
      ),
      listH2hRounds: ListH2hRounds(
        rounds: PostgresH2hRoundStore(connection),
        leagues: PostgresH2hLeagueStore(connection),
        clock: clock,
      ),
      approveH2hRound: ApproveH2hRound(
        rounds: PostgresH2hRoundStore(connection),
        idGenerator: idGenerator,
        clock: clock,
        controls: PostgresH2hControlStore(connection),
        // NK279: a day past the month's end joins a league still playing.
        leagues: PostgresH2hLeagueStore(connection),
        ownerSwitches: PostgresOwnerSwitches(connection),
      ),
      withdrawH2hRound: WithdrawH2hRound(
        rounds: PostgresH2hRoundStore(connection),
        controls: PostgresH2hControlStore(connection),
        clock: clock,
        idGenerator: idGenerator,
      ),
      startH2hPilot: StartH2hPilot(
        leagues: PostgresH2hLeagueStore(connection),
        source: PostgresH2hDrawSource(connection),
        idGenerator: idGenerator,
        clock: clock,
      ),
      runH2hRounds: RunH2hRounds(
        rounds: PostgresH2hRoundStore(connection),
        leagues: PostgresH2hLeagueStore(connection),
        idGenerator: idGenerator,
        controls: PostgresH2hControlStore(connection),
        turns: PostgresH2hTurnKeeper(connection),
        cups: env['NUKHBA_H2H_CUP'] != 'off' ? h2hJobCups : null,
        // NK279: off returns every day to its own month.
        cycleOverrun: env['NUKHBA_H2H_CYCLE_OVERRUN'] != 'off',
        ownerSwitches: PostgresOwnerSwitches(connection),
      ),
      closeH2hMonth: CloseH2hMonth(
        // h2h0030: judge the ended month at 00:00 Riyadh, so the next
        // draw shows before 00:30. An unsettled round still waits.
        grace: Duration.zero,
        leagues: PostgresH2hLeagueStore(connection),
        rounds: PostgresH2hRoundStore(connection),
        sheets: h2hSheets,
        outcomes: h2hSheets,
        events: PostgresGamificationEventSink(connection),
        idGenerator: idGenerator,
        controls: PostgresH2hControlStore(connection),
        cycleOverrun: env['NUKHBA_H2H_CYCLE_OVERRUN'] != 'off',
      ),
      drawH2hMonth: DrawH2hMonth(
        leagues: PostgresH2hLeagueStore(connection),
        rounds: PostgresH2hRoundStore(connection),
        sheets: PostgresH2hSheetReader(connection),
        source: PostgresH2hDrawSource(connection),
        idGenerator: idGenerator,
        controls: PostgresH2hControlStore(connection),
        waitingGroups: env['NUKHBA_H2H_NEWCOMERS'] != 'off',
      ),
      // No owner for the round and player reads (script 261, reversing
      // script 221): nobody, the owner admin included, reads a round's
      // opponents before the players do.
      h2hAdminDesk: H2hAdminDesk(
        groups: AdminGetH2hGroups(
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          sheets: h2hSheets,
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          clock: clock,
        ),
        groupRound: AdminGetH2hGroupRound(
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          sheets: h2hSheets,
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          clock: clock,
        ),
        player: AdminGetH2hPlayer(
          month: GetMyH2hMonth(
            league: GetMyH2hLeague(
              leagues: PostgresH2hLeagueStore(connection),
              rounds: PostgresH2hRoundStore(connection),
              sheets: h2hSheets,
              profiles: PostgresWeeklyLeagueProfileReader(connection),
              clock: clock,
            ),
            rounds: PostgresH2hRoundStore(connection),
            clock: clock,
          ),
        ),
        controls: AdminH2hControls(
          controls: PostgresH2hControlStore(connection),
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          reports: PostgresH2hMonthReportReader(connection),
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          runRounds: RunH2hRounds(
            rounds: PostgresH2hRoundStore(connection),
            leagues: PostgresH2hLeagueStore(connection),
            idGenerator: idGenerator,
            controls: PostgresH2hControlStore(connection),
            turns: PostgresH2hTurnKeeper(connection),
            cups: env['NUKHBA_H2H_CUP'] != 'off'
                ? PostgresH2hCupStore(connection)
                : null,
            cycleOverrun: env['NUKHBA_H2H_CYCLE_OVERRUN'] != 'off',
            ownerSwitches: PostgresOwnerSwitches(connection),
          ),
          // The same switches as runH2hAbsence and runH2hCup below: the
          // admin's manual run does what the scheduler does (audit 38).
          runAbsence: RunH2hAbsence(
            leagues: PostgresH2hLeagueStore(connection),
            rounds: PostgresH2hRoundStore(connection),
            sheets: h2hSheets,
            moves: PostgresH2hSeatMoveStore(connection),
            sender: pushSender,
            idGenerator: idGenerator,
            relegate: env['NUKHBA_H2H_ABSENCE_RELEGATION'] != 'off',
            // NK449c: the January 2027 rules.
            reserves: PostgresH2hReserveStore(connection),
            newcomers: PostgresH2hNewcomerStore(connection),
            outcomes: h2hSheetSource,
            vacancies: PostgresH2hVacancyStore(connection),
          ),
          runCup: RunH2hCup(
            cups: PostgresH2hCupStore(connection),
            rounds: PostgresH2hRoundStore(connection),
            leagues: PostgresH2hLeagueStore(connection),
            sheets: h2hSheets,
            idGenerator: idGenerator,
            controls: PostgresH2hControlStore(connection),
            enabled: env['NUKHBA_H2H_CUP'] != 'off',
            ownerSwitches: PostgresOwnerSwitches(connection),
          ),
          closeMonth: CloseH2hMonth(
            // h2h0030: the admin run-now closes at the same time.
            grace: Duration.zero,
            leagues: PostgresH2hLeagueStore(connection),
            rounds: PostgresH2hRoundStore(connection),
            sheets: h2hSheets,
            outcomes: h2hSheets,
            events: PostgresGamificationEventSink(connection),
            idGenerator: idGenerator,
            controls: PostgresH2hControlStore(connection),
            cycleOverrun: env['NUKHBA_H2H_CYCLE_OVERRUN'] != 'off',
          ),
          drawMonth: DrawH2hMonth(
            leagues: PostgresH2hLeagueStore(connection),
            rounds: PostgresH2hRoundStore(connection),
            sheets: PostgresH2hSheetReader(connection),
            source: PostgresH2hDrawSource(connection),
            idGenerator: idGenerator,
            controls: PostgresH2hControlStore(connection),
          ),
          idGenerator: idGenerator,
          clock: clock,
          // NKSEC12C_02: the league's settings are the owner's alone.
          owners: OwnerInbox(
            owners: PostgresOwnerRegistry(connection),
            announcements: announcementRepository,
            notify: CreateNotification(
              notifications: notificationRepository,
              idGenerator: idGenerator,
              clock: clock,
            ),
            idGenerator: idGenerator,
            clock: clock,
          ),
        ),
      ),
      runH2hAbsence: RunH2hAbsence(
        leagues: PostgresH2hLeagueStore(connection),
        rounds: PostgresH2hRoundStore(connection),
        sheets: h2hSheets,
        // egr06: reads a finished round once.
        moves: h2hJobMoves,
        sender: pushSender,
        idGenerator: idGenerator,
        relegate: env['NUKHBA_H2H_ABSENCE_RELEGATION'] != 'off',
        // NK449c: the January 2027 rules.
        reserves: PostgresH2hReserveStore(connection),
        newcomers: PostgresH2hNewcomerStore(connection),
        outcomes: h2hSheetSource,
        // NK278: from December 2026 absence counts in every group.
        vacancies: PostgresH2hVacancyStore(connection),
      ),
      runH2hCup: RunH2hCup(
        cups: h2hJobCups,
        rounds: PostgresH2hRoundStore(connection),
        leagues: PostgresH2hLeagueStore(connection),
        sheets: h2hSheets,
        idGenerator: idGenerator,
        controls: PostgresH2hControlStore(connection),
        enabled: env['NUKHBA_H2H_CUP'] != 'off',
        ownerSwitches: PostgresOwnerSwitches(connection),
      ),
      seatH2hNewcomers: SeatH2hNewcomers(
        newcomers: PostgresH2hNewcomerStore(connection),
        leagues: PostgresH2hLeagueStore(connection),
        rounds: PostgresH2hRoundStore(connection),
        idGenerator: idGenerator,
        enabled: env['NUKHBA_H2H_NEWCOMERS'] != 'off',
      ),
      h2hAbsenceDesk: AdminH2hAbsence(
        leagues: PostgresH2hLeagueStore(connection),
        rounds: PostgresH2hRoundStore(connection),
        sheets: h2hSheets,
        moves: PostgresH2hSeatMoveStore(connection),
        profiles: PostgresWeeklyLeagueProfileReader(connection),
        sender: pushSender,
        idGenerator: idGenerator,
        clock: clock,
        // NKSEC12B_02: a relegation by hand is the owner's alone.
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      listH2hInactive: ListH2hInactive(
        reader: PostgresH2hInactiveReader(connection),
        clock: clock,
      ),
      addH2hGroups: AddH2hGroups(
        leagues: PostgresH2hLeagueStore(connection),
        extension: PostgresH2hGroupExtension(connection),
        controls: PostgresH2hControlStore(connection),
        idGenerator: idGenerator,
        clock: clock,
      ),
      evaluateBadges: EvaluateBadges(
        progress: PostgresBadgeProgressReader(connection),
        events: PostgresGamificationEventSink(connection),
        idGenerator: idGenerator,
      ),
      providerSyncMode: providerSyncMode,
      syncProviderFixtures: syncProviderFixtures,
      syncProviderResults: syncProviderResults,
      listResultExceptions: ListResultExceptions(board: resultExceptions),
      liveScoreBoard: liveScoreBoard,
      refreshLiveScores: refreshLiveScores,
      correctLiveScore: AdminCorrectLiveScore(
        providerScores: providerLiveScores,
        corrections: liveScoreCorrections,
        clock: clock,
        journal: liveScoreCorrectionJournal,
        onJournalError: (error) {
          // ignore: avoid_print
          print(
            '[live-score-corrections] not kept: '
            '${error.code} ${error.message}',
          );
        },
      ),
      syncMatchDetails: syncMatchDetails,
      getMatchDetails: GetMatchDetails(store: matchDetailsStore),
      // The same two steps every result recorder runs after the write,
      // as the service principal the provider sync already uses. Both are
      // idempotent, so a fixture scored twice converges on the same rows.
      rescoreUnscoredResults: RescoreUnscoredResults(
        finder: PostgresUnscoredResultFinder(connection),
        rescore: rescoreFixture,
      ),
      registerDeviceToken: RegisterDeviceToken(
        deviceTokens: deviceTokenRepository,
      ),
      deleteMyAccount: DeleteMyAccount(
        accounts: PostgresAccountDeletion(
          connection,
          onDeleted: directory.forget,
          images: supportImages,
        ),
      ),
      createCompetition: CreateCompetition(
        repository: competitionRepository,
        idGenerator: idGenerator,
      ),
      startSeason: StartSeason(
        repository: competitionRepository,
        idGenerator: idGenerator,
      ),
      linkFixtureToRound: LinkFixtureToRound(competitionRepository),
      removeFixtureFromRound: RemoveFixtureFromRound(
        competitionRepository: competitionRepository,
        fixtureResultRepository: fixtureResultRepository,
      ),
      joinCompetition: JoinCompetition(
        repository: competitionRepository,
        idGenerator: idGenerator,
        clock: clock,
      ),
      // Read-only Competition-browse query use-cases (BLOCKER FA-1): every one
      // reuses the same `competitionRepository` as the write commands (its new
      // list reads are strictly additive — DEFECT FA-2 closed). No side effect,
      // no points, no new infrastructure.
      getCompetition: GetCompetition(repository: competitionRepository),
      getRound: GetRound(repository: competitionRepository),
      listCompetitions: ListCompetitions(repository: competitionRepository),
      listMonthlySeasons: ListMonthlySeasons(repository: competitionRepository),
      listCompetitionSeasons: ListCompetitionSeasons(
        repository: competitionRepository,
      ),
      getCurrentSeason: GetCurrentSeason(
        repository: competitionRepository,
        clock: clock,
      ),
      listSeasonRounds: ListSeasonRounds(repository: competitionRepository),
      browseRoundFixtures: BrowseRoundFixtures(
        competitionRepository: competitionRepository,
        fixtureScheduleRepository: fixtureScheduleRepository,
      ),
      browseSeasonFixtures: BrowseSeasonFixtures(
        fixturePredictionRepository: fixturePredictionRepository,
        fixtureScheduleRepository: fixtureScheduleRepository,
      ),
      // Through the read caches, so a link or unlink drops the season's
      // cached fixture list at once (script 192).
      linkFixtureToSeason: LinkFixtureToSeason(
        competitionRepository: competitionRepository,
        fixturePredictionRepository: fixturePredictionReads,
      ),
      removeFixtureFromSeason: RemoveFixtureFromSeason(
        competitionRepository: competitionRepository,
        fixturePredictionRepository: fixturePredictionReads,
        fixtureResultRepository: fixtureResultRepository,
      ),
      // Read again every 2 minutes per open feed while a match is on: the
      // season's fixtures and results come from the read caches (138).
      listCurrentMonthFixtures: ListCurrentMonthFixtures(
        competitionRepository: competitionRepository,
        fixturePredictionRepository: fixturePredictionReads,
        fixtureScheduleRepository: fixtureScheduleRepository,
        clock: clock,
        predictionTallyReader: fixturePredictionTallyReader,
        resultRepository: fixtureResultReads,
      ),
      submitPrediction: SubmitPrediction(
        predictionRepository: predictionRepository,
        competitionRepository: competitionRepository,
        fixtureScheduleRepository: fixtureScheduleRepository,
        idGenerator: idGenerator,
        clock: clock,
      ),
      submitFixturePrediction: submitFixturePrediction,
      getMyPrediction: GetMyPrediction(
        predictionRepository: predictionRepository,
        competitionRepository: competitionRepository,
      ),
      listRoundPredictions: ListRoundPredictions(
        predictionRepository: predictionRepository,
        competitionRepository: competitionRepository,
      ),
      // Through the result reads, so the feed and the boards show a new or
      // corrected result on their next read (script 155).
      recordFixtureResult: RecordFixtureResult(
        resultRepository: fixtureResultReads,
        fixtureScheduleRepository: fixtureScheduleRepository,
        clock: clock,
        auditRecorder: auditRecorder,
        // NKSEC04C_02: a crowned month's result is for an owner seat (sec04).
        monthFreeze: PostgresFixtureMonthFreeze(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // A match already on the schedule (the sync's or an admin's) is
      // refused, so one match never shows twice (batch 138).
      registerFixtureSchedule: RegisterFixtureSchedule(
        repository: fixtureScheduleRepository,
        idGenerator: idGenerator,
        sameMatchFinder: PostgresSameMatchFinder(connection),
        // Both teams from the catalog for a match that is not a test
        // (script 93): a name the list does not know hides a second copy.
        requireTeamIds: true,
      ),
      correctFixtureSchedule: CorrectFixtureSchedule(
        fixtureScheduleRepository,
        auditRecorder: auditRecorder,
        clock: clock,
        // A kickoff brought forward after the result scores it again (C-03).
        rescoreEarlierKickoff: rescoreEarlierKickoff,
        // A hidden fixture without a result may be put back (script 427).
        resultRepository: fixtureResultRepository,
        requireTeamIds: true,
      ),
      scoreFixture: ScoreFixture(
        fixturePredictionRepository: fixturePredictionRepository,
        resultRepository: fixtureResultRepository,
        scoreRepository: fixtureScoreRepository,
        rulesetProvider: rulesetProvider,
        // Hidden and test fixtures are not scored (migration 0098).
        fixtureScheduleRepository: fixtureScheduleRepository,
        // A suspended account takes no sole exact bonus (2026-11-01).
        suspendedPredictors: suspendedPredictors,
        // The exact-hit announcement rides the same proven transport as the
        // daily reminder: same FCM sender, same device_tokens table. With no
        // service account configured `pushSender` is the no-op, so scoring
        // still works and simply says nothing.
        winnerNotifier: NotifyFixtureWinners(
          announcements: PostgresScoreAnnouncementRepository(connection),
          sender: pushSender,
          create: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          queue: notificationQueue,
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      adminGetParticipantDisplayNames: AdminGetParticipantDisplayNames(
        participantReader: participantReader,
      ),
      readParticipantLedger: ReadParticipantLedger(
        participantReader: participantReader,
        ledgerRepository: ledgerRepository,
      ),
      getSeasonLeaderboard: GetSeasonLeaderboard(
        leaderboardRepository: leaderboardRepository,
        competitionRepository: competitionRepository,
      ),
      listMySeasonRecords: ListMySeasonRecords(
        leaderboardRepository: leaderboardRepository,
      ),
      getSeasonFixtureLeaderboard: GetSeasonFixtureLeaderboard(
        competitionRepository: competitionRepository,
        fixturePredictionRepository: fixturePredictionReads,
        fixtureTotalsReader: fixtureTotals,
        fixtureScheduleRepository: fixtureScheduleRepository,
        participantReader: participantReader, // already built (Ledger slice)
        rankSnapshotReader: rankSnapshots,
      ),
      getFixtureScores: GetFixtureScores(
        competitionRepository: competitionRepository,
        fixturePredictionRepository: fixturePredictionReads,
        fixtureScoreRepository: fixtureScoreRepository,
        offBoard: offBoardParticipants,
      ),
      getFixtureResult: GetFixtureResult(results: fixtureResultReads),
      getFixturePredictionDistribution: GetFixturePredictionDistribution(
        fixturePredictionRepository: fixturePredictionReads,
        // Hidden and test fixtures are refused, as in the feed (M-3).
        fixtureScheduleRepository: fixtureScheduleRepository,
      ),
      listFixturePredictions: predictionReveal,
      listPredictionReactions: ListPredictionReactions(
        reveal: predictionReveal,
        reactions: predictionReactions,
      ),
      listMyPredictionReactors: ListMyPredictionReactors(
        reveal: predictionReveal,
        competition: competitionRepository,
        reactions: predictionReactions,
        participants: participantReader,
        offBoard: offBoardParticipants,
      ),
      getPredictionsBoard: GetPredictionsBoard(
        reveal: predictionReveal,
        scores: fixtureScoreRepository,
        results: fixtureResultReads,
        reactions: predictionReactions,
      ),
      reactToPrediction: ReactToPrediction(
        reveal: predictionReveal,
        competition: competitionRepository,
        reactions: predictionReactions,
        notify: CreateNotification(
          notifications: notificationRepository,
          idGenerator: idGenerator,
          clock: clock,
        ),
        idGenerator: idGenerator,
        clock: clock,
      ),
      removePredictionReaction: RemovePredictionReaction(
        reveal: predictionReveal,
        reactions: predictionReactions,
      ),
      // Read every minute by each player watching it (script 138): the
      // season's fixtures and the in-play predictions, frozen at kickoff,
      // come from the read cache. Results stay direct: a recorded one must
      // leave the live line the moment it is on the board.
      getLiveStanding: GetLiveStanding(
        competition: competitionRepository,
        fixturePredictions: fixturePredictionReads,
        totals: fixtureTotals,
        results: fixtureResultRepository,
        rulesets: rulesetProvider,
        liveScores: liveScoreBoard,
        // The kickoff decides the sole exact bonus (script 159).
        schedules: fixtureScheduleRepository,
        // A suspended account is not counted live (2026-11-01).
        suspendedPredictors: suspendedPredictors,
      ),
      adminGetFixtureScores: AdminGetFixtureScores(
        fixtureScoreRepository: fixtureScoreRepository,
      ),
      adminCountFixtureScores: AdminCountFixtureScores(
        counter: PostgresFixtureScoreCounter(connection),
      ),
      adminViewPlayerPoints: AdminViewPlayerPoints(
        reader: PostgresPlayerPointsReader(connection),
        auditRecorder: auditRecorder,
      ),
      // The club added empties the in-process catalog cache, so the next
      // GET /teams carries it (script 91).
      adminAddTeam: AdminAddTeam(
        writer: CacheClearingTeamCatalogWriter(
          PostgresTeamCatalogWriter(connection),
          teamRepository,
        ),
        auditRecorder: auditRecorder,
      ),
      // GET /leagues reads the table directly (no cache): the league
      // added is in the next read (script 139).
      adminAddLeague: AdminAddLeague(
        writer: PostgresLeagueCatalogWriter(connection),
        auditRecorder: auditRecorder,
      ),
      // The support chat (script 165, migration 0187): one repository for
      // both sides; the push after a message goes to the admins' or the
      // player's phones.
      sendSupportMessage: SendSupportMessage(chats: supportChats, clock: clock),
      h2hChat: H2hChat(
        chats: PostgresH2hChatRepository(connection),
        clock: clock,
      ),
      getMySupportThread: GetMySupportThread(chats: supportChats),
      markMySupportRead: MarkMySupportRead(chats: supportChats, clock: clock),
      getMySupportUnread: GetMySupportUnread(chats: supportChats),
      adminGetSupportInbox: AdminGetSupportInbox(chats: supportChats),
      adminGetSupportConversation: AdminGetSupportConversation(
        chats: supportChats,
      ),
      adminReplySupport: AdminReplySupport(chats: supportChats, clock: clock),
      adminMarkSupportRead: AdminMarkSupportRead(
        chats: supportChats,
        clock: clock,
      ),
      adminSetSupportStatus: AdminSetSupportStatus(
        chats: supportChats,
        clock: clock,
      ),
      notifySupportMessage: NotifySupportMessage(
        chats: supportChats,
        admins: PostgresAdminPushTargetReader(connection),
        sender: pushSender,
      ),
      // Pictures in the support chat (script 168, migration 0188).
      sendSupportImage: SendSupportImage(images: supportChats, clock: clock),
      getMySupportImage: GetMySupportImage(images: supportChats),
      adminReplySupportImage: AdminReplySupportImage(
        images: supportChats,
        clock: clock,
      ),
      adminGetSupportImage: AdminGetSupportImage(images: supportChats),
      getHallOfFame: GetHallOfFame(
        leaderboardRepository: leaderboardRepository,
      ),
      getSportingSeasonLeaderboard: GetSportingSeasonLeaderboard(
        reader: CachedSportingSeasonStandingsReader(
          PostgresSportingSeasonStandingsReader(connection),
        ),
        clock: clock,
      ),
      createGroup: CreateGroup(
        repository: groupRepository,
        idGenerator: idGenerator,
        inviteCodeGenerator: inviteCodeGenerator,
        clock: clock,
      ),
      getGroup: GetGroup(repository: groupRepository),
      joinGroupByInvite: JoinGroupByInvite(
        repository: groupRepository,
        idGenerator: idGenerator,
        clock: clock,
      ),
      inviteToGroup: InviteToGroup(
        groups: groupRepository,
        invitations: PostgresGroupInvitationRepository(connection),
        notify: CreateNotification(
          notifications: notificationRepository,
          idGenerator: idGenerator,
          clock: clock,
        ),
        sender: pushSender,
        idGenerator: idGenerator,
        clock: clock,
      ),
      respondToGroupInvitation: RespondToGroupInvitation(
        invitations: PostgresGroupInvitationRepository(connection),
        groups: groupRepository,
        join: JoinGroupByInvite(
          repository: groupRepository,
          idGenerator: idGenerator,
          clock: clock,
        ),
        clock: clock,
      ),
      listMyGroupInvitations: ListMyGroupInvitations(
        invitations: PostgresGroupInvitationRepository(connection),
      ),
      renameGroup: RenameGroup(repository: groupRepository),
      changeGroupSystem: ChangeGroupSystem(
        repository: groupRepository,
        clock: clock,
      ),
      regenerateInvite: RegenerateInvite(
        repository: groupRepository,
        inviteCodeGenerator: inviteCodeGenerator,
      ),
      leaveGroup: LeaveGroup(groups: groupRepository, roster: groupRepository),
      removeGroupMember: RemoveGroupMember(
        groups: groupRepository,
        roster: groupRepository,
      ),
      deleteGroup: DeleteGroup(
        groups: groupRepository,
        roster: groupRepository,
      ),
      // The roster carries each member's name (batch 141).
      listGroupMembers: ListGroupMembers(
        repository: groupRepository,
        roster: groupRepository,
      ),
      listMyGroups: ListMyGroups(repository: groupRepository),
      getGroupLeaderboard: GetGroupLeaderboard(
        repository: groupRepository,
        standingsReader: groupRepository,
      ),
      getGroupMonthBoard: GetGroupMonthBoard(
        groups: groupRepository,
        competition: competitionRepository,
        fixturePredictions: fixturePredictionReads,
        totals: fixtureTotals,
        participants: participantReader,
        // sqd07: a day's window reads the kickoffs.
        schedules: fixtureScheduleRepository,
        // One read for the members' participants (audit L-40).
        roster: groupRepository,
      ),
      // sqd06: the same cached week readers as the week board, so a
      // group's board reads no new query and never disagrees with it.
      getGroupWeekBoard: GetGroupWeekBoard(
        groups: groupRepository,
        weekFixtureReader: weekFixtures,
        weekTotalsReader: weekTotals,
        participantReader: participantReader,
      ),
      // sqd08e: the daily duels of a `duels` group -- the day and
      // the cycle standings for its members, and the sweep that
      // writes the decided days. The points come from the same
      // week readers the boards read.
      getGroupDuelDay: GetGroupDuelDay(
        groups: groupRepository,
        days: PostgresGroupDuelDayReader(connection),
        roster: groupRepository,
        store: PostgresGroupDuelStore(connection), // NKsqd10n4
        fixtureReader: weekFixtures,
        switches: PostgresOwnerSwitches(connection),
        settlementReader: PostgresFixtureSettlementReader(
          connection,
        ), // NKsqd10q4
        totalsReader: weekTotals,
      ),
      getGroupDuelStandings: GetGroupDuelStandings(
        groups: groupRepository,
        cycles: PostgresGroupDuelCycleReader(connection),
        roster: groupRepository,
      ),
      settleGroupDuels: SettleGroupDuels(
        directory: PostgresGroupDuelDirectory(connection),
        switches: PostgresOwnerSwitches(connection),
        settle: SettleGroupDuel(
          groups: groupRepository,
          store: PostgresGroupDuelStore(connection),
          fixtureReader: weekFixtures,
          settlementReader: PostgresFixtureSettlementReader(connection),
          totalsReader: weekTotals,
          idGenerator: idGenerator,
        ),
      ).call,
      reactToRound: ReactToRound(
        reactions: reactionRepository,
        groups: groupRepository,
        idGenerator: idGenerator,
        clock: clock,
      ),
      removeReaction: RemoveReaction(
        reactions: reactionRepository,
        groups: groupRepository,
      ),
      listRoundReactions: ListRoundReactions(
        reactions: reactionRepository,
        groups: groupRepository,
      ),
      postFixtureToLedger: PostFixtureToLedger(
        fixtureScoreRepository: fixtureScoreRepository,
        fixtureLedgerRepository: fixtureLedgerRepository,
        idGenerator: idGenerator,
        clock: clock,
        // A test fixture posts nothing (migration 0098).
        fixtureScheduleRepository: fixtureScheduleRepository,
      ),
      reactToFixture: ReactToFixture(
        reactions: fixtureReactionRepository,
        groups: groupRepository,
        idGenerator: idGenerator,
        clock: clock,
      ),
      removeFixtureReaction: RemoveFixtureReaction(
        reactions: fixtureReactionRepository,
        groups: groupRepository,
      ),
      listFixtureReactions: ListFixtureReactions(
        reactions: fixtureReactionRepository,
        groups: groupRepository,
      ),
      searchGroupInvitees: SearchGroupInvitees(
        players: PostgresInviteeDirectory(connection),
      ),
      getGroupActivityFeed: GetGroupActivityFeed(
        feed: activityFeedReader,
        groups: groupRepository,
      ),
      listMyNotifications: ListMyNotifications(
        notifications: notificationRepository,
      ),
      listMyNotificationFeed: ListMyNotificationFeed(
        list: ListMyNotifications(notifications: notificationRepository),
        announcements: announcementRepository,
        profiles: PostgresWeeklyLeagueProfileReader(connection),
      ),
      publishAnnouncement: PublishAnnouncement(
        announcements: announcementRepository,
        create: CreateNotification(
          notifications: notificationRepository,
          idGenerator: idGenerator,
          clock: clock,
        ),
        // Same transport as the reminder and the exact-hit announcement: with
        // no service account configured this is the no-op sender, so the
        // broadcast still lands in every inbox and simply rings nothing.
        sender: pushSender,
        idGenerator: idGenerator,
        clock: clock,
        queue: notificationQueue,
      ),
      // The admins' announcements held for an owner seat, and the owners'
      // review of them (script 290, migration 0220).
      submitAnnouncement: SubmitAnnouncement(
        publish: PublishAnnouncement(
          announcements: announcementRepository,
          create: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          sender: pushSender,
          idGenerator: idGenerator,
          clock: clock,
          queue: notificationQueue,
        ),
        requests: PostgresAnnouncementRequestStore(connection),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        idGenerator: idGenerator,
        clock: clock,
      ),
      ownerAnnouncementReview: OwnerAnnouncementReview(
        requests: PostgresAnnouncementRequestStore(connection),
        publish: PublishAnnouncement(
          announcements: announcementRepository,
          create: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          sender: pushSender,
          idGenerator: idGenerator,
          clock: clock,
          queue: notificationQueue,
        ),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      getUnreadCount: GetUnreadCount(notifications: notificationRepository),
      markNotificationRead: MarkNotificationRead(
        notifications: notificationRepository,
        clock: clock,
      ),
      markAllNotificationsRead: MarkAllNotificationsRead(
        notifications: notificationRepository,
        clock: clock,
      ),
      suspendUser: SuspendUser(
        users: userAdminRepository,
        auditRecorder: auditRecorder,
      ),
      reinstateUser: ReinstateUser(
        users: userAdminRepository,
        auditRecorder: auditRecorder,
      ),
      // NKSEC06C_04: an owner seat searches e-mail by a part, nobody else.
      listUsers: ListUsers(
        users: userAdminRepository,
        emailAccess: AdminEmailAccess(
          owners: OwnerInbox(
            owners: PostgresOwnerRegistry(connection),
            announcements: announcementRepository,
            notify: CreateNotification(
              notifications: notificationRepository,
              idGenerator: idGenerator,
              clock: clock,
            ),
            idGenerator: idGenerator,
            clock: clock,
          ),
        ),
      ),
      adminGetUserStats: AdminGetUserStats(users: userAdminRepository),
      // Through the cached directory, so the renamed player's next
      // request already sees the new name.
      adminRenameUser: AdminRenameUser(
        userDirectory: directory,
        auditRecorder: auditRecorder,
        // NKSEC05B_03
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
      ),
      // Every change drops the schedule cache, so the feed stops (or
      // starts) showing the fixture on its very next read.
      adminSetFixturesHidden: AdminSetFixturesHidden(
        store: PostgresFixtureVisibilityStore(
          connection,
          onChanged: forgetSchedules,
        ),
        auditRecorder: auditRecorder,
        // A hidden match's double is free again (migration 0172): whoever
        // doubled it is told, over the exact-hit announcement's transport.
        notifyDoubleReleased: NotifyDoubleReleased(
          schedules: fixtureScheduleRepository,
          predictions: fixturePredictionRepository,
          targets: PostgresScoreAnnouncementRepository(connection),
          sender: pushSender,
          create: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          clock: clock,
        ),
      ),
      adminListDuplicateNames: AdminListDuplicateNames(
        names: PostgresDuplicateNameReader(connection),
      ),
      adminListFixtureCopies: AdminListFixtureCopies(
        merger: PostgresFixtureMerger(connection),
      ),
      // A merge hides the copy: the schedule cache drops it, and the kept
      // copy is scored again through the sweep's own path (script 95).
      adminMergeFixtureCopies: AdminMergeFixtureCopies(
        merger: PostgresFixtureMerger(
          connection,
          onChanged: () {
            forgetSchedules();
            predictionHistory.forget();
            fixturePredictionTallyReader.forget();
            fixturePredictionReads.forget();
            myFixtureScoreReader.forget();
            h2hSheets.forget();
          },
        ),
        rescore: rescoreFixture,
      ),
      listAuditLog: ListAuditLog(auditLog: auditLogRepository),
      viewParticipantLedger: ViewParticipantLedger(
        participantReader: participantReader, // already built (Ledger slice)
        ledgerRepository: ledgerRepository, // already built (Ledger slice)
        auditRecorder: auditRecorder,
      ),
      // NK429: the owner's one-player export over the ports this slice
      // already reads; one player a request, audited before served.
      exportPlayerDetails: ExportPlayerDetails(
        users: userAdminRepository, // already built
        participantUser: PostgresPlayerExportReader(
          connection,
        ).userOfParticipant,
        source: ReadPlayerExport(
          player: PostgresPlayerExportReader(connection).playerOf,
          months: PostgresPlayerExportReader(connection).monthsOf,
          roomsOf: PostgresPlayerExportReader(connection).roomsOf,
          seasons: () => competitionRepository.listMonthlySeasons(),
          leagues: PostgresH2hLeagueStore(connection),
          rounds: PostgresH2hRoundStore(connection),
          sheets: h2hSheets, // already built (H2h slice)
          moves: PostgresH2hSeatMoveStore(connection),
          profiles: PostgresWeeklyLeagueProfileReader(connection),
          points: PostgresPlayerPointsReader(connection),
          duelSheets: PostgresFriendDuelSheetReader(connection),
        ),
        owners: OwnerInbox(
          owners: PostgresOwnerRegistry(connection),
          announcements: announcementRepository,
          notify: CreateNotification(
            notifications: notificationRepository,
            idGenerator: idGenerator,
            clock: clock,
          ),
          idGenerator: idGenerator,
          clock: clock,
        ),
        auditRecorder: auditRecorder,
      ),
      exportFonts: PlayerExportFonts.load(_exportFontsDir),
      adminListRoundPredictions: AdminListRoundPredictions(
        competitionRepository: competitionRepository, // already built
        predictionRepository: predictionRepository, // already built
        auditRecorder: auditRecorder,
      ),
      // Sealed until kickoff for the admins too (script 261).
      adminListFixturePredictions: AdminListFixturePredictions(
        fixturePredictionRepository:
            fixturePredictionRepository, // already built
        fixtureScheduleRepository: fixtureScheduleRepository,
        auditRecorder: auditRecorder,
        clock: clock,
      ),
      adminGetUserFixturePredictions: AdminGetUserFixturePredictions(
        userAdminRepository: userAdminRepository,
        fixturePredictionRepository: fixturePredictionRepository,
        fixtureScheduleRepository: fixtureScheduleRepository,
        fixtureResultRepository: fixtureResultRepository,
        fixtureScoreRepository: fixtureScoreRepository,
        auditRecorder: auditRecorder,
        clock: clock,
      ),
      // One query for every card and history row (migration 0171), in
      // place of a scores request per match (script 75).
      listMyFixtureScores: ListMyFixtureScores(reader: myFixtureScoreReader),
      listMyFixturePredictions: ListMyFixturePredictions(
        fixturePredictionRepository: predictionHistory,
        // A hidden fixture's prediction waits out of sight (migration 0098).
        fixtureScheduleRepository: fixtureScheduleRepository,
      ),
      listMyActiveSeasons: ListMyActiveSeasons(
        competitionRepository: competitionRepository,
        clock: clock,
      ),
      listTeams: ListTeams(repository: teamRepository),
      listLeagues: ListLeagues(
        repository: PostgresLeagueRepository(connection),
      ),
    );
  }

  /// Unwraps a config [Result], throwing a fatal [StateError] on failure so the
  /// process refuses to start with invalid configuration (fail-fast).
  static T _require<T>(Result<T> result, String what) => switch (result) {
    Ok<T>(:final value) => value,
    Err<T>(:final error) => throw StateError('Invalid $what: $error'),
  };

  /// Graceful shutdown hook. A no-op for test roots, which own no resources.
  Future<void> dispose() async {
    _jwksClient?.close();
    await _connection?.close();
  }

  /// Cached bootstrap future for the running process.
  ///
  /// We cache the *Future*, not the resolved instance, so that concurrent
  /// callers awaiting [instance] before the first bootstrap completes all
  /// share the single in-flight bootstrap rather than triggering a race that
  /// opens multiple connection pools.
  static Future<CompositionRoot>? _instanceFuture;

  /// Returns the process-wide root, building it once on first access.
  ///
  /// A *failed* bootstrap is deliberately not kept: `??=` cached the rejected
  /// Future, so one bad moment at startup (the pooler briefly unreachable, a
  /// slow JWKS warm-up) poisoned every later request with the same error and
  /// nothing short of a container restart could clear it. Concurrent callers
  /// still share one in-flight attempt; only a failure reopens the door.
  static Future<CompositionRoot> instance() {
    final cached = _instanceFuture;
    if (cached != null) return cached;
    late final Future<CompositionRoot> attempt;
    attempt = bootstrap(Platform.environment).catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      if (identical(_instanceFuture, attempt)) {
        _instanceFuture = null;
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
    _instanceFuture = attempt;
    return attempt;
  }

  /// Resets the cached root. Intended for tests and controlled shutdown; not
  /// used on the request hot path.
  static Future<void> reset() async {
    final existing = _instanceFuture;
    _instanceFuture = null;
    if (existing != null) {
      final root = await existing;
      await root.dispose();
    }
  }
}

/// Backs an "absent" [AdminViewPlayerPoints]: throws if a test reaches the
/// player's points it never wired.
final class _UnwiredPlayerPointsReader implements PlayerPointsReader {
  @override
  Future<Result<PlayerMonthPoints>> pointsOf({
    required UserId user,
    required SeasonId season,
  }) => throw StateError(
    'AdminViewPlayerPoints was not wired into this test root',
  );
}

/// Backs an "absent" [AdminAddTeam]: throws if a test reaches the catalog
/// write it never wired.
final class _UnwiredTeamCatalogWriter implements TeamCatalogWriter {
  @override
  Future<Result<TeamAddition>> add({
    required String name,
    required LeagueRef? leagueId,
  }) => throw StateError('AdminAddTeam was not wired into this test root');
}

/// Backs an "absent" [AdminAddLeague]: throws if a test reaches the league
/// catalog write it never wired.
final class _UnwiredLeagueCatalogWriter implements LeagueCatalogWriter {
  @override
  Future<Result<LeagueAddition>> add({required String name}) =>
      throw StateError('AdminAddLeague was not wired into this test root');
}

/// Backs the "absent" support picture use-cases: throws if a test reaches
/// a picture slice it never wired (script 168).
final class _UnwiredSupportImageRepository implements SupportImageRepository {
  static Never _unwired() =>
      throw StateError('Support pictures were not wired into this test root');

  @override
  Future<Result<SupportMessageStored>> addPlayerImage({
    required UserId playerId,
    required SupportImage image,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<SupportMessageStored>> addSupportImage({
    required SupportConversationId conversationId,
    required UserId adminId,
    required SupportImage image,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<SupportImage?>> playerImage({
    required UserId playerId,
    required int messageId,
  }) => _unwired();

  @override
  Future<Result<SupportImage?>> conversationImage({
    required SupportConversationId conversationId,
    required int messageId,
  }) => _unwired();
}

/// Backs the "absent" group chat (script 281): throws if a test reaches the
/// chat it never wired.
final class _UnwiredH2hChatRepository implements H2hChatRepository {
  static Never _unwired() =>
      throw StateError('The group chat was not wired into this test root');

  @override
  Future<Result<H2hChatPage>> page({
    required UserId playerId,
    required int? afterId,
    required int limit,
  }) => _unwired();

  @override
  Future<Result<H2hChatMessage>> send({
    required UserId playerId,
    required H2hChatBody body,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<void>> markRead({
    required UserId playerId,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<void>> acceptRules({
    required UserId playerId,
    required DateTime at,
  }) => _unwired();
}

/// Backs the "absent" support chat use-cases: throws if a test reaches a
/// support slice it never wired (script 165).
final class _UnwiredSupportChatRepository implements SupportChatRepository {
  static Never _unwired() =>
      throw StateError('The support chat was not wired into this test root');

  @override
  Future<Result<SupportMessageStored>> addPlayerMessage({
    required UserId playerId,
    required SupportMessageBody body,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<SupportMessageStored>> addSupportReply({
    required SupportConversationId conversationId,
    required UserId adminId,
    required SupportMessageBody body,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<SupportThread>> playerThread({
    required UserId playerId,
    required int? beforeId,
    required int limit,
  }) => _unwired();

  @override
  Future<Result<SupportThread>> conversationThread({
    required SupportConversationId conversationId,
    required int? beforeId,
    required int limit,
  }) => _unwired();

  @override
  Future<Result<int>> markReadByPlayer({
    required UserId playerId,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<int>> markReadBySupport({
    required SupportConversationId conversationId,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<int>> playerUnread(UserId playerId) => _unwired();

  @override
  Future<Result<SupportInbox>> inbox({
    required SupportInboxFilter filter,
    required String search,
    required int limit,
  }) => _unwired();

  @override
  Future<Result<SupportConversationSummary>> conversation(
    SupportConversationId conversationId,
  ) => _unwired();

  @override
  Future<Result<void>> setStatus({
    required SupportConversationId conversationId,
    required SupportConversationStatus status,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<List<String>>> playerPushTokens(
    SupportConversationId conversationId,
  ) => _unwired();
}

/// Backs an "absent" [AdminCountFixtureScores]: throws if a test reaches
/// the counted-fixtures read it never wired.
final class _UnwiredFixtureScoreCounter implements FixtureScoreCounter {
  @override
  Future<Result<Map<String, int>>> countByFixtures(List<FixtureRef> fixtures) =>
      throw StateError(
        'AdminCountFixtureScores was not wired into this test root',
      );
}

/// Backs an "absent" [CheckHealth] in [CompositionRoot.forTesting]: throws if a
/// test reaches a health slice it never wired.
final class _UnwiredHealthRepository implements HealthRepository {
  @override
  Future<Result<bool>> pingDatabase() =>
      throw StateError('CheckHealth was not wired into this test root');
}

/// Backs an "absent" [GetLatestBuild] in [CompositionRoot.forTesting]: throws
/// if a test reaches the update-check slice it never wired.
final class _UnwiredBuildInfoRepository implements BuildInfoRepository {
  @override
  Future<Result<LatestBuild>> fetchLatest() =>
      throw StateError('GetLatestBuild was not wired into this test root');
}

/// Backs the default [RefuseRetiredBuild] of [CompositionRoot.forTesting]:
/// nobody is on a retired build.
final class _NoRetiredPlayers implements RetiredBuildReader {
  const _NoRetiredPlayers();

  @override
  Future<Result<Set<UserId>>> playersOnBuildsBefore(DateTime before) async =>
      const Result.ok(<UserId>{});
}

/// Backs an "absent" [SetMinSupportedBuild] in [CompositionRoot.forTesting]:
/// throws if a test reaches the update-policy slice it never wired.
final class _UnwiredAppUpdatePolicyStore implements AppUpdatePolicyStore {
  static Never _unwired() => throw StateError(
    'SetMinSupportedBuild was not wired into this test root',
  );

  @override
  Future<Result<int?>> minSupportedBuild() => _unwired();

  @override
  Future<Result<int?>> setMinSupportedBuild({
    required int? buildNumber,
    required UserId by,
  }) => _unwired();
}

/// Backs an "absent" [SetMinSupportedPlayBuild]: throws if a test reaches
/// the Play minimum change store it never wired.
final class _UnwiredPlayMinBuildChangeStore implements PlayMinBuildChangeStore {
  @override
  Future<Result<int?>> change({
    required int? buildNumber,
    required UserId by,
    required String reason,
  }) => throw StateError(
    'SetMinSupportedPlayBuild was not wired into this test root',
  );
}

/// Backs the "absent" [RecordFixtureResult]: throws if a test reaches the
/// crowned months it never wired.
final class _UnwiredFixtureMonthFreeze implements FixtureMonthFreeze {
  @override
  Future<Result<bool>> isFrozen(FixtureRef fixture) =>
      throw StateError('The crowned months were not wired into this test root');
}

/// Backs the owner seats of the "absent" use-cases: throws if a test reaches
/// the owner seats it never wired.
final class _UnwiredOwnerNotices implements OwnerNotices {
  static Never _unwired() =>
      throw StateError('The owner seats were not wired into this test root');

  @override
  Future<Result<UserId?>> ownerId() => _unwired();

  @override
  Future<Result<bool>> isOwner(UserId user) => _unwired();

  @override
  Future<Result<void>> tell({required String title, required String body}) =>
      _unwired();
}

/// Backs an "absent" [GetMyInsights]: throws if a test reaches the insights
/// slice it never wired.
final class _UnwiredPredictionOutcomeReader implements PredictionOutcomeReader {
  static Never _unwired() =>
      throw StateError('GetMyInsights was not wired into this test root');

  @override
  Future<Result<List<PredictionOutcome>>> outcomesOf({
    required UserId userId,
    required DateTime from,
    required DateTime to,
  }) => _unwired();

  @override
  Future<Result<AccuracyTally>> communityTally({
    required DateTime from,
    required DateTime to,
  }) => _unwired();
}

/// Backs an "absent" [GetMyStreak]: throws if a test reaches the streak slice
/// it never wired.
final class _UnwiredStreakRepository implements StreakRepository {
  @override
  Future<Result<List<MatchDayCompletion>>> completionCalendar({
    required UserId userId,
    required DateTime upToDay,
    required int limitDays,
  }) => throw StateError('GetMyStreak was not wired into this test root');
}

/// Backs an "absent" [GetMyDailyChallenge]: throws if a test reaches the
/// daily-challenge slice it never wired.
final class _UnwiredDailyChallengeRepository
    implements DailyChallengeRepository {
  @override
  Future<Result<DailyChallengeProgress>> progressOn({
    required SeasonId seasonId,
    required ParticipantId participantId,
    required DateTime day,
  }) =>
      throw StateError('GetMyDailyChallenge was not wired into this test root');
}

/// Backs the "absent" head-to-head use-cases: throws if a test reaches the
/// league profiles it never wired.
final class _UnwiredWeeklyLeagueProfileReader
    implements WeeklyLeagueProfileReader {
  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) => throw StateError('League profiles were not wired into this test root');
}

/// Backs an "absent" [GetMyBadges]: throws if a test reaches the badge wall
/// it never wired.
final class _UnwiredPlayerBadgeReader implements PlayerBadgeReader {
  @override
  Future<Result<PlayerBadgeRecord>> recordOf(UserId userId) =>
      throw StateError('GetMyBadges was not wired into this test root');
}

/// Backs an "absent" [ResolveExperimentVariant]: throws if a test reaches
/// the experiment slice it never wired.
final class _UnwiredExperimentRepository implements ExperimentRepository {
  @override
  Future<Result<bool>> isFlagEnabled(String flagKey) => throw StateError(
    'ResolveExperimentVariant was not wired into this test root',
  );

  @override
  Future<Result<String?>> readAssignment({
    required UserId userId,
    required String flagKey,
  }) => throw StateError(
    'ResolveExperimentVariant was not wired into this test root',
  );

  @override
  Future<Result<String>> assign({
    required UserId userId,
    required String flagKey,
    required String variant,
  }) => throw StateError(
    'ResolveExperimentVariant was not wired into this test root',
  );
}

final class _UnwiredMatchDaySettlementStore implements MatchDaySettlementStore {
  @override
  Future<Result<DateTime?>> lastSettledDay() =>
      throw StateError('SettleMatchDays was not wired into this test root');

  @override
  Future<Result<DateTime?>> firstFixtureDay() =>
      throw StateError('SettleMatchDays was not wired into this test root');

  @override
  Future<Result<int>> settle({
    required DateTime from,
    required DateTime through,
  }) => throw StateError('SettleMatchDays was not wired into this test root');
}

/// Backs an "absent" use-case that writes to the event stream: throws if a
/// test reaches the stream it never wired.
final class _UnwiredGamificationEventSink implements GamificationEventSink {
  @override
  Future<Result<void>> record(GamificationEvent event) =>
      throw StateError('The event stream was not wired into this test root');
}

/// Backs every "absent" head-to-head use-case (migration 0100): each port
/// method throws if a test reaches a slice it never wired.
final class _UnwiredH2h
    implements H2hLeagueStore, H2hRoundStore, H2hSheetReader, H2hDrawSource {
  static Never _unwired() => throw StateError(
    'A head-to-head use-case was not wired into this test root',
  );

  @override
  Future<Result<H2hMonthInfo?>> monthOf(DateTime monthStart) => _unwired();

  @override
  Future<Result<bool>> isClosed(DateTime monthStart) => _unwired();

  @override
  Future<Result<int>> draw({
    required DateTime monthStart,
    required bool isPilot,
    required List<H2hDrawnGroup> groups,
    required int capacity,
  }) => _unwired();

  @override
  Future<Result<H2hSeat?>> seatFor({
    required UserId userId,
    required DateTime monthStart,
  }) => _unwired();

  @override
  Future<Result<List<H2hGroupRef>>> groupsOf(DateTime monthStart) => _unwired();

  @override
  Future<Result<DateTime?>> nextUnclosedMonth() => _unwired();

  @override
  Future<Result<void>> markClosed({
    required DateTime monthStart,
    required int memberCount,
  }) => _unwired();

  @override
  Future<Result<List<H2hRound>>> roundsOf(DateTime monthStart) => _unwired();

  @override
  Future<Result<H2hDayFixtures>> dayFixtures(DateTime day) => _unwired();

  @override
  Future<Result<List<H2hDayFixtures>>> daysBetween({
    required DateTime from,
    required DateTime through,
  }) => _unwired();

  @override
  Future<Result<void>> approve({
    required H2hRoundId id,
    required DateTime monthStart,
    required int number,
    required DateTime day,
    required int fixtureCount,
    required UserId? approvedBy,
  }) => _unwired();

  @override
  Future<Result<void>> withdraw(H2hRoundId roundId) => _unwired();

  @override
  Future<Result<int>> lock({
    required H2hRoundId roundId,
    required DateTime day,
  }) => _unwired();

  @override
  Future<Result<H2hGroupSheet>> sheetOf({
    required H2hLeagueId leagueId,
    required List<H2hRound> rounds,
  }) => _unwired();

  @override
  Future<Result<Map<UserId, int>>> activeDaysOf(DateTime monthStart) =>
      _unwired();

  @override
  Future<Result<List<UserId>>> activeOrder({
    required DateTime monthStart,
    required int minActiveDays,
  }) => _unwired();

  @override
  Future<Result<List<H2hCarry>>> carriedFrom(DateTime monthStart) => _unwired();

  @override
  Future<Result<List<UserId>>> pilotOrder(DateTime monthStart) => _unwired();
}

/// Backs an "absent" [EvaluateBadges]: throws if a test reaches the badge
/// slice it never wired.
final class _UnwiredBadgeProgressReader implements BadgeProgressReader {
  @override
  Future<Result<List<UserBadgeStanding>>> readAll() =>
      throw StateError('EvaluateBadges was not wired into this test root');
}

/// Backs an "absent" [AuthenticateRequest]: throws if a test reaches the auth
/// slice it never wired.
final class _UnwiredTokenVerifier implements TokenVerifier {
  @override
  Future<Result<AuthenticatedUser>> verify(String bearerToken) =>
      throw StateError('AuthenticateRequest was not wired into this test root');
}

/// Backs an "absent" [GetCurrentUser]: throws if a test reaches the directory
/// slice it never wired.
final class _UnwiredUserDirectory implements UserDirectory {
  @override
  Future<Result<User>> ensureUser(AuthenticatedUser principal) =>
      throw StateError('GetCurrentUser was not wired into this test root');

  @override
  Future<Result<User?>> replaceDisplayName(
    UserId userId, {
    required String expected,
    required String displayName,
  }) => throw StateError('UpdateDisplayName was not wired into this test root');

  @override
  Future<Result<User>> updateDisplayName(UserId userId, String displayName) =>
      throw StateError('UpdateDisplayName was not wired into this test root');

  @override
  Future<Result<void>> updateUtcOffsetMinutes(UserId userId, int minutes) =>
      throw StateError(
        'UpdateTimeZoneOffset was not wired into this test root',
      );

  @override
  Future<Result<User>> setAvatar(UserId userId, List<int> bytes, String mime) =>
      throw StateError('SetAvatar was not wired into this test root');

  @override
  Future<Result<User>> clearAvatar(UserId userId) =>
      throw StateError('ClearAvatar was not wired into this test root');

  @override
  Future<Result<StoredAvatar?>> readAvatar(UserId userId) =>
      throw StateError('ReadAvatar was not wired into this test root');

  @override
  Future<Result<User?>> findUser(UserId id) {
    throw StateError('GetCurrentUser was not wired into this test root');
  }
}

/// Backs every "absent" competition use-case: any method throws so a test that
/// reaches an unwired competition slice fails loudly instead of touching a
/// real database.
final class _UnwiredCompetitionRepository implements CompetitionRepository {
  static Never _unwired() =>
      throw StateError('A competition use-case was not wired into this root');

  // Deliberately NOT _unwired(). Every other method here throws so a test
  // that reaches an unwired competition slice fails loudly. This one is
  // different: automatic enrolment runs on GET /me, so a root that wires only
  // the identity slice would otherwise explode on a path it never asked for.
  // "Not wired" means "no contest is running" - the same answer a real
  // repository gives before the month's fixtures are filed.
  @override
  Future<Result<List<CompetitionSeason>>> listOpenSeasonsWithFixtures(
    DateTime at,
  ) async => const Result.ok(<CompetitionSeason>[]);

  @override
  Future<Result<List<CompetitionSeason>>> listMonthlySeasons() => _unwired();

  @override
  Future<Result<void>> saveCompetition(Competition competition) => _unwired();

  @override
  Future<Result<Competition>> findCompetition(CompetitionId id) => _unwired();

  @override
  Future<Result<void>> saveSeason(CompetitionSeason season) => _unwired();

  @override
  Future<Result<CompetitionSeason>> findSeason(SeasonId id) => _unwired();

  @override
  Future<Result<CompetitionSeason?>> findCurrentSeason({
    required CompetitionId competitionId,
    required DateTime nowUtc,
  }) => _unwired();

  @override
  Future<Result<void>> saveRound(Round round) => _unwired();

  @override
  Future<Result<Round>> findRound(RoundId id) => _unwired();

  @override
  Future<Result<void>> updateRoundStatus(
    Round round,
    RoundStatus expectedPriorStatus,
  ) => _unwired();

  @override
  Future<Result<void>> saveRoundFixture(RoundFixture link) => _unwired();

  @override
  Future<Result<bool>> deleteRoundFixture({
    required RoundId roundId,
    required FixtureRef fixture,
  }) => _unwired();

  @override
  Future<Result<void>> saveParticipant(Participant participant) => _unwired();

  @override
  Future<Result<Participant?>> findParticipant(
    SeasonId seasonId,
    UserId userId,
  ) => _unwired();

  @override
  Future<Result<List<Competition>>> listCompetitions() => _unwired();

  @override
  Future<Result<List<CompetitionSeason>>> listCompetitionSeasons(
    CompetitionId competitionId,
  ) => _unwired();

  @override
  Future<Result<List<Round>>> listSeasonRounds(SeasonId seasonId) => _unwired();

  @override
  Future<Result<List<RoundFixture>>> listRoundFixtures(RoundId roundId) =>
      _unwired();

  @override
  Future<Result<List<RoundId>>> listRoundsByFixture(FixtureRef fixture) =>
      _unwired();

  @override
  Future<Result<List<ParticipantSeasonFeedEntry>>>
  listActiveParticipantSeasons({
    required UserId userId,
    required DateTime nowUtc,
  }) => _unwired();
}

/// Backs an "absent" ruleset-dependent use-case's ruleset provider.
final class _UnwiredRulesetProvider implements RulesetProvider {
  @override
  Future<Result<RulesetSnapshot>> currentSnapshotFor(FormatType format) =>
      throw StateError(
        'A ruleset-dependent use-case was not wired into this root',
      );
}

/// Backs "absent" competition use-cases' id generator.
final class _UnwiredIdGenerator implements IdGenerator {
  @override
  String newUuid() =>
      throw StateError('A competition use-case was not wired into this root');
}

final class _UnwiredFixtureTotalsReader implements FixtureTotalsReader {
  @override
  Future<Result<List<ParticipantFixtureTotals>>> totalsFor(
    List<FixtureRef> fixtures,
  ) => throw StateError(
    'GetSeasonFixtureLeaderboard was not wired into this root',
  );
}

final class _UnwiredSportingSeasonStandingsReader
    implements SportingSeasonStandingsReader {
  @override
  Future<Result<List<SportingSeasonStanding>>> standings(
    SportingSeason season,
  ) => throw StateError(
    'GetSportingSeasonLeaderboard was not wired into this root',
  );
}

/// Backs "absent" competition use-cases' clock.
final class _UnwiredClock implements Clock {
  @override
  DateTime nowUtc() =>
      throw StateError('JoinCompetition was not wired into this root');
}

/// Backs every "absent" prediction use-case: any method throws so a test that
/// reaches an unwired prediction slice fails loudly instead of touching a real
/// database.
final class _UnwiredPredictionRepository implements PredictionRepository {
  static Never _unwired() =>
      throw StateError('A prediction use-case was not wired into this root');

  @override
  Future<Result<PredictionView?>> findByRoundAndParticipant(
    RoundId roundId,
    ParticipantId participantId,
  ) => _unwired();

  @override
  Future<Result<void>> save(Prediction prediction, DateTime submittedAt) =>
      _unwired();

  @override
  Future<Result<void>> update(Prediction prediction, DateTime submittedAt) =>
      _unwired();

  @override
  Future<Result<List<PredictionView>>> listByRound(RoundId roundId) =>
      _unwired();

  @override
  Future<Result<List<RoundFixture>>> listRoundFixtures(RoundId roundId) =>
      _unwired();
}

/// Backs the "absent" fixture-prediction use-case's port (Axiom 4 Amendment):
/// any method throws so a test that reaches an unwired slice fails loudly
/// instead of touching a real database.
final class _UnwiredFixturePredictionRepository
    implements FixturePredictionRepository {
  static Never _unwired() => throw StateError(
    'A fixture-prediction use-case was not wired into this root',
  );

  @override
  Future<Result<FixturePredictionView?>> findByFixtureAndParticipant(
    FixtureRef fixture,
    ParticipantId participantId,
  ) => _unwired();

  @override
  Future<Result<void>> save(
    FixturePrediction prediction,
    DateTime submittedAt,
  ) => _unwired();

  @override
  Future<Result<void>> update(
    FixturePrediction prediction,
    DateTime submittedAt,
  ) => _unwired();

  @override
  Future<Result<SeasonFixture?>> findSeasonFixture(
    SeasonId seasonId,
    FixtureRef fixture,
  ) => _unwired();

  @override
  Future<Result<void>> linkFixtureToSeason(SeasonFixture link) => _unwired();

  @override
  Future<Result<bool>> unlinkFixtureFromSeason({
    required SeasonId seasonId,
    required FixtureRef fixture,
  }) => _unwired();

  @override
  Future<Result<int>> countDoublesOnDay(
    ParticipantId participantId,
    DateTime dayUtc, {
    FixtureRef? excludingFixture,
  }) => _unwired();

  @override
  Future<Result<List<FixturePredictionView>>> listByFixture(
    FixtureRef fixture,
  ) => _unwired();

  @override
  Future<Result<List<FixtureRef>>> listSeasonFixtures(SeasonId seasonId) =>
      _unwired();

  @override
  Future<Result<List<FixturePredictionView>>> listByUser(UserId userId) =>
      _unwired();
}

/// Backs every "absent" scoring use-case's fixture-result port: any method
/// throws so a test that reaches an unwired scoring slice fails loudly instead
/// of touching a real database.
/// Backs the "absent" [ListMyFixtureScores]: throws so a test that reaches
/// `GET /me/fixture-scores` without wiring it fails loudly instead of
/// touching a real database.
final class _UnwiredMyFixtureScoreReader implements MyFixtureScoreReader {
  @override
  Future<Result<List<MyFixtureScore>>> listByUser(UserId userId) =>
      throw StateError('ListMyFixtureScores was not wired into this root');
}

/// Holds no result: backs the quiet absent [GetFixtureResult].
final class _NoFixtureResults implements FixtureResultRepository {
  @override
  Future<Result<FixtureResult?>> findByFixture(FixtureRef fixture) async =>
      const Result.ok(null);

  @override
  Future<Result<List<FixtureResult>>> findByFixtures(
    List<FixtureRef> fixtures,
  ) async => const Result.ok([]);

  @override
  Future<Result<void>> upsert(FixtureResult result, DateTime recordedAt) =>
      throw StateError('results were not wired into this test root');
}

final class _UnwiredFixtureResultRepository implements FixtureResultRepository {
  static Never _unwired() =>
      throw StateError('A scoring use-case was not wired into this root');

  @override
  Future<Result<void>> upsert(FixtureResult result, DateTime recordedAt) =>
      _unwired();

  @override
  Future<Result<FixtureResult?>> findByFixture(FixtureRef fixture) =>
      _unwired();

  @override
  Future<Result<List<FixtureResult>>> findByFixtures(
    List<FixtureRef> fixtures,
  ) => _unwired();
}

final class _UnwiredFixtureScheduleRepository
    implements FixtureScheduleRepository {
  static Never _unwired() => throw StateError(
    'A fixture-identity use-case was not wired into this root',
  );

  @override
  Future<Result<void>> upsert(FixtureSchedule schedule) => _unwired();

  @override
  Future<Result<FixtureSchedule?>> findByFixture(FixtureRef fixture) =>
      _unwired();

  @override
  Future<Result<List<FixtureSchedule>>> findByFixtures(
    List<FixtureRef> fixtures,
  ) => _unwired();
}

/// Backs the "absent" fixture-scoring use-case's port (Axiom 4 Amendment): any
/// method throws so a test that reaches an unwired slice fails loudly instead
/// of touching a real database.
final class _UnwiredFixtureScoreRepository implements FixtureScoreRepository {
  static Never _unwired() => throw StateError(
    'A fixture-scoring use-case was not wired into this root',
  );

  @override
  Future<Result<void>> saveFixtureScores(
    List<ParticipantFixtureScore> scores,
  ) => _unwired();

  @override
  Future<Result<List<ParticipantFixtureScore>>> listByFixture(
    FixtureRef fixture,
  ) => _unwired();

  @override
  Future<Result<List<ParticipantFixtureScore>>> listBySeasonFixtures(
    List<FixtureRef> fixtures,
  ) => _unwired();
}

/// Backs every "absent" ledger use-case's ledger port: any method throws so a
/// test that reaches an unwired ledger slice fails loudly instead of touching a
/// real database.
final class _UnwiredLedgerRepository implements LedgerRepository {
  static Never _unwired() =>
      throw StateError('A ledger use-case was not wired into this root');

  @override
  Future<Result<List<PointEntry>>> appendEntries(List<PointEntry> entries) =>
      _unwired();

  @override
  Future<Result<List<PointEntry>>> listEntries(ParticipantId participantId) =>
      _unwired();

  @override
  Future<Result<LedgerBalance>> balanceFor(ParticipantId participantId) =>
      _unwired();
}

/// Backs every "absent" Admin Panel user-sanction use-case
/// (`SuspendUser`/`ReinstateUser`): any method throws so a test that reaches an
/// unwired admin slice fails loudly instead of touching a real database.
final class _UnwiredUserAdminRepository implements UserAdminRepository {
  static Never _unwired() =>
      throw StateError('An admin use-case was not wired into this root');

  @override
  Future<Result<User?>> findUserById(UserId id) => _unwired();

  @override
  Future<Result<User>> updateUser(User user) => _unwired();

  @override
  Future<Result<List<User>>> listUsers({
    String? search,
    required bool exactEmail,
    required int limit,
  }) => _unwired();

  @override
  Future<Result<UserCounts>> countUsers() => _unwired();
}

/// Backs the "absent" [AdminSetFixturesHidden]: throws if a test reaches
/// it without wiring one.
final class _UnwiredFixtureVisibilityStore implements FixtureVisibilityStore {
  @override
  Future<Result<List<FixtureRef>>> setHidden(
    List<FixtureRef> fixtures, {
    required bool hidden,
  }) => throw StateError('An admin use-case was not wired into this root');
}

/// Backs the "absent" [AdminListFixtureCopies] and
/// [AdminMergeFixtureCopies]: throws if a test reaches them without wiring
/// one.
final class _UnwiredFixtureMerger implements FixtureMerger {
  @override
  Future<Result<FixtureMergeReport>> merge({
    required FixtureRef duplicate,
    required FixtureRef kept,
    required UserId actor,
    required bool apply,
  }) => throw StateError('An admin use-case was not wired into this root');

  @override
  Future<Result<List<FixtureCopy>>> copiesOf(FixtureRef fixture) =>
      throw StateError('An admin use-case was not wired into this root');
}

/// Backs the "absent" [AdminListDuplicateNames]: throws if a test reaches
/// it without wiring one.
final class _UnwiredDuplicateNameReader implements DuplicateNameReader {
  @override
  Future<Result<List<DuplicateNameGroup>>> duplicateNames({
    required int limit,
  }) => throw StateError('An admin use-case was not wired into this root');
}

/// Backs the "absent" audit trail behind every unwired admin use-case: any
/// method throws so a test that reaches an unwired audit path fails loudly
/// instead of silently dropping an audit record.
final class _UnwiredAuditLogRepository implements AuditLogRepository {
  static Never _unwired() =>
      throw StateError('An admin use-case was not wired into this root');

  @override
  Future<Result<AuditEntry>> append(AuditEntry entry) => _unwired();

  @override
  Future<Result<List<AuditEntry>>> list({required int limit}) => _unwired();
}

/// Backs an "absent" [ReadParticipantLedger]'s participant reader: throws so a
/// test that reaches an unwired ledger read slice fails loudly.
/// Backs an unwired [RankSnapshotReader] with "no capture has run yet" -- the
/// same answer a real reader gives on a season's first day, and the reason
/// this one does not throw.
final class _EmptyRankSnapshotReader implements RankSnapshotReader {
  @override
  Future<Result<Map<String, int>>> latestRanks(SeasonId seasonId) async =>
      const Result.ok(<String, int>{});
}

final class _UnwiredParticipantReader implements ParticipantReader {
  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) =>
      throw StateError('A ledger use-case was not wired into this root');

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) => throw StateError('A ledger use-case was not wired into this root');

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) => throw StateError('A ledger use-case was not wired into this root');
}

/// Backs an "absent" [ListTeams]: throws if a test reaches the Football Data
/// team-catalog slice it never wired.
final class _UnwiredLeagueRepository implements LeagueRepository {
  @override
  Future<Result<List<League>>> listAll() =>
      throw StateError('ListLeagues was not wired into this test root');
}

final class _UnwiredTeamRepository implements TeamRepository {
  @override
  Future<Result<List<Team>>> listAll() =>
      throw StateError('ListTeams was not wired into this test root');
}

/// Backs the "absent" [GetSeasonLeaderboard]'s repository: throws so a test that
/// reaches an unwired leaderboard slice fails loudly instead of touching a real
/// database.
final class _UnwiredLeaderboardRepository implements LeaderboardRepository {
  @override
  Future<Result<List<LeaderboardEntry>>> seasonStandings(SeasonId seasonId) =>
      throw StateError('The leaderboard use-case was not wired into this root');

  @override
  Future<Result<List<HallOfFameEntry>>> allTimeStandings({
    required int limit,
  }) =>
      throw StateError('The leaderboard use-case was not wired into this root');

  @override
  Future<Result<List<ParticipantSeasonRecord>>> userSeasonRecords({
    required UserId userId,
  }) =>
      throw StateError('The leaderboard use-case was not wired into this root');
}

/// Backs every "absent" group use-case: any method throws so a test that
/// reaches an unwired group slice fails loudly instead of touching a real
/// database. Implements BOTH `GroupRepository` AND `GroupStandingsReader`
/// (mirroring the production `PostgresGroupRepository`), so a single instance
/// backs the group commands and the group-leaderboard read alike.
final class _UnwiredGroupRepository
    implements GroupRepository, GroupStandingsReader, GroupRosterStore {
  static Never _unwired() =>
      throw StateError('A group use-case was not wired into this root');

  @override
  Future<Result<bool>> removeMembership(GroupId groupId, UserId userId) =>
      _unwired();

  @override
  Future<Result<bool>> deleteGroup(GroupId groupId) => _unwired();

  @override
  Future<Result<Map<String, String>>> memberDisplayNames(GroupId groupId) =>
      _unwired();

  @override
  Future<Result<Set<String>>> memberParticipantIds(
    GroupId groupId,
    SeasonId seasonId,
  ) => _unwired();

  @override
  Future<Result<void>> createGroupWithOwner(
    Group group,
    GroupMembership ownerMembership,
  ) => _unwired();

  @override
  Future<Result<Group?>> findGroup(GroupId id) => _unwired();

  @override
  Future<Result<Group?>> findByInviteCode(InviteCode inviteCode) => _unwired();

  @override
  Future<Result<void>> updateGroup(Group group) => _unwired();

  @override
  Future<Result<void>> saveMembership(GroupMembership membership) => _unwired();

  @override
  Future<Result<GroupMembership?>> findMembership(
    GroupId groupId,
    UserId userId,
  ) => _unwired();

  @override
  Future<Result<List<GroupMembership>>> listMemberships(GroupId groupId) =>
      _unwired();

  @override
  Future<Result<List<MyGroupSummary>>> listGroupsForUser(UserId userId) =>
      _unwired();

  @override
  Future<Result<List<GroupStandingEntry>>> groupSeasonStandings({
    required GroupId groupId,
    required SeasonId seasonId,
  }) => _unwired();
}

/// Backs an "absent" group create/regenerate use-case's invite-code generator:
/// throws if a test reaches a group slice it never wired.
final class _UnwiredInviteCodeGenerator implements InviteCodeGenerator {
  @override
  InviteCode newCode() =>
      throw StateError('A group use-case was not wired into this root');
}

/// Backs every "absent" Social reaction use-case: any method throws so a test
/// that reaches an unwired social slice fails loudly instead of touching a real
/// database.
final class _UnwiredReactionRepository implements ReactionRepository {
  static Never _unwired() =>
      throw StateError('A social use-case was not wired into this root');

  @override
  Future<Result<void>> upsertReaction(Reaction reaction) => _unwired();

  @override
  Future<Result<Reaction?>> findReaction(
    GroupId groupId,
    RoundId roundId,
    UserId userId,
  ) => _unwired();

  @override
  Future<Result<List<Reaction>>> listReactionsForRound(
    GroupId groupId,
    RoundId roundId,
  ) => _unwired();

  @override
  Future<Result<bool>> removeReaction(
    GroupId groupId,
    RoundId roundId,
    UserId userId,
  ) => _unwired();
}

/// Backs every "absent" fixture-ledger use-case's port (Axiom 4 Amendment):
/// any method throws so a test that reaches an unwired slice fails loudly
/// instead of touching a real database.
final class _UnwiredFixtureLedgerRepository implements FixtureLedgerRepository {
  static Never _unwired() => throw StateError(
    'A fixture-ledger use-case was not wired into this root',
  );

  @override
  Future<Result<List<FixturePointEntry>>> appendEntries(
    List<FixturePointEntry> entries,
  ) => _unwired();

  @override
  Future<Result<List<FixturePointEntry>>> listEntries(
    ParticipantId participantId,
  ) => _unwired();

  @override
  Future<Result<List<FixturePointEntry>>> findByFixture(FixtureRef fixture) =>
      _unwired();
}

/// Backs every "absent" fixture-social use-case's port (Axiom 4 Amendment):
/// any method throws so a test that reaches an unwired slice fails loudly
/// instead of touching a real database.
final class _UnwiredFixtureReactionRepository
    implements FixtureReactionRepository {
  static Never _unwired() => throw StateError(
    'A fixture-social use-case was not wired into this root',
  );

  @override
  Future<Result<void>> upsertReaction(FixtureReaction reaction) => _unwired();

  @override
  Future<Result<FixtureReaction?>> findReaction(
    GroupId groupId,
    FixtureRef fixture,
    UserId userId,
  ) => _unwired();

  @override
  Future<Result<List<FixtureReaction>>> listReactionsForFixture(
    GroupId groupId,
    FixtureRef fixture,
  ) => _unwired();

  @override
  Future<Result<bool>> removeReaction(
    GroupId groupId,
    FixtureRef fixture,
    UserId userId,
  ) => _unwired();
}

/// Backs an "absent" [GetGroupActivityFeed]'s feed reader: throws if a test
/// reaches the social feed slice it never wired.
final class _UnwiredActivityFeedReader implements ActivityFeedReader {
  @override
  Future<Result<List<ActivityEvent>>> groupActivityFeed({
    required GroupId groupId,
    required int limit,
  }) => throw StateError('A social use-case was not wired into this root');
}

/// Backs every "absent" Notifications use-case: any method throws so a test
/// that reaches an unwired notification slice fails loudly instead of touching
/// a real database.
/// Refuses every call: see [_unwiredDeviceTokenRepository].
final class _UnwiredDeviceTokenRepository implements DeviceTokenRepository {
  @override
  Future<Result<void>> upsert({
    required UserId userId,
    required String token,
    required String platform,
  }) => throw StateError(
    'DeviceTokenRepository was not wired into this test root',
  );

  @override
  Future<Result<void>> remove({
    required UserId userId,
    required String token,
  }) => throw StateError(
    'DeviceTokenRepository was not wired into this test root',
  );
}

/// Backs the "absent" new-user admin push: throws if a test reaches an
/// admin-target slice it never wired.
final class _UnwiredAdminPushTargetReader implements AdminPushTargetReader {
  @override
  Future<Result<List<String>>> tokensForActiveAdmins() =>
      throw StateError('Admin push targets were not wired into this test root');
}

/// Backs the "absent" notification-preference use-cases and the absent
/// reminder sweep: throws if a test reaches a preference slice it never
/// wired.
final class _UnwiredNotificationPreferenceRepository
    implements NotificationPreferenceRepository {
  static Never _unwired() => throw StateError(
    'Notification preferences were not wired into this test root',
  );

  @override
  Future<Result<NotificationPreferences>> preferencesOf(UserId userId) =>
      _unwired();

  @override
  Future<Result<NotificationPreferences>> save(
    UserId userId,
    NotificationPreferences preferences,
  ) => _unwired();

  @override
  Future<Result<Set<String>>> predictionReminderOptOuts() => _unwired();
}

/// Backs the "absent" favorite-teams use-cases: throws if a test reaches the
/// slice it never wired.
final class _UnwiredFavoriteTeamRepository implements FavoriteTeamRepository {
  static Never _unwired() =>
      throw StateError('Favorite teams were not wired into this test root');

  @override
  Future<Result<FavoriteTeams>> favoritesOf(UserId userId) => _unwired();

  @override
  Future<Result<FavoriteTeams>> replace(UserId userId, FavoriteTeams teams) =>
      _unwired();
}

/// Refuses every call: see [_absentFlushNotificationQueue].
final class _UnwiredNotificationQueue implements NotificationQueue {
  @override
  Future<Result<void>> enqueue(List<PushToQueue> pushes) =>
      throw StateError('The notification queue was not wired into this root');

  @override
  Future<Result<List<QueuedPush>>> claimDue({
    required DateTime now,
    required int limit,
  }) => throw StateError('The notification queue was not wired into this root');

  @override
  Future<Result<void>> forgetTokens(List<String> tokens) =>
      throw StateError('The notification queue was not wired into this root');
}

/// Refuses every call: see [_absentRecordPushOpen].
final class _UnwiredPushOpenRepository implements PushOpenRepository {
  @override
  Future<Result<void>> record({
    required UserId userId,
    required String link,
    required DateTime openedAt,
  }) => throw StateError('RecordPushOpen was not wired into this test root');
}

/// Refuses every call: see [_absentRecordScreenViews].
final class _UnwiredScreenViewRepository implements ScreenViewRepository {
  @override
  Future<Result<void>> add({
    required UserId userId,
    required DateTime day,
    required Map<String, int> opens,
    required DateTime reportedAt,
  }) => throw StateError('RecordScreenViews was not wired into this test root');
}

/// Refuses every call: see [_absentInviteToGroup].
final class _UnwiredGroupInvitationRepository
    implements GroupInvitationRepository {
  static Never _unwired() => throw StateError(
    'A group-invitation use-case was not wired into this test root',
  );

  @override
  Future<Result<bool>> createIfAbsent({
    required String id,
    required GroupId groupId,
    required UserId inviter,
    required UserId invitee,
    required DateTime createdAt,
  }) => _unwired();

  @override
  Future<Result<GroupInvitation?>> findForInvitee({
    required String id,
    required UserId invitee,
  }) => _unwired();

  @override
  Future<Result<bool>> respond({
    required String id,
    required UserId invitee,
    required GroupInvitationStatus status,
    required DateTime at,
  }) => _unwired();

  @override
  Future<Result<List<GroupInvitation>>> listForInvitee(
    UserId invitee, {
    required int limit,
  }) => _unwired();

  @override
  Future<Result<GroupInviteePush>> pushTargetOf(UserId user) => _unwired();
}

/// Refuses every call: see [_absentReactToPrediction].
final class _UnwiredPredictionReactionRepository
    implements PredictionReactionRepository {
  static Never _unwired() => throw StateError(
    'A prediction-reaction use-case was not wired into this test root',
  );

  @override
  Future<Result<PredictionReactionWrite>> upsert({
    required String id,
    required SeasonId seasonId,
    required FixtureRef fixture,
    required ParticipantId target,
    required UserId reactor,
    required ReactionKind kind,
    required DateTime reactedAt,
  }) => _unwired();

  @override
  Future<Result<bool>> remove({
    required FixtureRef fixture,
    required ParticipantId target,
    required UserId reactor,
  }) => _unwired();

  @override
  Future<Result<List<PredictionReactionTally>>> tallies({
    required SeasonId seasonId,
    required FixtureRef fixture,
    required UserId viewer,
  }) => _unwired();

  @override
  Future<Result<List<PredictionReactor>>> reactors({
    required SeasonId seasonId,
    required FixtureRef fixture,
    required ParticipantId target,
    required int limit,
  }) => _unwired();
}

/// Refuses every call: see [_absentListMonthChampions].
/// The podium of a test root: empty for reads, loud for a write.
final class _UnwiredMonthPodiumRepository implements MonthPodiumRepository {
  @override
  Future<Result<List<MonthPodiumPlace>>> list({required int limit}) async =>
      const Result.ok(<MonthPodiumPlace>[]);

  @override
  Future<Result<List<MonthPodiumPlace>>> of(SeasonId season) async =>
      const Result.ok(<MonthPodiumPlace>[]);

  @override
  Future<Result<void>> set({
    required SeasonId season,
    required List<PodiumPlaceToSet> places,
    required UserId setBy,
    required DateTime setAt,
  }) => throw StateError('The month podium was not wired into this test root');
}

final class _UnwiredMonthChampionRepository implements MonthChampionRepository {
  static Never _unwired() =>
      throw StateError('the champions were not wired into this test root');

  @override
  Future<Result<ChampionMonth?>> month(SeasonId season) => _unwired();

  @override
  Future<Result<void>> crown({
    required SeasonId season,
    required List<ChampionToCrown> champions,
    required UserId crownedBy,
    required DateTime crownedAt,
  }) => _unwired();

  @override
  Future<Result<List<MonthChampion>>> list({required int limit}) => _unwired();

  @override
  Future<Result<bool>> setPhoto({
    required SeasonId season,
    required UserId user,
    required List<int> bytes,
    required String mime,
    required DateTime now,
  }) => _unwired();

  @override
  Future<Result<StoredAvatar?>> photo({
    required SeasonId season,
    required UserId user,
  }) => _unwired();
}

/// Refuses every call: see [_absentAdminGetRetention].
final class _UnwiredRetentionReader implements RetentionReader {
  @override
  Future<Result<List<WeeklyActivity>>> weeks({
    required DateTime from,
    required DateTime through,
  }) => throw StateError('retention was not wired into this test root');

  @override
  Future<Result<List<RetentionCohort>>> cohorts({
    required DateTime from,
    required DateTime today,
  }) => throw StateError('retention was not wired into this test root');
}

/// Refuses every call: see [_absentRecordFrameReport].
final class _UnwiredFrameReportRepository implements FrameReportRepository {
  @override
  Future<Result<List<DeviceTotals>>> devices({
    required DateTime since,
    required int minUsers,
    required int limit,
  }) => throw StateError('frame reports were not wired into this test root');

  @override
  Future<Result<void>> record({
    required UserId userId,
    required FrameReport report,
    required DateTime reportedAt,
  }) => throw StateError('frame reports were not wired into this test root');

  @override
  Future<Result<List<FrameTotals>>> totals({
    required DateTime since,
    required int maxBuilds,
  }) => throw StateError('frame reports were not wired into this test root');
}

/// Refuses every call: see [_absentSendStreakSavers].
final class _UnwiredStreakSaverRepository implements StreakSaverRepository {
  static Never _unwired() =>
      throw StateError('The streak-saver sweep was not wired into this root');

  @override
  Future<Result<List<StreakSaverTarget>>> dueTargets({
    required String today,
    required DateTime from,
    required DateTime to,
  }) => _unwired();

  @override
  Future<Result<void>> markSent({
    required StreakSaverTarget target,
    required String sendDate,
    required DateTime now,
  }) => _unwired();

  @override
  Future<Result<void>> forgetTokens(List<String> tokens) => _unwired();
}

/// Refuses every call: see [_absentSendIncompleteDayReminders].
final class _UnwiredIncompleteDayReminderRepository
    implements IncompleteDayReminderRepository {
  static Never _unwired() =>
      throw StateError('The incomplete-day sweep was not wired into this root');

  @override
  Future<Result<List<IncompleteDayTarget>>> dueTargets({
    required String today,
    required DateTime now,
    required DateTime from,
    required DateTime to,
  }) => _unwired();

  @override
  Future<Result<void>> markSent({
    required UserId userId,
    required String sendDate,
    required DateTime now,
  }) => _unwired();

  @override
  Future<Result<void>> forgetTokens(List<String> tokens) => _unwired();
}

/// Refuses every call: see [_absentSendPreMatchReminders].
final class _UnwiredPreMatchReminderRepository
    implements PreMatchReminderRepository {
  static Never _unwired() =>
      throw StateError('The pre-match sweep was not wired into this root');

  @override
  Future<Result<List<PreMatchTarget>>> dueTargets({
    required DateTime from,
    required DateTime to,
  }) => _unwired();

  @override
  Future<Result<void>> markSent({
    required PreMatchTarget target,
    required String sendDate,
    required DateTime now,
  }) => _unwired();

  @override
  Future<Result<void>> forgetTokens(List<String> tokens) => _unwired();
}

/// Refuses every call: see [_absentSendPredictionReminders].
final class _UnwiredPredictionReminderRepository
    implements PredictionReminderRepository {
  static Never _unwired() =>
      throw StateError('The reminder sweep was not wired into this root');

  @override
  Future<Result<DateTime?>> firstKickoffInWindow({
    required DateTime windowStart,
    required DateTime windowEnd,
  }) => _unwired();

  @override
  Future<Result<List<ReminderTarget>>> pendingTargets({
    required DateTime windowStart,
    required DateTime windowEnd,
    required String reminderDate,
  }) => _unwired();

  @override
  Future<Result<void>> markSent({
    required List<UserId> userIds,
    required String reminderDate,
    required DateTime now,
  }) => _unwired();

  @override
  Future<Result<Map<String, int>>> sentCountsSince({
    required List<UserId> userIds,
    required String fromDate,
  }) => _unwired();

  @override
  Future<Result<void>> forgetTokens(List<String> tokens) => _unwired();
}

final class _UnwiredNotificationRepository implements NotificationRepository {
  static Never _unwired() =>
      throw StateError('A notification use-case was not wired into this root');

  @override
  Future<Result<bool>> createIfAbsent(Notification notification) => _unwired();

  @override
  Future<Result<List<Notification>>> listForRecipient(
    UserId recipientId, {
    required int limit,
  }) => _unwired();

  @override
  Future<Result<Notification?>> findForRecipient(
    NotificationId id,
    UserId recipientId,
  ) => _unwired();

  @override
  Future<Result<bool?>> markRead(
    NotificationId id,
    UserId recipientId,
    DateTime readAt,
  ) => _unwired();

  @override
  Future<Result<int>> unreadCount(UserId recipientId) => _unwired();

  @override
  Future<Result<int>> markAllRead(UserId recipientId, DateTime readAt) =>
      _unwired();
}

final class _UnwiredAnnouncementRepository implements AnnouncementRepository {
  static Never _unwired() =>
      throw StateError('An announcement use-case was not wired into this root');

  @override
  Future<Result<void>> save(Announcement announcement) => _unwired();

  @override
  Future<Result<List<Announcement>>> findByIds(List<AnnouncementId> ids) =>
      _unwired();

  @override
  Future<Result<List<AnnouncementRecipient>>> audience() => _unwired();
}

/// Backs an "absent" [AuthGateway]: throws if a test reaches the auth
/// slice it never wired.
final class _UnwiredAuthGateway implements AuthGateway {
  @override
  Future<Result<IssuedSession>> signInWithPassword({
    required String email,
    required String password,
  }) => throw StateError('An auth use-case was not wired into this root');

  @override
  Future<Result<IssuedSession>> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
  }) => throw StateError('An auth use-case was not wired into this root');

  @override
  Future<Result<IssuedSession>> refreshSession({
    required String refreshToken,
  }) => throw StateError('An auth use-case was not wired into this root');

  @override
  Future<Result<IssuedSession>> signInWithIdToken({
    required String provider,
    required String idToken,
    String? nonce,
  }) => throw StateError('An auth use-case was not wired into this root');

  @override
  Future<Result<void>> requestPasswordReset({required String email}) =>
      throw StateError('An auth use-case was not wired into this root');

  @override
  Future<Result<void>> updatePassword({
    required String recoveryToken,
    required String password,
  }) => throw StateError('An auth use-case was not wired into this root');

  @override
  Future<Result<String>> verifyRecoveryCode({
    required String email,
    required String code,
  }) => throw StateError('An auth use-case was not wired into this root');
}

/// The service principal the provider sync records results under. Not a
/// person; never issued to a session.
const String _providerSyncUserId = '00000000-0000-4000-8000-00000000517c';

/// Refuses every call: backs the "absent" player search of a test root.
final class _UnwiredInviteeDirectory implements InviteeDirectory {
  @override
  Future<Result<List<GroupInvitee>>> search({
    required String query,
    required UserId excluding,
    required int limit,
  }) => throw StateError('player search was not wired into this test root');
}

/// Backs the "absent" [GetMyH2hRound] (migration 0100): throws if a test
/// reaches the round-detail slice it never wired.
final class _UnwiredH2hFixtures implements H2hRoundFixtureReader {
  @override
  Future<Result<List<H2hRoundFixture>>> fixturesOf({
    required H2hRound round,
    required UserId reader,
    required UserId? opponent,
    required DateTime nowUtc,
  }) => throw StateError('GetMyH2hRound was not wired into this test root');
}

/// Backs the "absent" [AddH2hGroups]'s port (2026-10-11): throws, so a
/// test that reaches it without wiring it fails loudly.
final class _UnwiredH2hGroupExtension implements H2hGroupExtension {
  Never _unwired() =>
      throw StateError('Adding h2h groups was not wired into this test root');

  @override
  Future<Result<List<UserId>>> waitingByParticipation({
    required DateTime monthStart,
    required int minActiveDays,
  }) => _unwired();

  @override
  Future<Result<int>> addGroups({
    required DateTime monthStart,
    required List<H2hDrawnGroup> groups,
    required int capacity,
  }) => _unwired();
}

/// Backs the "absent" [ListH2hInactive] (NK388): its reader throws if a test
/// reaches it without wiring it.
final class _UnwiredH2hInactiveReader implements H2hInactiveReader {
  @override
  Future<Result<List<H2hInactivePlayer>>> inactiveAt(DateTime now) =>
      throw StateError('The inactive list was not wired into this test root');
}

/// Backs the "absent" seating of new players (0213, 0229): each port method
/// throws if a test reaches it without wiring it.
final class _UnwiredH2hNewcomers implements H2hNewcomerStore {
  static Never _unwired() =>
      throw StateError('New players were not wired into this test root');

  @override
  Future<Result<List<UserId>>> newcomersOf(DateTime monthStart) => _unwired();

  @override
  Future<Result<H2hOpenSeat?>> openSeatOf(DateTime monthStart, UserId userId) =>
      _unwired();

  @override
  Future<Result<int>> nextExtraIndexOf(DateTime monthStart) => _unwired();

  @override
  Future<Result<void>> openGroup({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required int groupIndex,
  }) => _unwired();

  @override
  Future<Result<void>> seatLate({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required UserId userId,
    required int slot,
    required int fromRound,
  }) => _unwired();
}

/// Backs the absent owners' cup picks: its unmasked reader throws if a test
/// reaches it unwired.
final class _UnwiredH2hCupOwnerPickReader implements H2hCupOwnerPickReader {
  @override
  Future<Result<Map<H2hCupStageId, List<H2hCupStageFixture>>>>
  fixturesOfUnmasked({required List<H2hCupStage> stages}) => throw StateError(
    'The owners cup picks were not wired into this test root',
  );
}

/// Backs the absent Elite Cup board: its masking pick reader throws if a
/// test reaches it unwired.
final class _UnwiredH2hCupPickReader implements H2hCupPickReader {
  @override
  Future<Result<Map<H2hCupStageId, List<H2hCupStageFixture>>>> fixturesOf({
    required List<H2hCupStage> stages,
    required UserId reader,
    required DateTime nowUtc,
  }) => throw StateError(
    'The Elite Cup picks were not wired into this test root',
  );
}

/// Backs every "absent" use-case of relegation for absence (0189): each
/// port method throws if a test reaches a slice it never wired.
final class _UnwiredH2hCups implements H2hCupStore {
  static Never _unwired() =>
      throw StateError('The Elite Cup was not wired into this test root');

  @override
  Future<Result<H2hCupState>> stateOf(DateTime monthStart) => _unwired();

  @override
  Future<Result<void>> enter(DateTime monthStart, List<H2hCupEntry> entries) =>
      _unwired();

  @override
  Future<Result<void>> schedule({
    required H2hCupStageId id,
    required DateTime monthStart,
    required H2hCupStep step,
    required int attempt,
    required DateTime day,
    required int fixtureCount,
    required List<H2hCupPair> pairs,
  }) => _unwired();

  @override
  Future<Result<int>> lock({
    required H2hCupStageId stageId,
    required DateTime day,
  }) => _unwired();

  @override
  Future<Result<H2hCupStageFigures>> figuresOf(H2hCupStageId stageId) =>
      _unwired();

  @override
  Future<Result<void>> decide({
    required H2hCupStageId stageId,
    required List<H2hCupResult> results,
  }) => _unwired();

  @override
  Future<Result<void>> crown({
    required DateTime monthStart,
    required int place,
    required UserId? champion,
    required UserId? runnerUp,
    required String how,
  }) => _unwired();
}

final class _UnwiredH2hSeatMoves implements H2hSeatMoveStore {
  static Never _unwired() => throw StateError(
    'Relegation for absence was not wired into this test root',
  );

  @override
  Future<Result<List<H2hSeatMove>>> movesOf(DateTime monthStart) => _unwired();

  @override
  Future<Result<List<H2hRoundAttendance>>> attendance(List<H2hRound> rounds) =>
      _unwired();

  @override
  Future<Result<Map<H2hRoundId, H2hRoundExcusal>>> excusals(
    List<H2hRound> rounds,
  ) => _unwired();

  @override
  Future<Result<List<H2hCandidateFacts>>> candidateFacts({
    required DateTime lastDay,
    required List<UserId> users,
  }) => _unwired();

  @override
  Future<Result<void>> recordMove({
    required H2hSeatMove move,
    required String logId,
  }) => _unwired();

  @override
  Future<Result<bool>> excuse({
    required H2hRoundId roundId,
    required String reason,
    required UserId by,
    required String logId,
  }) => _unwired();

  @override
  Future<Result<bool>> recordWarning({
    required H2hRoundId roundId,
    required UserId userId,
  }) => _unwired();

  @override
  Future<Result<List<({H2hRoundId roundId, UserId userId, DateTime at})>>>
  warningsOf(List<H2hRound> rounds) => _unwired();

  @override
  Future<Result<List<String>>> pushTokensOf(UserId userId) => _unwired();
}

/// Backs the "absent" [H2hAdminDesk]'s controls and report (0101):
/// throws, so a test that reaches them without wiring them fails loudly.
final class _UnwiredH2hControls
    implements H2hControlStore, H2hMonthReportReader {
  Never _unwired() =>
      throw StateError('The h2h admin desk was not wired into this test root');

  @override
  Future<Result<H2hSettings>> settings() => _unwired();

  @override
  Future<Result<void>> saveSettings({
    required bool autoApprove,
    required int leadHours,
    required int minActiveDays,
    required UserId by,
  }) => _unwired();

  @override
  Future<Result<Set<DateTime>>> excludedDays({
    required DateTime from,
    required DateTime through,
  }) => _unwired();

  @override
  Future<Result<bool>> exclude({required DateTime day, required UserId by}) =>
      _unwired();

  @override
  Future<Result<bool>> include(DateTime day) => _unwired();

  @override
  Future<Result<void>> addSeat({
    required H2hLeagueId leagueId,
    required DateTime monthStart,
    required UserId userId,
    required int slot,
  }) => _unwired();

  @override
  Future<Result<void>> record({
    required String id,
    required H2hAdminActionKind action,
    required UserId? by,
    required Map<String, Object?> detail,
  }) => _unwired();

  @override
  Future<Result<List<H2hAdminAction>>> recentActions(int limit) => _unwired();

  @override
  Future<Result<H2hMonthReport>> reportOf(DateTime monthStart) => _unwired();
}

/// Without the project's secret key no crest file can be erased: a delete
/// is refused and nothing changes (script 265).
final class _UnwiredCrestFiles implements CrestFileEraser {
  const _UnwiredCrestFiles();

  @override
  Future<Result<void>> erase(String objectPath) async => const Result.err(
    AppError.transient(
      'storage.unavailable',
      'Crest files cannot be erased on this server',
    ),
  );
}

/// Without the project's secret key no crest file can be stored: an upload
/// is refused and nothing changes (script 399a).
final class _UnwiredCrestUploader implements CrestFileUploader {
  const _UnwiredCrestUploader();

  @override
  Future<Result<void>> put(String objectPath, Uint8List bytes) async =>
      const Result.err(
        AppError.transient(
          'storage.unavailable',
          'Crest files cannot be stored on this server',
        ),
      );
}

// NK429: the export's stand-in source, invoked only when the wiring
// was forgotten.
final class _UnwiredPlayerExportSource implements PlayerExportSource {
  @override
  Future<Result<(PlayerExportData, bool)>> read({
    required UserId user,
    required bool h2h,
    required bool monthly,
    required bool friends,
    DateTime? month,
  }) async => const Result.err(
    AppError.transient(
      'server.export_unwired',
      'The player export was not wired into the composition root',
    ),
  );
}
