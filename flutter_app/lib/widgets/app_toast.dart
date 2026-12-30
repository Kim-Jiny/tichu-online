import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'scenic_lobby.dart' show scenicHudInk;
import 'scenic_table.dart' show scenicGold;

/// What a notice is telling: just so, it worked, or it did not.
enum ToastTone { plain, good, error }

/// Every notice at the bottom of the screen: a short line on night glass, with
/// a mark when it worked or failed and — for a reward — what came with it.
///
/// For a messenger taken before an await; otherwise use [showAppToast].
SnackBar appToastBar(
  String message, {
  ToastTone tone = ToastTone.plain,
  String? highlight,
  Widget? leading,
  Duration duration = const Duration(seconds: 2),
}) {
  final mark =
      leading ??
      switch (tone) {
        ToastTone.plain => null,
        ToastTone.good => const Icon(
          Icons.check_circle_rounded,
          color: Color(0xFF7BE0A8),
        ),
        ToastTone.error => const Icon(
          Icons.error_outline_rounded,
          color: Color(0xFFFF9A8A),
        ),
      };
  return SnackBar(
    backgroundColor: Colors.transparent,
    elevation: 0,
    padding: EdgeInsets.zero,
    duration: duration,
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
            if (mark != null) ...[mark, const SizedBox(width: 10)],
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
  );
}

/// Shows [appToastBar] in place of whatever notice is up.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showAppToast(
  BuildContext context,
  String message, {
  ToastTone tone = ToastTone.plain,
  String? highlight,
  Widget? leading,
}) {
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    appToastBar(message, tone: tone, highlight: highlight, leading: leading),
  );
}
