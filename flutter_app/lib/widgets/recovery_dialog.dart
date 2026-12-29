import 'app_dialog.dart';
import '../theme/type_scale.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../services/session_service.dart';
import '../theme/cartoon.dart';

/// Forgot-password request, sent before login. Accounts carry no e-mail, so the
/// server gets the device's own details along with the form and support holds
/// them against what the account last used.
class RecoveryDialog extends StatefulWidget {
  const RecoveryDialog({super.key, this.initialUsername = ''});

  final String initialUsername;

  /// Same default as the server's SUPPORT_EMAIL; the way out when the request
  /// itself cannot be sent.
  static const supportEmail = 'kjinyz@naver.com';

  @override
  State<RecoveryDialog> createState() => _RecoveryDialogState();
}

class _RecoveryDialogState extends State<RecoveryDialog> {
  late final _username = TextEditingController(text: widget.initialUsername);
  final _nickname = TextEditingController();
  final _email = TextEditingController();
  final _message = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _username.dispose();
    _nickname.dispose();
    _email.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = L10n.of(context);
    final email = _email.text.trim();
    if (_username.text.trim().isEmpty ||
        _nickname.text.trim().isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = l10n.recoveryFillAll);
      return;
    }
    final session = context.read<SessionService>();
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await session.sendRecoveryRequest(
      username: _username.text.trim(),
      nickname: _nickname.text.trim(),
      replyEmail: email,
      message: _message.text.trim(),
    );
    if (!mounted) return;
    final message = result.message;
    setState(() {
      _busy = false;
      _sent = result.ok;
      _error = result.ok
          ? null
          : message == null || message.isEmpty
          ? l10n.recoveryFailed
          : localizeServiceMessage(message, l10n);
    });
  }

  Future<void> _mail() async {
    try {
      await launchUrl(Uri(scheme: 'mailto', path: RecoveryDialog.supportEmail));
    } catch (_) {
      // No mail app: the address is on screen to copy.
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) => TextField(
    controller: controller,
    keyboardType: keyboardType,
    maxLines: maxLines,
    style: Cartoon.userText(size: TypeScale.bodyLarge),
    decoration: InputDecoration(labelText: label),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final note = Cartoon.userText(
      size: TypeScale.caption,
      color: Cartoon.ink.withValues(alpha: 0.78),
    );
    return AppDialog(
      title: Text(l10n.loginForgotPassword),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _sent
                ? [Text(l10n.recoverySent)]
                : [
                    Text(l10n.recoveryIntro),
                    _field(_username, l10n.loginUsernameHint),
                    _field(_nickname, l10n.recoveryNickname),
                    _field(
                      _email,
                      l10n.recoveryEmail,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    _field(_message, l10n.recoveryMessage, maxLines: 3),
                    const SizedBox(height: 10),
                    Text(l10n.recoveryPrivacy, style: note),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: const TextStyle(color: Cartoon.red)),
                      const SizedBox(height: 4),
                      const SelectableText(RecoveryDialog.supportEmail),
                      TextButton(
                        onPressed: _mail,
                        child: Text(l10n.loginForgotPasswordMail),
                      ),
                    ],
                  ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_sent ? l10n.commonOk : l10n.commonCancel),
        ),
        if (!_sent)
          ElevatedButton(
            onPressed: _busy ? null : _send,
            child: Text(l10n.recoverySend),
          ),
      ],
    );
  }
}
