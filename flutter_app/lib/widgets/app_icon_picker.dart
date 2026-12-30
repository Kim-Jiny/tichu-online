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
      'gold': l10n.settingsAppIconGold,
      'orange': l10n.settingsAppIconOrange,
      'swift': l10n.settingsAppIconSwift,
      'lucky': l10n.settingsAppIconLucky,
      'crest': l10n.settingsAppIconCrest,
      'hand': l10n.settingsAppIconHand,
      'four': l10n.settingsAppIconFour,
      'club': l10n.settingsAppIconClub,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      child: Column(
        children: [
          // Three to a row: the first row holds the original look and the
          // two plain colourways, the newer drawings follow.
          for (var i = 0; i < AppIconService.icons.length; i += 3)
            Row(
              children: [
                for (final icon in AppIconService.icons.skip(i).take(3))
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: icon == _selected,
                      label: names[icon],
                      child: CartoonPressable(
                        scale: 0.94,
                        onTap: () => _select(icon),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: _tile(icon, icon == _selected),
                        ),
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
