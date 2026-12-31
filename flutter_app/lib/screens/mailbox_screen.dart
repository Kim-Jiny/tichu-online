import '../widgets/app_dialog.dart';
import '../theme/type_scale.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../services/game_service.dart';
import '../widgets/app_toast.dart';
import '../widgets/gold_icon.dart';
import '../l10n/l10n_helpers.dart';
import '../theme/cartoon.dart';
import '../utils/gold_format.dart';
import '../utils/mail_status.dart';
import '../utils/server_time.dart';
import '../widgets/scenic_lobby.dart';
import '../widgets/scenic_page.dart';
import '../widgets/scenic_table.dart';
import '../widgets/notice_body.dart';

/// 운영자 우편함 — letters the staff sent to this player.
///
/// A letter is not a notice and not an inquiry reply, and the difference is
/// visible here: it is addressed to one person, it is read or unread for that
/// person alone, and it can be holding gold or an item that has to be taken
/// out. That last part is why the reward sits in its own row with its own
/// button instead of being written into the body — a payout the player has to
/// find inside a paragraph is a payout that goes unclaimed.
class MailboxScreen extends StatefulWidget {
  const MailboxScreen({super.key});

  @override
  State<MailboxScreen> createState() => _MailboxScreenState();
}

class _MailboxScreenState extends State<MailboxScreen> {
  bool _claimingAll = false;

  int _toastGold = 0;
  int _toastTurn = 0;

  /// 지금 펼쳐 둔 편지.
  final Set<Object?> _open = {};
  // 보상을 받을 때마다 올려서 색종이를 새로 터뜨린다.
  int _burst = 0;

  @override
  void initState() {
    super.initState();
    // Deferred: loadMailbox notifies, and initState runs inside the build
    // phase (the notices screen learned this the hard way).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<GameService>().loadMailbox();
    });
  }

  /// 받을 보상이 남아 있는 우편인가 (보상 있음 · 아직 안 받음 · 만료 전).
  bool _canClaim(Map<String, dynamic> mail) {
    final gold = (mail['reward_gold'] as num?)?.toInt() ?? 0;
    final hasItem = (mail['reward_item_key'] ?? '').toString().isNotEmpty;
    if (gold <= 0 && !hasItem) return false;
    if (mail['claimed_at'] != null) return false;
    final exp = parseServerUtc(mail['expires_at']);
    return exp == null || !exp.isBefore(DateTime.now());
  }

  /// 한꺼번에 받기: 서버에는 한 통씩 차례로 보낸다.
  Future<void> _claimAll(GameService game, List<int> ids) async {
    if (_claimingAll) return;
    setState(() => _claimingAll = true);
    for (final id in ids) {
      if (!mounted) return;
      game.claimMail(id);
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    if (mounted) setState(() => _claimingAll = false);
  }

  /// A claim's outcome arrives as a message, not a reply, so the result is
  /// picked up on the next rebuild rather than awaited.
  ///
  /// 실패도 결과로 받는다. 만료됐거나, 이미 수령했거나, 다른 기기에서 먼저
  /// 가져간 우편은 정상적으로 실패하고, 왜 안 됐는지는 알려 줘야 한다.
  void _drainClaimOutcome(GameService game) {
    final failed = game.takeFailedMailClaim();
    if (failed != null) {
      final message = failed.message;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || message == null || message.isEmpty) return;
        showAppToast(
          context,
          message,
          leading: const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFFF9A8A),
          ),
        );
      });
    }
    _drainReward(game);
  }

  void _drainReward(GameService game) {
    final rewards = game.takeMailRewards();
    if (rewards.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _burst++);
      _toastReward(game, rewards);
    });
  }

  /// Says what was received. Claiming several in a row keeps one toast and
  /// adds up the gold.
  void _toastReward(GameService game, List<Map<String, dynamic>> rewards) {
    final l10n = L10n.of(context);
    var gold = 0;
    for (final reward in rewards) {
      gold += (reward['gold'] as num?)?.toInt() ?? 0;
    }
    final reward = rewards.last;
    _toastGold += gold;
    final turn = ++_toastTurn;
    String? what;
    if (gold > 0) {
      what = l10n.mailboxRewardGold(formatGold(_toastGold));
    } else {
      for (final mail in game.mailbox) {
        if (mail['reward_item_key'] != null &&
            mail['reward_item_key'] == reward['itemKey']) {
          what = _rewardLabel(l10n, mail);
          break;
        }
      }
    }
    showAppToast(
      context,
      l10n.mailboxClaimedToast,
      highlight: what,
      leading: gold > 0
          ? const GoldIcon(size: 30)
          : const Icon(
              Icons.card_giftcard_rounded,
              size: 30,
              color: scenicGold,
            ),
    ).closed.then((_) {
      if (turn == _toastTurn) _toastGold = 0;
    });
  }

  /// Kept in step with the server's MAIL_RETENTION_DAYS. Shown to the player,
  /// so it is a promise: after this the letter is gone and its reward with it.
  static const int _retentionDays = 14;

  Future<void> _confirmDelete(GameService game, int id, L10n l10n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        title: Text(l10n.mailboxDeleteConfirm),
        content: Text(l10n.mailboxDeleteConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.mailboxCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Cartoon.onSurface(const Color(0xFFC62828)),
            ),
            child: Text(l10n.mailboxDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    game.deleteMail(id);
    showAppToast(context, l10n.mailboxDeleted);
  }

  String _rewardLabel(L10n l10n, Map<String, dynamic> mail) {
    final gold = (mail['reward_gold'] as num?)?.toInt() ?? 0;
    if (gold > 0) return l10n.mailboxRewardGold(formatGold(gold));
    // 서버는 item_name_ko/_en/_de 를 다 내려준다. 늘 한국어를 집으면
    // 영어·독일어로 쓰는 사람 화면에 아이템 이름만 한국어로 섞인다.
    // 없는 번역은 한국어로, 그것도 없으면 키로 떨어진다.
    final locale = Localizations.localeOf(context).languageCode;
    final localised = mail['item_name_$locale'];
    final itemName =
        (localised ?? mail['item_name_ko'] ?? mail['reward_item_key'] ?? '')
            .toString();
    if (itemName.isEmpty) return '';
    final days = (mail['reward_days'] as num?)?.toInt();
    if (days != null && days > 0) {
      return '${l10n.mailboxRewardItem(itemName)} · ${l10n.mailboxRewardDays(days)}';
    }
    return l10n.mailboxRewardItem(itemName);
  }

  static String _shortDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ScenicPage(
      title: l10n.mailboxTitle,
      resizeToAvoidBottomInset: kIsWeb ? false : null,
      child: Consumer<GameService>(
        builder: (context, game, _) {
          _drainClaimOutcome(game);
          if (game.mailboxLoading && game.mailbox.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(
                color: Cartoon.orange,
                strokeWidth: 4,
              ),
            );
          }
          // A failed load is not an empty box.
          if (game.mailbox.isEmpty && game.mailboxError != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      localizeServiceMessage(game.mailboxError!, l10n),
                      style: Cartoon.userText(size: TypeScale.bodyLarge),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    CartoonButton(
                      height: 48,
                      color: Cartoon.orange,
                      onPressed: game.loadMailbox,
                      child: CartoonButton.label(l10n.noticeRetry),
                    ),
                  ],
                ),
              ),
            );
          }
          if (game.mailbox.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CartoonFloat(
                    amplitude: 8,
                    child: Image.asset(
                      'assets/dragon_head.webp',
                      width: 96,
                      height: 96,
                      color: Colors.white.withValues(alpha: 0.35),
                      colorBlendMode: BlendMode.modulate,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.mailboxEmpty,
                    style: Cartoon.text(size: TypeScale.title),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.mailboxEmptyHint,
                    style: Cartoon.userText(
                      size: TypeScale.body,
                      weight: FontWeight.w500,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }
          final claimable = [
            for (final m in game.mailbox)
              if (_canClaim(m)) (m['id'] as num).toInt(),
          ];
          return Stack(
            children: [
              Column(
                children: [
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                      // 맨 뒤는 보관 기간 안내 — 규칙이지 열자마자 읽을 것은
                      // 아니다.
                      itemCount: game.mailbox.length + 1,
                      itemBuilder: (_, idx) {
                        if (idx < game.mailbox.length) {
                          final mail = game.mailbox[idx];
                          return CartoonEntrance(
                            key: ValueKey('mail-${mail['id']}'),
                            delay: Duration(milliseconds: 40 * idx.clamp(0, 7)),
                            from: const Offset(0, 18),
                            child: _letter(game, mail, l10n),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                          child: Text(
                            l10n.mailboxRetention(_retentionDays),
                            style: Cartoon.userText(
                              size: TypeScale.caption,
                              weight: FontWeight.w500,
                              color: Cartoon.ink.withValues(alpha: 0.78),
                            ),
                            textAlign: TextAlign.center,
                          ),
                        );
                      },
                    ),
                  ),
                  // "모두 받기"는 받을 게 둘 이상일 때 아래에 고정.
                  if (claimable.length >= 2)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(40, 6, 40, 12),
                      child: ScenicPrimaryButton(
                        label: '${l10n.mailboxClaimAll} (${claimable.length})',
                        onTap:
                            _claimingAll || claimable.every(game.isClaimingMail)
                            ? null
                            : () => _claimAll(game, claimable),
                      ),
                    ),
                ],
              ),
              if (_burst > 0)
                Positioned.fill(
                  child: CartoonConfetti(
                    key: ValueKey('mail-burst-$_burst'),
                    seed: _burst,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _letter(GameService game, Map<String, dynamic> mail, L10n l10n) {
    final id = (mail['id'] as num).toInt();
    final unread = mail['read_at'] == null;
    final claimed = mail['claimed_at'] != null;
    // Read is not the same as done: a letter holding a reward keeps its
    // highlight until the reward is out of it.
    final pending = mailNeedsAttention(mail);
    final rewardLabel = _rewardLabel(l10n, mail);
    final hasReward = rewardLabel.isNotEmpty;
    final expiresAt = parseServerUtc(mail['expires_at']);
    final expired = expiresAt != null && expiresAt.isBefore(DateTime.now());
    final sentAt = parseServerUtc(mail['created_at']);
    final sender = (mail['sender_name'] ?? '').toString().trim();

    // Material, not a decorated Container: an ExpansionTile is a ListTile, and
    // a ListTile paints its highlight and ink splash onto the nearest Material
    // ancestor. A coloured box in between hides them — Flutter asserts about
    // exactly this — so the fill lives on the Material itself.
    final done = claimed || (hasReward && expired);
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: scenicCard(color: Colors.transparent),
      child: Material(
        color: Cartoon.paper,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: pending
              ? const BorderSide(color: scenicGold, width: 2)
              : BorderSide.none,
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            leading: Opacity(
              opacity: done ? 0.5 : 1,
              child: _Envelope(sealed: pending),
            ),
            // Opening the letter is what marks it read — the same gesture a
            // person would call "reading it".
            onExpansionChanged: (open) {
              if (open && unread) game.markMailRead(id);
              setState(() => open ? _open.add(id) : _open.remove(id));
            },
            title: Text(
              (mail['title'] ?? '').toString(),
              style: Cartoon.userText(
                size: TypeScale.body,
                weight: pending ? FontWeight.w900 : FontWeight.w700,
                color: done ? Cartoon.ink.withValues(alpha: 0.78) : null,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      // A letter can name its own sender — an event, a person —
                      // otherwise it comes from the team, in the reader's language.
                      sender.isEmpty ? l10n.mailboxFrom : sender,
                      if (sentAt != null) _shortDate(sentAt),
                    ].join(' · '),
                    style: Cartoon.userText(
                      size: TypeScale.caption,
                      weight: FontWeight.w500,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                  ),
                  // 보상이 든 편지는 펼치지 않아도 뭐가 들었는지 보인다.
                  // 펼치면 아래 보상 줄이 같은 말을 하므로 뺀다.
                  if (hasReward && !claimed && !expired && !_open.contains(id))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Cartoon.surface(const Color(0xFFFFF1D2)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.card_giftcard_rounded,
                              size: 15,
                              color: Cartoon.onSurface(const Color(0xFFA5601A)),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                rewardLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Cartoon.userText(
                                  size: TypeScale.caption,
                                  weight: FontWeight.w900,
                                  color: Cartoon.onSurface(
                                    const Color(0xFFA5601A),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // 한 번에 받기: 펼쳐서 버튼을 찾지 않아도 줄에서 바로.
            // 펼친 편지에는 보상 줄에 받기가 있으니 여기서는 뺀다.
            trailing: _canClaim(mail) && !_open.contains(id)
                ? ScenicPill(
                    label: l10n.mailboxClaim,
                    onTap: game.isClaimingMail(id)
                        ? null
                        : () => game.claimMail(id),
                  )
                : claimed && hasReward
                ? _stateChip(l10n.mailboxClaimed, Cartoon.green)
                : null,
            children: [
              // 공지·문의 답변·약관과 같은 위젯을 쓴다. 우편은 운영자가
              // 쓰는 글이고, 그 사람은 다른 화면에서 쓰던 문법을 여기서도
              // 쓴다 — 읽는 쪽만 모르면 별표가 그대로 나온다.
              Align(
                alignment: Alignment.centerLeft,
                child: NoticeBody(content: (mail['body'] ?? '').toString()),
              ),
              // Deleting is for letters you are done with: read, and with
              // nothing left inside. A letter still holding a reward keeps the
              // claim button instead — the server refuses that delete anyway,
              // and offering a button that will be refused is worse than not
              // offering it.
              if (!unread && (!hasReward || claimed || expired))
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _confirmDelete(game, id, l10n),
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: Text(l10n.mailboxDelete),
                    style: TextButton.styleFrom(
                      foregroundColor: Cartoon.onSurface(
                        const Color(0xFFA1887F),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
              if (hasReward) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  decoration: BoxDecoration(
                    color: Cartoon.cream,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.card_giftcard_rounded,
                        size: 24,
                        color: Cartoon.orangeDeep,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rewardLabel,
                              style: Cartoon.userText(
                                size: TypeScale.bodyLarge,
                                weight: FontWeight.w900,
                              ),
                            ),
                            if (expiresAt != null && !claimed)
                              Text(
                                l10n.mailboxExpiresAt(_shortDate(expiresAt)),
                                style: TextStyle(
                                  fontSize: TypeScale.caption,
                                  color: expired
                                      ? Cartoon.onSurface(
                                          const Color(0xFFC62828),
                                        )
                                      : Cartoon.onSurface(
                                          const Color(0xFFA1887F),
                                        ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (claimed)
                        _stateChip(l10n.mailboxClaimed, Cartoon.green)
                      else if (expired)
                        _stateChip(
                          l10n.mailboxExpired,
                          Cartoon.onSurface(const Color(0xFF8A7A72)),
                        )
                      else
                        ScenicPill(
                          label: l10n.mailboxClaim,
                          onTap: game.isClaimingMail(id)
                              ? null
                              : () => game.claimMail(id),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _stateChip(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: Cartoon.text(
        size: TypeScale.caption,
        color: Cartoon.onSurface(const Color(0xFF2C8A5E)),
      ),
    ),
  );
}

/// The letter itself: closed with a seal while there is something left to do.
class _Envelope extends StatelessWidget {
  const _Envelope({required this.sealed});

  final bool sealed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 40,
    height: 30,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Icon(
          sealed ? Icons.mail_rounded : Icons.drafts_rounded,
          size: 34,
          color: const Color(0xFFE5B25A),
        ),
        if (sealed)
          const Positioned(
            right: 1,
            top: 1,
            child: CircleAvatar(radius: 5, backgroundColor: Color(0xFFD8431F)),
          ),
      ],
    ),
  );
}
