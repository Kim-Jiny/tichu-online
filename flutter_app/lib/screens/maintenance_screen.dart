import '../theme/type_scale.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/cartoon.dart';
import '../widgets/scenic_art_page.dart';
import '../widgets/scenic_lobby.dart';
import '../widgets/scenic_table.dart';
import '../l10n/app_localizations.dart';
import '../services/game_service.dart';
import '../services/session_service.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  Timer? _countdownTimer;
  Duration _remaining = Duration.zero;
  bool _reconnecting = false;
  String? _reconnectError;
  bool _autoReconnectTriggered = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    final game = context.read<GameService>();
    if (game.maintenanceEnd == null) return;
    try {
      final end = DateTime.parse(game.maintenanceEnd!);
      _updateRemaining(end);
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _updateRemaining(end);
      });
    } catch (_) {}
  }

  void _updateRemaining(DateTime end) {
    final now = DateTime.now().toUtc();
    final diff = end.difference(now);
    if (diff.isNegative && !_autoReconnectTriggered) {
      _autoReconnectTriggered = true;
      _countdownTimer?.cancel();
      setState(() => _remaining = Duration.zero);
      _attemptReconnect();
      return;
    }
    setState(() => _remaining = diff.isNegative ? Duration.zero : diff);
  }

  Future<void> _attemptReconnect() async {
    if (_reconnecting) return;
    setState(() {
      _reconnecting = true;
      _reconnectError = null;
    });
    final session = context.read<SessionService>();
    try {
      final success = await session.reconnectAndRestore();
      if (!mounted) return;
      if (!success) {
        setState(() {
          _reconnecting = false;
          _reconnectError = L10n.of(context).loginServerUnavailable;
        });
      }
      // If success, the provider will update isLoggedIn and _AppFlowScreen
      // will navigate away automatically.
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reconnecting = false;
        _reconnectError = L10n.of(context).loginServerUnavailable;
      });
    }
  }

  String _formatCountdown(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);

    String timeText = '';
    if (game.maintenanceStart != null && game.maintenanceEnd != null) {
      try {
        final start = DateTime.parse(game.maintenanceStart!).toLocal();
        final end = DateTime.parse(game.maintenanceEnd!).toLocal();
        String fmt(DateTime d) =>
            '${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
        timeText = '${fmt(start)} ~ ${fmt(end)}';
      } catch (_) {}
    }

    final isEnded = _remaining == Duration.zero && _autoReconnectTriggered;

    Widget dark(Widget child) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF2B1D3B),
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
    final soft = Cartoon.ink.withValues(alpha: 0.78);

    return ScenicArtPage(
      card: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.maintenanceTitle,
            textAlign: TextAlign.center,
            style: Cartoon.text(size: TypeScale.headline),
          ),
          if (game.maintenanceMessage.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              game.maintenanceMessage,
              textAlign: TextAlign.center,
              style: Cartoon.userText(
                size: TypeScale.body,
                weight: FontWeight.w600,
                height: 1.6,
                color: soft,
              ),
            ),
          ],
          if (timeText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              timeText,
              style: Cartoon.text(size: TypeScale.body, color: soft),
            ),
          ],
          if (isEnded && _reconnecting)
            dark(
              Column(
                children: [
                  Text(
                    l10n.maintenanceEnded,
                    textAlign: TextAlign.center,
                    style: Cartoon.text(
                      size: TypeScale.bodyLarge,
                      color: const Color(0xFF7BE0A8),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const CartoonLoader(size: 36),
                ],
              ),
            )
          else if (!isEnded && _remaining > Duration.zero)
            dark(
              Text(
                l10n.maintenanceCountdown(_formatCountdown(_remaining)),
                textAlign: TextAlign.center,
                style: Cartoon.text(
                  size: TypeScale.headline,
                  color: scenicGold,
                ),
              ),
            ),
          if (_reconnectError != null) ...[
            const SizedBox(height: 12),
            Text(
              _reconnectError!,
              textAlign: TextAlign.center,
              style: Cartoon.userText(
                size: TypeScale.body,
                color: Cartoon.onSurface(const Color(0xFFC62828)),
              ),
            ),
          ],
          const SizedBox(height: 18),
          ScenicPrimaryButton(
            label: l10n.maintenanceRetry,
            onTap: _reconnecting ? null : _attemptReconnect,
          ),
        ],
      ),
    );
  }
}
