import 'package:flutter/foundation.dart';

/// Tests and render harnesses run off the web, so they set this to see the
/// desktop layouts.
bool? debugDesktopWebOverride;

/// A browser on a computer: a mouse, a keyboard and usually a wide window.
bool get isDesktopWeb =>
    debugDesktopWebOverride ??
    (kIsWeb &&
        defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android);
