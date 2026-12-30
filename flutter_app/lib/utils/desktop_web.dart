import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Tests and render harnesses run off the web, so they set this to see the
/// desktop layouts.
bool? debugDesktopWebOverride;

/// A browser on a computer: a mouse, a keyboard and usually a wide window.
bool get isDesktopWeb =>
    debugDesktopWebOverride ??
    (kIsWeb &&
        defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android);

/// Desktop layouts need this much width; a narrower window keeps the phone one.
const double wideWebWidth = 1000;

bool isWideWeb(BuildContext context) =>
    isDesktopWeb && MediaQuery.sizeOf(context).width >= wideWebWidth;

/// The game boards turn sideways only in the app: a browser keeps portrait.
bool get isBrowser => kIsWeb || isDesktopWeb;

/// Phone browsers get slightly bigger pieces. A computer does not need it: the
/// whole board is scaled up there (see WebGameStage).
bool get boostsForPhoneWeb => kIsWeb && !isDesktopWeb;
