/// Versioned API contracts (DTOs) shared between the Flutter client and the
/// backend (Application ADR, Section 3; API ADR, Section 4).
///
/// This package depends on nothing so both sides compile against identical
/// shapes. Every DTO carries a schema version to support gradual rollout and
/// archived-event replay (Database ADR, Section 12).
library;

export 'src/admin_activity_dto.dart';
export 'src/admin_dto.dart';
export 'src/admin_error_log_dto.dart';
export 'src/admin_hidden_accounts_dto.dart';
export 'src/admin_new_players_dto.dart';
export 'src/admin_person_links_dto.dart';
export 'src/admin_player_points_dto.dart';
export 'src/admin_shared_devices_dto.dart';
export 'src/admin_user_names_dto.dart';
export 'src/admin_user_prediction_dto.dart';
export 'src/announcement_dto.dart';
export 'src/app_build_header.dart';
export 'src/app_mode_dto.dart';
export 'src/auth_dto.dart';
export 'src/badge_dto.dart';
export 'src/champion_dto.dart';
export 'src/client_error_report_dto.dart';
export 'src/competition_dto.dart';
export 'src/crest_dto.dart';
export 'src/cup_champion_dto.dart';
export 'src/daily_challenge_dto.dart';
export 'src/device_token_dto.dart';
export 'src/error_dto.dart';
export 'src/favorite_teams_dto.dart';
export 'src/fixture_ledger_dto.dart';
export 'src/fixture_prediction_dto.dart';
export 'src/fixture_schedule_dto.dart';
export 'src/fixture_social_dto.dart';
export 'src/football_data_dto.dart';
export 'src/frame_report_dto.dart';
export 'src/group_dto.dart';
export 'src/group_invitation_dto.dart';
export 'src/h2h_absence_dto.dart';
export 'src/h2h_admin_controls_dto.dart';
export 'src/h2h_admin_dto.dart';
export 'src/h2h_chat_dto.dart';
export 'src/h2h_cup_board_dto.dart';
export 'src/h2h_cup_dto.dart';
export 'src/h2h_group_round_dto.dart';
export 'src/h2h_groups_added_dto.dart';
export 'src/h2h_inactive_dto.dart';
export 'src/h2h_league_dto.dart';
export 'src/h2h_round_detail_dto.dart';
export 'src/health_dto.dart';
export 'src/insights_dto.dart';
export 'src/latest_build_dto.dart';
export 'src/leaderboard_dto.dart';
export 'src/ledger_dto.dart';
export 'src/live_standing_dto.dart';
export 'src/match_details_dto.dart';
export 'src/me_dto.dart';
export 'src/my_fixture_score_dto.dart';
export 'src/notification_dto.dart';
export 'src/notification_preferences_dto.dart';
export 'src/owner_admins_dto.dart';
export 'src/owner_audit_log_dto.dart';
export 'src/owner_h2h_cup_dto.dart';
export 'src/owner_switches_dto.dart';
export 'src/participant_fixture_score_dto.dart';
export 'src/prediction_dto.dart';
export 'src/prediction_reaction_dto.dart';
export 'src/predictions_board_dto.dart';
export 'src/push_opened_dto.dart';
export 'src/retention_dto.dart';
export 'src/scoring_dto.dart';
export 'src/screen_views_dto.dart';
export 'src/social_dto.dart';
export 'src/streak_dto.dart';
export 'src/support_dto.dart';
export 'src/support_predictions_peek_dto.dart';
export 'src/time_zone_dto.dart';
