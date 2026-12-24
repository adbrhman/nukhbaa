library;

import 'package:flutter/material.dart';

/// كل قسم من أقسام لوحة تحكم الأدمن. القائمة تحوي الأقسام المنفَّذة فقط:
/// عشرة أقسام نائبة كانت تعرض «قيد التطوير» حُذفت بقرار صريح، فلا تظهر في
/// التنقّل ما لا يعمل. إعادة أي منها تعني إعادة قيمته هنا مع قسمه الفعلي.
///
/// ملاحظة: `ledger` (البحث في السجل المالي) محفوظة رغم غيابها عن الهيكل
/// المطلوب — ميزة حقيقية قائمة، لا تُحذف دون موافقة صريحة.
///
/// القسم مجالٌ إداري لا إجراء: إضافة المباراة وتعديلها وحذفها وإخفاؤها
/// أزرار داخل `fixtures` («المباريات»)، لا أقسام مستقلة.
enum AdminSection {
  // NK288_05
  // «الإدارة العامة للمالك» (script 288): the owner seats alone see it, under
  // their «المالك» tab (NKadm02c: the panel opens on the home page).
  owner(icon: Icons.admin_panel_settings_rounded),
  dashboard(icon: Icons.dashboard_rounded),
  monthlyCompetitions(icon: Icons.calendar_month_rounded),
  fixtures(icon: Icons.sports_soccer_rounded),
  // NKadm05ba_07: the predictions are in the match's sheet.
  // countedFixtures is a tab of resultsScoring (script 124).
  resultsScoring(icon: Icons.scoreboard_rounded),
  // userNames is a tab of users (script 124: merged).
  users(icon: Icons.people_alt_rounded),
  announcements(icon: Icons.campaign_rounded),
  // The support chat's inbox (script 167, migration 0187).
  support(icon: Icons.support_agent_rounded),
  ledger(icon: Icons.account_balance_wallet_rounded),
  analytics(icon: Icons.insights_rounded),
  audit(icon: Icons.receipt_long_rounded),
  errorLog(icon: Icons.bug_report_rounded),
  champions(icon: Icons.emoji_events_rounded),
  h2hLeague(icon: Icons.shield_rounded);

  const AdminSection({required this.icon});

  final IconData icon;
}
