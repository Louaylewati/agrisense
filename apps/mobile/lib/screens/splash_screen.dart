import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../widgets/leaf_animation.dart';

/// Shown while the stored session is being restored.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const LeafAnimation(size: 140),
            const SizedBox(height: 12),
            Text(
              l.appName,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: p.ink,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(l.appTagline, style: TextStyle(fontSize: 13, color: p.muted)),
            const SizedBox(height: 28),
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
          ],
        ),
      ),
    );
  }
}
