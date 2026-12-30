import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'scenic_lobby.dart' show scenicHudInk;
import 'scenic_table.dart' show scenicGold;

/// A short notice in the night-glass look: what happened, and — for a reward —
/// what came with it. A new one replaces the one on screen.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showAppToast(
  BuildContext context,
  String message, {
  String? highlight,
  Widget? leading,
}) {
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      duration: const Duration(seconds: 2),
      content: Center(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 18, 10),
          decoration: BoxDecoration(
            color: const Color(0xF22E2146),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: scenicGold.withValues(alpha: 0.55)),
            boxShadow: Cartoon.softShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading, const SizedBox(width: 10)],
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: Cartoon.userText(
                        size: highlight == null
                            ? TypeScale.body
                            : TypeScale.caption,
                        weight: FontWeight.w700,
                        color: scenicHudInk,
                      ),
                    ),
                    if (highlight != null)
                      Text(
                        highlight,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Cartoon.userText(
                          size: TypeScale.title,
                          weight: FontWeight.w900,
                          color: scenicGold,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
