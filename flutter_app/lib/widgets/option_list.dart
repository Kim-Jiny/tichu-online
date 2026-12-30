import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';

/// One choice in an [OptionList].
class OptionRow {
  const OptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
}

/// Pick one: rows on a single card with hairlines between them, the chosen one
/// washed in the theme's button colour and ticked.
class OptionList extends StatelessWidget {
  const OptionList({super.key, required this.options});

  final List<OptionRow> options;

  @override
  Widget build(BuildContext context) {
    final accent = Cartoon.popupAccent;
    return Material(
      color: Cartoon.popupCard,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0)
              Divider(height: 1, color: Cartoon.ink.withValues(alpha: 0.08)),
            _row(options[i], accent),
          ],
        ],
      ),
    );
  }

  Widget _row(OptionRow option, Color accent) => Semantics(
    selected: option.selected,
    child: InkWell(
      onTap: option.onTap,
      child: Container(
        color: option.selected ? accent.withValues(alpha: 0.12) : null,
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            if (option.leading != null) ...[
              option.leading!,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                option.label,
                style: Cartoon.userText(
                  size: TypeScale.bodyLarge,
                  weight: option.selected ? FontWeight.w800 : FontWeight.w700,
                ),
              ),
            ),
            if (option.selected)
              Icon(Icons.check_circle_rounded, color: accent, size: 22),
          ],
        ),
      ),
    ),
  );
}
