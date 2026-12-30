import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../theme/type_scale.dart';
import 'app_dialog.dart';

/// Opens an [AppSheet] (or anything built like one) from the bottom edge.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: dismissible,
  enableDrag: dismissible,
  backgroundColor: Colors.transparent,
  builder: builder,
);

/// A form or a list that wants the whole width: the same frame as the
/// create-room sheet. The heading sits on the left, the X closes it, and the
/// one button that goes ahead spans the bottom.
class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    required this.title,
    required this.child,
    this.footer,
  });

  final String title;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Rides above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: BoxDecoration(
            color: AppDialog.paper,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 12, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: Cartoon.text(
                              size: TypeScale.headline,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).closeButtonTooltip,
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(Icons.close_rounded, color: Cartoon.ink),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      child: SizedBox(width: double.infinity, child: child),
                    ),
                  ),
                  if (footer != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: footer,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The full-width button at the foot of an [AppSheet].
class SheetButton extends StatelessWidget {
  const SheetButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color,
  });

  final String label;

  /// Null dims it.
  final VoidCallback? onPressed;

  /// The theme's button colour unless the action is a destructive one.
  final Color? color;

  @override
  Widget build(BuildContext context) => CartoonButton(
    height: 52,
    color: color ?? Cartoon.popupAccent,
    onPressed: onPressed,
    child: CartoonButton.label(label, size: TypeScale.title),
  );
}
