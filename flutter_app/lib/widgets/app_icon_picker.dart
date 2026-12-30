import 'package:flutter/foundation.dart';
import 'app_toast.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/app_icon_service.dart';
import '../theme/cartoon.dart';
import '../theme/type_scale.dart';

/// The row of launcher icons in settings.
class AppIconPicker extends StatefulWidget {
  const AppIconPicker({super.key, this.service = const AppIconService()});

  final AppIconService service;

  @override
  State<AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<AppIconPicker> {
  String? _selected;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.service.current().then((icon) {
      if (mounted && _selected == null) setState(() => _selected = icon);
    });
  }

  Future<void> _select(String icon) async {
    if (_busy || icon == _selected) return;
    _busy = true;
    final messenger = ScaffoldMessenger.of(context);
    final failed = L10n.of(context).settingsAppIconFailed;
    final ok = await widget.service.select(icon);
    _busy = false;
    if (!mounted) return;
    if (ok) {
      setState(() => _selected = icon);
    } else {
      messenger.showSnackBar(appToastBar(failed, tone: ToastTone.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final names = {
      'default': l10n.settingsAppIconDefault,
      'blue': l10n.settingsAppIconBlue,
      'cream': l10n.settingsAppIconCream,
      'gold': l10n.settingsAppIconGold,
      'orange': l10n.settingsAppIconOrange,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      child: Column(
        children: [
          Row(
            children: [
              for (final icon in AppIconService.icons)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: icon == _selected,
                    label: names[icon],
                    child: CartoonPressable(
                      scale: 0.94,
                      onTap: () => _select(icon),
                      child: _tile(icon, icon == _selected),
                    ),
                  ),
                ),
            ],
          ),
          if (defaultTargetPlatform == TargetPlatform.android) ...[
            const SizedBox(height: 10),
            Text(
              l10n.settingsAppIconAndroidHint,
              textAlign: TextAlign.center,
              style: Cartoon.text(
                size: TypeScale.caption,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile(String icon, bool selected) => Center(
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.all(3),
      constraints: const BoxConstraints(maxWidth: 62, maxHeight: 62),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: selected ? Cartoon.accent : Colors.transparent,
          width: 2.5,
        ),
      ),
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(AppIconService.preview(icon), fit: BoxFit.cover),
        ),
      ),
    ),
  );
}
