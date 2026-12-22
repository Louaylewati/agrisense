import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// The pulsing leaf (a Lottie animation) used on the splash screen, the
/// sign-in header and while the model analyses a photo.
class LeafAnimation extends StatelessWidget {
  const LeafAnimation({super.key, this.size = 120, this.fallbackColor});

  final double size;

  /// Colour of the static icon shown if the animation cannot be loaded.
  final Color? fallbackColor;

  static const String asset = 'assets/lottie/leaf_pulse.json';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Lottie.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) => Icon(
          Icons.eco_rounded,
          size: size * 0.6,
          color: fallbackColor ?? Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
