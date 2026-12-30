import '../theme/type_scale.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../utils/gold_format.dart';
import 'app_sheet.dart';
import 'choice_pill.dart';
import 'gold_icon.dart';

// 골드 내역 + "골드 얻는 법" 팝업. 상점과 로비 둘 다 골드를 누르면 같은 팝업이 뜬다.

/// 골드 내역 + 얻는 법을 한 팝업의 두 탭으로. (예전엔 내역 팝업 위에 안내 팝업이
/// 한 겹 더 쌓였다.) [earnTab] 이 true 면 "얻는 법" 탭으로 바로 연다.
void showGoldHistoryDialog(
  BuildContext context,
  GameService game, {
  bool earnTab = false,
}) {
  game.requestGoldHistory();
  game.requestWallet(); // 보유 골드도 최신으로
  showAppSheet<void>(
    context,
    builder: (ctx) => AppSheet(
      title: L10n.of(ctx).shopGoldHistory,
      fill: true,
      child: _GoldDialogBody(initialTab: earnTab ? 1 : 0),
    ),
  );
}

class _GoldDialogBody extends StatefulWidget {
  const _GoldDialogBody({required this.initialTab});

  final int initialTab;

  @override
  State<_GoldDialogBody> createState() => _GoldDialogBodyState();
}

class _GoldDialogBodyState extends State<_GoldDialogBody> {
  late int _tab = widget.initialTab;
  // 0 전체, 1 획득, 2 사용
  int _filter = 0;

  static int _delta(Map<String, dynamic> e) =>
      (e['goldDelta'] as num?)?.toInt() ?? 0;

  /// 오늘 / 어제 / 날짜. 로컬 날짜 기준.
  String _dayLabel(L10n l10n, dynamic value) {
    final dt = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    // 날짜 차이는 달력으로 센다. 로컬 자정끼리 difference().inDays 를 쓰면
    // 서머타임 전환일에 틀어진다 — 봄에 하루가 23시간이 되는 날은 어제와의
    // 간격이 0 일로 내려가 "어제"가 "오늘"로 표시된다(독일어 사용자).
    // UTC 로 날짜만 세우면 그 하루가 언제나 24시간이다.
    final today = DateTime.utc(now.year, now.month, now.day);
    final day = DateTime.utc(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return l10n.goldDateToday;
    if (diff == 1) return l10n.goldDateYesterday;
    return '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    final l10n = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _balance(game, l10n),
        const SizedBox(height: 12),
        _tabToggle(l10n),
        const SizedBox(height: 12),
        Expanded(child: _tab == 0 ? _historyTab(game, l10n) : _earnTab(l10n)),
      ],
    );
  }

  static Color get _gainInk => Cartoon.onSurface(const Color(0xFF23863F));
  static Color get _spendInk => Cartoon.onSurface(const Color(0xFFC85F0E));

  static BoxDecoration get _card => BoxDecoration(
    color: Cartoon.popupCard,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: Cartoon.hairline),
  );

  /// What is in the wallet, and what the listed entries took in and paid out.
  Widget _balance(GameService game, L10n l10n) {
    var gain = 0;
    var spend = 0;
    for (final e in game.goldHistory) {
      final d = _delta(e);
      if (d >= 0) {
        gain += d;
      } else {
        spend -= d;
      }
    }
    Widget sum(String label, String value, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Cartoon.text(
            size: TypeScale.caption,
            color: Cartoon.ink.withValues(alpha: 0.78),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          value,
          style: Cartoon.text(size: TypeScale.body, color: color),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: _card,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const GoldIcon(size: 30),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    game.walletLoaded ? formatGold(game.gold) : '…',
                    style: Cartoon.text(
                      size: TypeScale.display,
                      weight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (game.goldHistory.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 4,
              children: [
                sum(l10n.goldFilterGain, '+${formatGold(gain)}', _gainInk),
                sum(l10n.goldFilterSpend, '-${formatGold(spend)}', _spendInk),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l10n.goldSummaryRecent(game.goldHistory.length),
              style: Cartoon.userText(
                size: TypeScale.micro,
                color: Cartoon.ink.withValues(alpha: 0.72),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tabToggle(L10n l10n) {
    Widget seg(int i, String label, IconData icon) {
      final on = _tab == i;
      return Expanded(
        child: CartoonPressable(
          scale: 0.95,
          onTap: () => setState(() => _tab = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 42,
            decoration: BoxDecoration(
              color: on ? Cartoon.popupAccent : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: on ? Colors.white : Cartoon.ink),
                const SizedBox(width: 6),
                on
                    ? Text(
                        label,
                        style: Cartoon.text(
                          size: TypeScale.title,
                          color: Colors.white,
                        ),
                      )
                    : Text(label, style: Cartoon.text(size: TypeScale.title)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Cartoon.cream,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Cartoon.hairline),
      ),
      child: Row(
        children: [
          seg(0, l10n.goldTabHistory, Icons.receipt_long_rounded),
          const SizedBox(width: 4),
          seg(1, l10n.goldTabEarn, Icons.lightbulb_rounded),
        ],
      ),
    );
  }

  // ───────────────────────── 내역 탭 ─────────────────────────

  Widget _historyTab(GameService game, L10n l10n) {
    Widget status(String text, {bool sleepy = false}) => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (sleepy)
            CartoonFloat(
              amplitude: 6,
              child: Image.asset(
                'assets/dragon_head.webp',
                width: 72,
                height: 72,
                color: Colors.white.withValues(alpha: 0.35),
                colorBlendMode: BlendMode.modulate,
              ),
            ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Cartoon.userText(
              size: TypeScale.bodyLarge,
              color: Cartoon.ink.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );

    if (game.goldHistoryLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Cartoon.orange, strokeWidth: 4),
      );
    }
    if (game.goldHistoryError != null) {
      return status(localizeServiceMessage(game.goldHistoryError!, l10n));
    }
    final all = game.goldHistory;
    if (all.isEmpty) return status(l10n.shopGoldHistoryEmpty, sleepy: true);

    final shown = all.where((e) {
      final d = _delta(e);
      return _filter == 0 || (_filter == 1 ? d >= 0 : d < 0);
    }).toList();

    // One card a day.
    final days = <String, List<Map<String, dynamic>>>{};
    for (final e in shown) {
      (days[_dayLabel(l10n, e['createdAt'])] ??= []).add(e);
    }
    final entries = days.entries.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final (i, label) in [
              l10n.goldFilterAll,
              l10n.goldFilterGain,
              l10n.goldFilterSpend,
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              ChoicePill(
                label: label,
                selected: _filter == i,
                onTap: () => setState(() => _filter = i),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: shown.isEmpty
              ? status(l10n.shopGoldHistoryEmpty, sleepy: true)
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: entries.length,
                  itemBuilder: (context, i) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 0, 6),
                        child: Text(
                          entries[i].key,
                          style: Cartoon.text(
                            size: TypeScale.caption,
                            color: Cartoon.ink.withValues(alpha: 0.78),
                          ),
                        ),
                      ),
                      Container(
                        decoration: _card,
                        child: Column(
                          children: [
                            for (final (j, e) in entries[i].value.indexed) ...[
                              if (j > 0)
                                Divider(
                                  height: 1,
                                  indent: 14,
                                  endIndent: 14,
                                  color: Cartoon.hairline,
                                ),
                              _historyRow(context, l10n, e),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _historyRow(
    BuildContext context,
    L10n l10n,
    Map<String, dynamic> item,
  ) {
    final delta = _delta(item);
    final positive = delta >= 0;
    final soft = Cartoon.ink.withValues(alpha: 0.72);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  localizeGoldTitle(
                    item['title']?.toString(),
                    item['source']?.toString(),
                    l10n,
                    Localizations.localeOf(context).languageCode,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Cartoon.userText(
                    size: TypeScale.body,
                    weight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    _formatHistoryTime(item['createdAt']),
                    localizeGoldDescription(
                      item['description']?.toString(),
                      item['source']?.toString(),
                      l10n,
                    ),
                  ].where((part) => part.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Cartoon.userText(
                    size: TypeScale.caption,
                    weight: FontWeight.w500,
                    color: soft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${positive ? '+' : ''}${formatGold(delta)}',
            style: Cartoon.text(
              size: TypeScale.title,
              weight: FontWeight.w900,
              color: positive ? _gainInk : _spendInk,
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── 얻는 법 탭 ─────────────────────────

  Widget _earnTab(L10n l10n) {
    final items = <Widget>[
      _buildGoldGuideItem(
        title: l10n.shopGuideNormalWin,
        value: l10n.shopGuideNormalWinValue,
        description: l10n.shopGuideNormalWinDesc,
        color: Cartoon.surface(const Color(0xFFE8F5E9)),
        accent: Cartoon.onSurface(const Color(0xFF43A047)),
        icon: Icons.emoji_events_outlined,
      ),
      _buildGoldGuideItem(
        title: l10n.shopGuideNormalLoss,
        value: l10n.shopGuideNormalLossValue,
        description: l10n.shopGuideNormalLossDesc,
        color: Cartoon.surface(const Color(0xFFE3F2FD)),
        accent: Cartoon.onSurface(const Color(0xFF1E88E5)),
        icon: Icons.sports_esports_outlined,
      ),
      _buildGoldGuideItem(
        title: l10n.shopGuideRankedWin,
        value: l10n.shopGuideRankedWinValue,
        description: l10n.shopGuideRankedWinDesc,
        color: Cartoon.surface(const Color(0xFFFFF8E1)),
        accent: const Color(0xFFF9A825),
        icon: Icons.military_tech_outlined,
      ),
      _buildGoldGuideItem(
        title: l10n.shopGuideRankedLoss,
        value: l10n.shopGuideRankedLossValue,
        description: l10n.shopGuideRankedLossDesc,
        color: Cartoon.surface(const Color(0xFFFFF3E0)),
        accent: Cartoon.onSurface(const Color(0xFFEF6C00)),
        icon: Icons.shield_outlined,
      ),
      _buildGoldGuideItem(
        title: l10n.shopGuideAdReward,
        value: l10n.shopGuideAdRewardValue,
        description: l10n.shopGuideAdRewardDesc,
        color: Cartoon.surface(const Color(0xFFFFF3E0)),
        accent: const Color(0xFFFB8C00),
        icon: Icons.ondemand_video_outlined,
      ),
      _buildGoldGuideItem(
        title: l10n.shopGuideSeasonReward,
        value: l10n.shopGuideSeasonRewardValue,
        description: l10n.shopGuideSeasonRewardDesc,
        color: Cartoon.surface(const Color(0xFFF3E5F5)),
        accent: Cartoon.onSurface(const Color(0xFF8E24AA)),
        icon: Icons.workspace_premium_outlined,
      ),
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 6),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            l10n.shopGoldGuideDesc,
            style: Cartoon.userText(
              size: TypeScale.body,
              weight: FontWeight.w500,
              color: Cartoon.ink.withValues(alpha: 0.78),
              height: 1.45,
            ),
          ),
        ),
        for (final (i, w) in items.indexed)
          CartoonEntrance(
            delay: Duration(milliseconds: 40 * i),
            from: const Offset(0, 14),
            pop: false,
            child: w,
          ),
      ],
    );
  }
}

/// One way to earn gold: what it is, how much, and the condition.
///
/// Was a bordered card with a 42dp icon tile and a wrapped description — six
/// of them made the popup scroll on a phone for what is a short price list.
Widget _buildGoldGuideItem({
  required String title,
  required String value,
  required String description,
  required Color color,
  required Color accent,
  required IconData icon,
}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Cartoon.hairline),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Cartoon.paper,
            shape: BoxShape.circle,
            border: Border.all(color: Cartoon.hairline),
          ),
          child: Icon(icon, size: 21, color: accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Cartoon.userText(
                  size: TypeScale.body,
                  weight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Cartoon.userText(
                  size: TypeScale.caption,
                  weight: FontWeight.w500,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: Cartoon.text(size: TypeScale.title, color: accent),
        ),
      ],
    ),
  );
}

/// The date heads the card, so a row only needs the time.
String _formatHistoryTime(dynamic value) {
  final dt = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (dt == null) return '';
  return '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}';
}
