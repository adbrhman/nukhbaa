/// The home page's head in the app bar (adm07a): the panel's name over
/// today's date on Riyadh's clock.
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import '../../../core/design/app_tokens.dart';
import '../../../core/time/riyadh_clock.dart';

class AdminHomeTitle extends StatelessWidget {
  const AdminHomeTitle({super.key, required this.now});

  /// The instant whose Riyadh day is written.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final String locale = Localizations.localeOf(context).toString();
    final String date = intl.DateFormat(
      'EEEE d MMMM',
      locale,
    ).format(RiyadhClock.wallOf(now));
    // The bar lays its title out with no height limit: two lines at large
    // text are scaled down into it rather than clipped.
    return ConstrainedBox(
      key: const Key('admin.hub.homeTitle'),
      constraints: const BoxConstraints(maxHeight: kToolbarHeight),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('إدارة النخبة', style: context.text.titleMedium),
            Text(
              date,
              style: context.text.labelMedium?.copyWith(color: t.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
