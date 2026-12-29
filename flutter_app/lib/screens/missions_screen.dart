import '../theme/type_scale.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';
import '../models/missions.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../utils/mission_text.dart';
import '../widgets/scenic_lobby.dart';
import '../widgets/scenic_page.dart';
import '../widgets/scenic_table.dart';
import '../widgets/game_type_icon.dart';
import '../widgets/token_widgets.dart';
import 'token_shop_screen.dart';

const _games = ['tichu', 'mighty', 'skull_king', 'love_letter'];

Color _tierColor(int tier) {
  switch (tier) {
    case 3:
      return Cartoon.onSurface(const Color(0xFFE5484D));
    case 2:
      return Cartoon.onSurface(const Color(0xFF3E8EF7));
    default:
      return const Color(0xFF3DBE6A);
  }
}

/// 미션 화면: 연속 달성, 진행 중인 미션, 오늘의 후보(게임별).
/// 판정은 서버가 한다 — 여기서는 받기·포기·새로고침을 요청하고 결과를 보여 줄 뿐이다.
class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key});

  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  String _game = 'tichu';
  int _seenActionSeq = 0;

  @override
  void initState() {
    super.initState();
    final game = context.read<GameService>();
    _seenActionSeq = game.missionActionSeq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        game.clearMissionBadge();
        game.requestMissions();
      }
      _maybeShowHelpFirstTime();
    });
  }

  static const _helpSeenKey = 'missions_help_seen';

  /// 처음 들어왔을 때 한 번만 이용 안내를 자동으로 띄운다. 이후에는 ? 버튼으로.
  Future<void> _maybeShowHelpFirstTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_helpSeenKey) == true || !mounted) return;
      // 띄운 뒤에 저장한다. 먼저 저장하면, 그 사이 화면이 사라져 안내가
      // 뜨지 않았는데도 "봤다"로 남아 다시는 자동으로 나오지 않는다.
      _showHelp();
      await prefs.setBool(_helpSeenKey, true);
    } catch (_) {
      // 저장소를 못 읽어도 화면은 정상이다(안내는 ? 버튼으로 볼 수 있다).
    }
  }

  void _showHelp() {
    final st = context.read<GameService>().missionsState;
    showDialog<void>(
      context: context,
      builder: (_) => MissionsHelpDialog(
        dailyPicks: st?.dailyPicks ?? 3,
        lifetimeDays: st?.lifetimeDays ?? 1,
        minHumans: st?.minHumans ?? 2,
        streakTarget: st?.streakTarget ?? 7,
        streakBonus: st?.streakBonus ?? 10,
      ),
    );
  }

  void _showActionError(GameService game) {
    final reason = game.missionActionReason;
    if (reason == null) return;
    final l10n = L10n.of(context);
    final max = game.missionsState?.dailyPicks ?? 3;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(missionErrorText(l10n, reason, max))),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final game = context.watch<GameService>();
    if (game.missionActionSeq != _seenActionSeq) {
      _seenActionSeq = game.missionActionSeq;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showActionError(game);
      });
    }
    final st = game.missionsState;
    // A short screen has no room for the streak above the panel, so it
    // scrolls with the list there.
    final pinStreak = MediaQuery.sizeOf(context).height >= 720;
    return ScenicPage(
      title: l10n.missionsTitle,
      trailing: [
        ScenicHudChip(
          onTap: _showHelp,
          width: 44,
          child: Text(
            '?',
            style: Cartoon.text(size: TypeScale.title, color: scenicHudInk),
          ),
        ),
        TokenBalanceChip(balance: game.tokenBalance),
        ScenicRoundButton(
          icon: Icons.storefront_rounded,
          label: l10n.missionsOpenShop,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TokenShopScreen()),
          ),
        ),
      ],
      hero: st == null || !pinStreak
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: _streakCard(l10n, st),
            ),
      child: _body(context, game, streakInList: !pinStreak),
    );
  }

  Widget _body(
    BuildContext context,
    GameService game, {
    required bool streakInList,
  }) {
    final l10n = L10n.of(context);
    final st = game.missionsState;
    if (st == null) {
      return Center(
        child: game.missionsLoading
            ? const CircularProgressIndicator(
                color: Cartoon.orange,
                strokeWidth: 4,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.missionsLoadFailed,
                    style: Cartoon.userText(size: TypeScale.body),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: game.requestMissions,
                    child: Text(l10n.missionsRetry),
                  ),
                ],
              ),
      );
    }
    final offers = st.offers[_game];
    return RefreshIndicator(
      onRefresh: () async {
        game.requestMissions();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        // 홈 바 높이는 ScenicPage 가 이미 비워 둔다.
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
        children: [
          if (streakInList) ...[
            _streakCard(l10n, st),
            const SizedBox(height: 14),
          ],
          _sectionTitle(l10n.missionsActiveHeader(st.activeCount.toString())),
          if (st.active.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                l10n.missionsActiveEmpty,
                textAlign: TextAlign.center,
                style: Cartoon.userText(
                  size: TypeScale.body,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            )
          else
            for (final m in st.active) _activeCard(context, game, st, m),
          const SizedBox(height: 14),
          _sectionTitle(l10n.missionsOffersHeader),
          _gameTabs(l10n),
          const SizedBox(height: 10),
          if (offers != null) ...[
            for (final o in offers.missions) _offerCard(context, game, st, o),
            const SizedBox(height: 4),
            _rerollButton(context, game, offers),
          ],
          const SizedBox(height: 16),
          Text(
            l10n.missionsRules(
              st.minHumans.toString(),
              st.dailyPicks.toString(),
            ),
            textAlign: TextAlign.center,
            style: Cartoon.userText(
              size: TypeScale.caption,
              color: Cartoon.ink.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      text,
      style: Cartoon.text(
        size: TypeScale.caption,
        color: Cartoon.ink.withValues(alpha: 0.78),
      ),
    ),
  );

  /// The streak as lanterns, one a day, on a dark card over the art.
  Widget _streakCard(L10n l10n, MissionsState st) {
    final small = Cartoon.userText(
      size: TypeScale.caption,
      color: scenicDockInk.withValues(alpha: 0.85),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xD11E142E),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scenicGlassEdge),
      ),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                l10n.missionsStreakTitle,
                style: Cartoon.text(size: TypeScale.title, color: scenicHudInk),
              ),
              Text(
                l10n.missionsStreakProgress(
                  st.streak.toString(),
                  st.streakTarget.toString(),
                ),
                style: Cartoon.text(size: TypeScale.title, color: scenicGold),
              ),
              if (st.streakDoneToday)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2C8A5E),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    l10n.missionsStreakToday,
                    style: Cartoon.text(
                      size: TypeScale.caption,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < st.streakTarget; i++)
                Flexible(
                  child: _Lantern(
                    lit: i < st.streak,
                    goal: i == st.streakTarget - 1,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            l10n.missionsStreakHint(
              st.streakTarget.toString(),
              st.streakBonus.toString(),
            ),
            textAlign: TextAlign.center,
            style: small,
          ),
          const SizedBox(height: 2),
          Text(
            l10n.missionsTodayEarned(
              st.picksToday.toString(),
              st.dailyPicks.toString(),
            ),
            textAlign: TextAlign.center,
            style: small,
          ),
        ],
      ),
    );
  }

  Widget _tokenReward(int tokens, {double size = TypeScale.body}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Cartoon.surface(const Color(0xFFFFE9A8)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TokenCoin(size: size + 4),
        const SizedBox(width: 3),
        Text(
          L10n.of(context).missionsRewardTokens(tokens.toString()),
          style: Cartoon.text(size: size),
        ),
      ],
    ),
  );

  Widget _tierChip(L10n l10n, int tier) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: _tierColor(tier),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      missionTierName(l10n, tier),
      style: Cartoon.text(
        size: TypeScale.caption,
        color: Cartoon.surface(Colors.white),
      ),
    ),
  );

  Widget _activeCard(
    BuildContext context,
    GameService game,
    MissionsState st,
    ActiveMission m,
  ) {
    final l10n = L10n.of(context);
    final ratio = m.target <= 0 ? 0.0 : (m.progress / m.target).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      // 다 한 미션은 금색 테두리.
      decoration: scenicCard(edge: m.done ? scenicGold : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              gameTypeSymbol(m.game, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  missionTitle(l10n, m.key),
                  style: Cartoon.userText(size: TypeScale.body),
                ),
              ),
              const SizedBox(width: 6),
              _tokenReward(m.tokens, size: TypeScale.body),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: Cartoon.ink.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: ratio,
                        child: Container(
                          color: m.done
                              ? const Color(0xFF3DBE6A)
                              : _tierColor(m.tier),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                m.done ? l10n.missionsDone : '${m.progress}/${m.target}',
                style: Cartoon.text(size: TypeScale.body),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _tierChip(l10n, m.tier),
              const SizedBox(width: 8),
              if (m.expiresDay != null && !m.done)
                Text(
                  st.lifetimeDays <= 1
                      ? l10n.missionsExpiresToday
                      : l10n.missionsExpiresOn(_shortDate(m.expiresDay!)),
                  style: Cartoon.userText(
                    size: TypeScale.caption,
                    color: Cartoon.ink.withValues(alpha: 0.78),
                  ),
                ),
              const Spacer(),
            ],
          ),
        ],
      ),
    );
  }

  /// 'YYYY-MM-DD' → 'M/D'.
  String _shortDate(String iso) {
    final p = iso.split('-');
    if (p.length != 3) return iso;
    return '${int.tryParse(p[1]) ?? p[1]}/${int.tryParse(p[2]) ?? p[2]}';
  }

  Widget _gameTabs(L10n l10n) {
    final games = _games.toList();
    return ScenicSegment(
      labels: [for (final g in games) missionGameName(l10n, g)],
      selected: games.indexOf(_game),
      onSelect: (i) => setState(() => _game = games[i]),
    );
  }

  Widget _offerCard(
    BuildContext context,
    GameService game,
    MissionsState st,
    MissionOffer o,
  ) {
    final l10n = L10n.of(context);
    final canPick = !o.picked && st.canPickMore;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: scenicCard(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  missionTitle(l10n, o.key),
                  style: Cartoon.userText(size: TypeScale.body),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _tierChip(l10n, o.tier),
                    const SizedBox(width: 8),
                    _tokenReward(o.tokens, size: TypeScale.body),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ScenicPill(
            label: o.picked ? l10n.missionsPicked : l10n.missionsPick,
            onTap: canPick ? () => game.pickMission(o.key) : null,
          ),
        ],
      ),
    );
  }

  Widget _rerollButton(
    BuildContext context,
    GameService game,
    GameOffers offers,
  ) {
    final l10n = L10n.of(context);
    final left = offers.rerollsLeft;
    return Align(
      child: ScenicPill(
        label: left > 0
            ? l10n.missionsReroll(left.toString())
            : l10n.missionsRerollUsed,
        icon: Icons.refresh_rounded,
        outlined: true,
        onTap: left > 0 ? () => game.rerollMissions(_game) : null,
      ),
    );
  }
}

class _Lantern extends StatelessWidget {
  const _Lantern({required this.lit, required this.goal});

  final bool lit;

  /// The day that pays the bonus.
  final bool goal;

  @override
  Widget build(BuildContext context) {
    const cap = BorderSide(color: Color(0xFF7A4326), width: 5);
    return Container(
      width: 30,
      height: 40,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      foregroundDecoration: goal
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: scenicGold, width: 2),
            )
          : null,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        boxShadow: lit
            ? const [BoxShadow(color: Color(0xAAFF9D3C), blurRadius: 14)]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: lit ? null : const Color(0xFF4D3D63),
            gradient: lit
                ? const RadialGradient(
                    colors: [
                      Color(0xFFFFF3B8),
                      Color(0xFFFF9D3C),
                      Color(0xFFD9481C),
                    ],
                    stops: [0, 0.6, 1],
                  )
                : null,
            border: const Border(top: cap, bottom: cap),
          ),
        ),
      ),
    );
  }
}

/// 미션 이용 안내 — 받기를 눌러야 진행된다, 사람 2명 이상인 판만 인정된다 같은 규칙.
class MissionsHelpDialog extends StatelessWidget {
  const MissionsHelpDialog({
    super.key,
    required this.dailyPicks,
    required this.lifetimeDays,
    required this.minHumans,
    required this.streakTarget,
    required this.streakBonus,
  });

  final int dailyPicks;
  final int lifetimeDays;
  final int minHumans;
  final int streakTarget;
  final int streakBonus;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final items = <(IconData, Color, String, String)>[
      (
        Icons.touch_app_rounded,
        const Color(0xFFFF9A1F),
        l10n.missionsHelpAcceptTitle,
        l10n.missionsHelpAcceptBody,
      ),
      (
        Icons.groups_rounded,
        Cartoon.onSurface(const Color(0xFF4DA3FF)),
        l10n.missionsHelpHumansTitle(minHumans.toString()),
        l10n.missionsHelpHumansBody,
      ),
      (
        Icons.star_rounded,
        const Color(0xFFFFB300),
        l10n.missionsHelpTokenTitle,
        l10n.missionsHelpTokenBody,
      ),
      (
        Icons.speed_rounded,
        Cartoon.onSurface(const Color(0xFFE5484D)),
        l10n.missionsHelpCapTitle,
        l10n.missionsHelpCapBody(dailyPicks.toString()),
      ),
      (
        Icons.local_fire_department_rounded,
        Cartoon.onSurface(const Color(0xFFE0720A)),
        l10n.missionsHelpStreakTitle,
        l10n.missionsHelpStreakBody(
          streakTarget.toString(),
          streakBonus.toString(),
        ),
      ),
      (
        Icons.refresh_rounded,
        const Color(0xFF3DBE6A),
        l10n.missionsHelpResetTitle,
        l10n.missionsHelpResetBody,
      ),
    ];
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 640),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: Cartoon.panelDecoration(radius: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.missionsHelpTitle,
                style: Cartoon.text(size: TypeScale.headline),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final (icon, color, title, body) in items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: Cartoon.ink,
                                    width: 1.8,
                                  ),
                                ),
                                child: Icon(
                                  icon,
                                  size: 20,
                                  color: Cartoon.inkOn(Cartoon.ink),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: Cartoon.userText(
                                        size: TypeScale.body,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      body,
                                      style: Cartoon.userText(
                                        size: TypeScale.caption,
                                        weight: FontWeight.w600,
                                        color: Cartoon.ink.withValues(
                                          alpha: 0.78,
                                        ),
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              CartoonButton(
                height: 46,
                onPressed: () => Navigator.pop(context),
                child: CartoonButton.label(
                  l10n.missionsHelpClose,
                  size: TypeScale.title,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
