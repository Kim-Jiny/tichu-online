import 'package:flutter/material.dart';

import '../theme/cartoon.dart';
import '../utils/desktop_web.dart';
import '../theme/type_scale.dart';
import 'app_dialog.dart';

/// [showModalBottomSheet] for a phone. A computer has no edge a thumb rests
/// on, so there the same content opens as a card in the middle of the window.
Future<T?> showSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? backgroundColor,
  ShapeBorder? shape,
}) {
  if (isDesktopWeb) {
    final theme = Theme.of(context);
    return showDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      builder: (context) => Dialog(
        backgroundColor:
            backgroundColor ??
            theme.bottomSheetTheme.backgroundColor ??
            AppDialog.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        // Clipped all round: the content only rounds its own top.
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: MediaQuery.sizeOf(context).height * 0.86,
          ),
          child: Builder(builder: builder),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    builder: builder,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: backgroundColor,
    shape: shape,
  );
}

/// Opens an [AppSheet] (or anything built like one).
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) => showSheet<T>(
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
    this.onClose,
    this.fill = false,
  });

  /// For a long list that scrolls itself: the sheet takes most of the screen
  /// and hands [child] the room, without a scroll view of its own.
  final bool fill;

  /// For a sheet laid over a screen rather than pushed as a route.
  final VoidCallback? onClose;

  final String title;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    // A tap on a blank part of the sheet puts the keyboard away; fields and
    // buttons take their own taps first.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Padding(
        // Rides above the keyboard.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 520),
            height: fill ? MediaQuery.sizeOf(context).height * 0.86 : null,
            decoration: BoxDecoration(
              color: AppDialog.paper,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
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
                            onPressed: onClose ?? () => Navigator.pop(context),
                            icon: Icon(Icons.close_rounded, color: Cartoon.ink),
                          ),
                        ],
                      ),
                    ),
                    if (fill)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: child,
                        ),
                      )
                    else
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
    this.loading = false,
  });

  final String label;

  /// Null dims it.
  final VoidCallback? onPressed;

  /// The theme's button colour unless the action is a destructive one.
  final Color? color;

  /// Shows a spinner and takes no presses.
  final bool loading;

  @override
  Widget build(BuildContext context) => CartoonButton(
    height: 52,
    color: color ?? Cartoon.popupAccent,
    onPressed: loading ? null : onPressed,
    child: loading
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: Colors.white,
            ),
          )
        : CartoonButton.label(label, size: TypeScale.title),
  );
}
