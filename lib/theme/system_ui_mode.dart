import 'package:flutter/services.dart';

/// Stage 7 (S-3): immersive full-screen is the default (Sulaiman's standing
/// preference); the display setting is an escape hatch that restores the
/// system bars with edge-to-edge instead.
SystemUiMode systemUiModeForImmersive(bool immersive) =>
    immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge;

Future<void> applyImmersiveMode(bool immersive) =>
    SystemChrome.setEnabledSystemUIMode(systemUiModeForImmersive(immersive));
