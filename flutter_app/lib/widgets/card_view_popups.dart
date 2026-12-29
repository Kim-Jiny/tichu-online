import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'app_dialog.dart';
import 'game_chrome.dart';

/// A spectator asking to see your hand, floated over the board.
class CardViewRequestCard extends StatelessWidget {
  const CardViewRequestCard({
    super.key,
    required this.message,
    required this.rejectLabel,
    required this.allowLabel,
    required this.onReject,
    required this.onAllow,
  });

  final String message;
  final String rejectLabel;
  final String allowLabel;
  final VoidCallback onReject;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, Color color, VoidCallback onTap) => Expanded(
      child: gameButton(
        label,
        onTap,
        color: color,
        height: 44,
        size: TypeScale.bodyLarge,
        expand: true,
      ),
    );
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          color: AppDialog.paper,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Cartoon.surface(const Color(0xFFDCEBFF)),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.visibility_rounded,
                    size: 21,
                    color: Color(0xFF2F74C8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: Cartoon.userText(
                      size: TypeScale.bodyLarge,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                button(rejectLabel, Cartoon.neutralFill, onReject),
                const SizedBox(width: 10),
                button(allowLabel, Cartoon.orange, onAllow),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// How requests to see your hand are answered: ask, always, or never. The
/// three sit in one list with a single mark, like any choice of one.
class CardViewPolicy extends StatelessWidget {
  const CardViewPolicy({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// 'ask' / 'always_allow' / 'always_deny'.
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final options = [
      ('ask', l10n.gameCardViewPolicyAsk, Icons.help_outline_rounded),
      (
        'always_allow',
        l10n.gameCardViewPolicyAllow,
        Icons.check_circle_outline_rounded,
      ),
      ('always_deny', l10n.gameCardViewPolicyDeny, Icons.block_rounded),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.gameCardViewPolicyTitle,
          style: Cartoon.text(
            size: TypeScale.caption,
            color: Cartoon.ink.withValues(alpha: 0.75),
          ),
        ),
        const SizedBox(height: 6),
        for (final (key, label, icon) in options)
          _option(key, label, icon, value == key),
      ],
    );
  }

  Widget _option(String key, String label, IconData icon, bool selected) {
    final ink = selected ? Colors.white : Cartoon.ink;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(key),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? Cartoon.accent
                : Cartoon.surface(const Color(0xFFF4E4C8)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: ink),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  style: Cartoon.text(size: TypeScale.body, color: ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
