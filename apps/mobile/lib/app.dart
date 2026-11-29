library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/analytics/screen_views.dart';
import 'core/crests/club_crests.dart';
import 'core/crests/club_crests_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/password_reset_screen.dart';
import 'features/auth/session_gate.dart';
import 'features/update/update_gate.dart';
import 'l10n/app_localizations.dart';
import 'features/update/play_store_banner.dart';

class NukhbaApp extends ConsumerWidget {
  const NukhbaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeMode themeMode = ref.watch(themeControllerProvider);
    final ClubCrests crests = ref.watch(clubCrestsProvider);
    return MaterialApp(
      title: 'Nukhba',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final MediaQueryData mq = MediaQuery.of(context);
        // Up to 200% (WCAG 1.4.4). The main tabs were measured at 2.0 by
        // the text-scale probe and fixed where they broke; the regression
        // tests hold them there.
        final TextScaler capped = mq.textScaler.clamp(
          minScaleFactor: 1,
          maxScaleFactor: 2,
        );
        // Every TeamLogo below draws the club crests of the owner's list
        // (script 266), and redraws when one arrives or leaves.
        return ClubCrestScope(
          crests: crests,
          child: MediaQuery(
            // NK299_05 owner decision 2026-11-21: the 24-hour clock
            // everywhere, the time pickers included.
            data: mq.copyWith(textScaler: capped, alwaysUse24HourFormat: true),
            child: PlayStoreBannerHost(child: child ?? const SizedBox.shrink()),
          ),
        );
      },
      // Counts which screens are opened (migration 0093).
      navigatorObservers: <NavigatorObserver>[
        ref.watch(screenViewObserverProvider),
      ],
      home: const UpdateGate(child: _AuthEntry()),
    );
  }
}

class _AuthEntry extends StatelessWidget {
  const _AuthEntry();

  @override
  Widget build(BuildContext context) {
    if (isPasswordResetWebUrl()) {
      return PasswordResetScreen(recoveryToken: recoveryTokenFromWebUrl());
    }

    return const SessionGate();
  }
}
