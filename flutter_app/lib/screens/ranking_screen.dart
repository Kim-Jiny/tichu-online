import '../widgets/web_nav_bar.dart';
import '../theme/type_scale.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../services/game_service.dart';
import '../services/ad_service.dart';
import '../theme/cartoon.dart';
import '../utils/banner_ink.dart';
import '../widgets/scenic_lobby.dart';
import '../widgets/scenic_page.dart';
import '../widgets/scenic_table.dart';
import '../widgets/host_crown.dart';
import '../widgets/player_profile_dialog.dart';
import '../widgets/profile_avatar.dart';

class RankingScreen extends StatefulWidget {
  const RankingScreen({super.key});

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  int? _selectedSeasonId;
  String _rankingGameType = 'tichu';
  BannerAd? _bannerAd;
  bool _bannerAdLoaded = false;

  @override
  void initState() {
    super.initState();
    // AdMob has no web implementation at all, so this can only fail there.
    // Leaving it to fail was working — the load callbacks null the banner
    // out — but it is a plugin exception per screen to get to the same
    // place. Web ads would be AdSense / H5 Games Ads, a separate product.
    _bannerAd = kIsWeb
        ? null
        : AdService.createBannerAd(
            AdService.rankingBannerId,
            onAdLoaded: (_) {
              if (mounted) setState(() => _bannerAdLoaded = true);
            },
            onAdFailedToLoad: (_, _) {
              if (mounted) {
                setState(() {
                  _bannerAd = null;
                  _bannerAdLoaded = false;
                });
              }
            },
          );
    _bannerAd?.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final game = context.read<GameService>();
      game.requestSeasons();
      game.requestRankings();
    });
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final game = context.watch<GameService>();
    final rows = game.rankings;
    final showPodium =
        !game.rankingsLoading && game.rankingsError == null && rows.isNotEmpty;
    final size = MediaQuery.sizeOf(context);
    final seasons = game.seasons;
    if (seasons.isNotEmpty) {
      _selectedSeasonId ??=
          seasons.firstWhere(
                (s) => s['status'] == 'active',
                orElse: () => seasons.first,
              )['id']
              as int;
    }
    // A landscape phone has no room above the list, so the podium scrolls
    // with it there.
    final pinPodium = size.height >= 500;
    return ScenicPage(
      webTab: WebTab.ranking,
      title: l10n.rankingTitle,
      // On the web the engine has already shrunk its canvas to the visual
      // viewport by the time the keyboard is up, so letting the Scaffold
      // subtract viewInsets on top of that takes the keyboard height off
      // twice and leaves an empty band above the keyboard. Native keeps the
      // default, where the inset is the only thing doing the resizing.
      resizeToAvoidBottomInset: kIsWeb ? false : null,
      trailing: [
        if (seasons.isNotEmpty) _buildSeasonSelector(game),
        ScenicRoundButton(
          icon: Icons.refresh_rounded,
          label: l10n.noticeRetry,
          onTap: _refreshRankings,
        ),
      ],
      hero: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildGameTypeToggle(game),
          if (showPodium && pinPodium)
            _buildPodium(rows.take(3).toList(), compact: size.height < 720)
          else
            SizedBox(height: pinPodium ? 14 : 8),
        ],
      ),
      // 내 순위는 목록 맨 위 카드로 스크롤과 함께 사라지던 것을 아래에
      // 붙박이로 — 어디를 보고 있든 내가 몇 등인지 보인다.
      bottom: ColoredBox(
        color: game.myRankData != null
            ? scenicDock
            : scenicPanelColors(game).last,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (game.myRankData != null) _buildMyRankBar(game),
            if (_bannerAd != null && _bannerAdLoaded)
              SizedBox(
                height: _bannerAd!.size.height.toDouble(),
                width: _bannerAd!.size.width.toDouble(),
                child: AdWidget(
                  ad: _bannerAd!,
                  key: ValueKey(_bannerAd!.hashCode),
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: MediaQuery.viewPaddingOf(context).bottom,
            ),
          ],
        ),
      ),
      child: _buildBody(game, podiumInList: !pinPodium),
    );
  }

  Widget _buildGameTypeToggle(GameService game) {
    final l10n = L10n.of(context);
    final tabs = [
      ('tichu', l10n.rankingTichu),
      ('skull_king', l10n.rankingSkullKing),
      ('mighty', l10n.rankingMighty),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          for (final (i, (key, label)) in tabs.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Semantics(
                button: true,
                selected: _rankingGameType == key,
                child: CartoonPressable(
                  onTap: () {
                    setState(() {
                      _rankingGameType = key;
                      _selectedSeasonId = null;
                    });
                    if (key == 'skull_king') {
                      game.requestSKRankings();
                    } else if (key == 'mighty') {
                      game.requestMightyRankings();
                    } else {
                      game.requestRankings();
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 36,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: _rankingGameType == key ? scenicGold : scenicGlass,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _rankingGameType == key
                            ? scenicGold
                            : scenicGlassEdge,
                      ),
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Cartoon.text(
                        size: TypeScale.body,
                        color: _rankingGameType == key
                            ? const Color(0xFF3A2410)
                            : scenicHudInk,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSeasonSelector(GameService game) {
    final seasons = game.seasons;
    return Container(
      height: 44,
      constraints: const BoxConstraints(maxWidth: 170),
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(
        color: scenicGlass,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scenicGlassEdge),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _selectedSeasonId,
          dropdownColor: scenicDock,
          borderRadius: BorderRadius.circular(16),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: scenicHudInk,
          ),
          style: Cartoon.userText(
            size: TypeScale.body,
            weight: FontWeight.w800,
            color: scenicHudInk,
          ),
          selectedItemBuilder: (_) => [
            for (final s in seasons)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: Text(
                    s['name']?.toString() ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
          items: [
            for (final s in seasons)
              DropdownMenuItem(
                value: s['id'] as int,
                child: Text(
                  s['name']?.toString() ?? '',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) {
            if (value == null) return;
            setState(() => _selectedSeasonId = value);
            _refreshRankings();
          },
        ),
      ),
    );
  }

  /// 지금 화면에 선택된 시즌 그대로 다시 받는다. 예전엔 무조건 "이번 시즌" 을
  /// 요청해서, 지난 시즌을 보다가 새로고침하면 목록은 이번 시즌 것으로 바뀌는데
  /// 선택 칸은 지난 시즌을 가리켰다 (이번 시즌에 아직 기록이 없으면 빈 목록).
  void _refreshRankings() {
    final game = context.read<GameService>();
    final id = _selectedSeasonId;
    final seasons = game.seasons;
    final isActive =
        id == null ||
        seasons.isEmpty ||
        seasons.any((s) => s['id'] == id && s['status'] == 'active');
    if (_rankingGameType == 'skull_king') {
      isActive ? game.requestSKRankings() : game.requestSKRankingsForSeason(id);
    } else if (_rankingGameType == 'mighty') {
      isActive
          ? game.requestMightyRankings()
          : game.requestMightyRankingsForSeason(id);
    } else {
      isActive ? game.requestRankings() : game.requestRankingsForSeason(id);
    }
  }

  // Scrollable wrapper so RefreshIndicator can pull on non-list states too.
  Widget _fillScrollable(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(padding: const EdgeInsets.all(24), child: child),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(GameService game, {required bool podiumInList}) {
    return RefreshIndicator(
      onRefresh: () async {
        _refreshRankings();
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: _buildRankingContent(game, podiumInList: podiumInList),
    );
  }

  Widget _buildRankingContent(GameService game, {required bool podiumInList}) {
    final l10n = L10n.of(context);
    if (game.rankingsLoading) {
      return _fillScrollable(
        const CircularProgressIndicator(color: Cartoon.orange, strokeWidth: 4),
      );
    }
    if (game.rankingsError != null) {
      return _fillScrollable(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              localizeServiceMessage(game.rankingsError!, l10n),
              textAlign: TextAlign.center,
              style: Cartoon.userText(
                size: TypeScale.body,
                color: Cartoon.onSurface(const Color(0xFFCC4444)),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _refreshRankings,
              child: Text(l10n.noticeRetry),
            ),
          ],
        ),
      );
    }
    if (game.rankings.isEmpty) {
      return _fillScrollable(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CartoonFloat(
              amplitude: 8,
              child: Image.asset(
                'assets/dragon_head.webp',
                width: 88,
                height: 88,
                color: Colors.white.withValues(alpha: 0.35),
                colorBlendMode: BlendMode.modulate,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.rankingNoData,
              style: Cartoon.userText(
                size: TypeScale.bodyLarge,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      );
    }

    final rows = game.rankings;
    final rest = rows.length > 3
        ? rows.sublist(3)
        : const <Map<String, dynamic>>[];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 20),
      children: [
        if (podiumInList) ...[
          Container(
            padding: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: scenicDock,
              borderRadius: BorderRadius.circular(18),
            ),
            child: _buildPodium(rows.take(3).toList(), compact: true),
          ),
          const SizedBox(height: 10),
        ],
        for (final (i, row) in rest.indexed) ...[
          _buildRankItem(i + 4, row),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  /// 1·2·3등 시상대: 가운데가 1등(왕관), 양옆이 2·3등. 막대 높이가 순위를 말한다.
  Widget _buildPodium(List<Map<String, dynamic>> top, {required bool compact}) {
    final order = <int>[1, 0, 2]; // 화면 왼쪽부터 2등, 1등, 3등
    final heights = compact
        ? {0: 58.0, 1: 46.0, 2: 40.0}
        : {0: 88.0, 1: 66.0, 2: 52.0};
    const rings = {0: scenicGold, 1: Color(0xFFDFE7F2), 2: Color(0xFFE0A877)};
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final idx in order)
            Expanded(
              child: idx < top.length
                  ? _podiumSlot(
                      rank: idx + 1,
                      row: top[idx],
                      height: heights[idx]!,
                      ring: rings[idx]!,
                      avatar: idx == 0
                          ? (compact ? 56 : 74)
                          : (compact ? 44 : 58),
                    )
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }

  /// 서버가 랭킹 행에 실어 보낸 프로필 사진. 사진이 없거나 차단했으면 기본 아바타.
  Widget _rankAvatar(GameService game, Map<String, dynamic> row, double size) {
    final nickname = row['nickname']?.toString() ?? '';
    return ProfileAvatar(
      photoUrl: game.resolvePhotoUrl(row['photoUrl'] as String?),
      size: size,
      blocked: game.blockedUsers.contains(nickname),
      fallback: DefaultAvatar(size: size),
    );
  }

  Widget _podiumSlot({
    required int rank,
    required Map<String, dynamic> row,
    required double height,
    required Color ring,
    required double avatar,
  }) {
    final nickname = row['nickname']?.toString() ?? '';
    final rating = row['rating'] ?? 0;
    final game = context.read<GameService>();
    return CartoonEntrance(
      key: ValueKey('podium-$rank-$nickname'),
      delay: Duration(
        milliseconds: 120 * (rank == 1 ? 2 : (rank == 2 ? 0 : 1)),
      ),
      from: const Offset(0, 40),
      child: CartoonPressable(
        scale: 0.96,
        onTap: nickname.isEmpty
            ? null
            : () => showPlayerProfileDialog(
                context,
                nickname,
                game,
                initialGame: _rankingGameType,
              ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (rank == 1)
              CartoonFloat(amplitude: 3, child: const HostCrown(size: 30)),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(avatar * 0.34),
                color: ring,
                boxShadow: [
                  BoxShadow(
                    color: rank == 1
                        ? const Color(0xB3FFB42E)
                        : const Color(0x66000000),
                    blurRadius: rank == 1 ? 24 : 12,
                    offset: Offset(0, rank == 1 ? 0 : 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(avatar * 0.3),
                child: _rankAvatar(game, row, avatar),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              nickname,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Cartoon.userText(
                size: TypeScale.body,
                weight: FontWeight.w900,
                color: scenicHudInk,
              ).copyWith(shadows: scenicTextShadows),
            ),
            const SizedBox(height: 4),
            Container(
              height: height,
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF8C5433), Color(0xFF5D3320)],
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
                border: Border(
                  top: BorderSide(color: Color(0xFFE3A857), width: 3),
                ),
              ),
              // Scales down rather than overflowing the shorter steps.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$rank',
                        style: Cartoon.text(
                          size: TypeScale.headline,
                          color: const Color(0xFFFFE29A),
                          height: 1.1,
                        ),
                      ),
                      Text(
                        '$rating',
                        style: Cartoon.text(
                          size: TypeScale.caption,
                          color: scenicHudInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 아래에 붙박이로 놓이는 내 순위.
  Widget _buildMyRankBar(GameService game) {
    final data = game.myRankData!;
    final rank = game.myRank ?? 0;
    final nickname = data['nickname']?.toString() ?? '';
    final rating = data['rating'] ?? 0;
    final wins = data['wins'] ?? 0;
    final losses = data['losses'] ?? 0;
    final total = data['total_games'] ?? 0;
    final winRate = data['win_rate'] ?? 0;
    return CartoonEntrance(
      from: const Offset(0, 40),
      child: CartoonPressable(
        scale: 0.97,
        onTap: nickname.isEmpty
            ? null
            : () => showPlayerProfileDialog(
                context,
                nickname,
                game,
                initialGame: _rankingGameType,
              ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 20, 12),
          decoration: const BoxDecoration(
            color: scenicDock,
            border: Border(top: BorderSide(color: scenicGold, width: 2)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: Center(
                  child: FittedBox(
                    child: Text(
                      '$rank',
                      style: Cartoon.text(
                        size: TypeScale.headline,
                        color: scenicGold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            nickname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Cartoon.userText(
                              size: TypeScale.bodyLarge,
                              weight: FontWeight.w900,
                              color: scenicHudInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: scenicGold,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'ME',
                            style: TextStyle(
                              fontSize: TypeScale.caption,
                              color: const Color(0xFF3A2410),
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      L10n.of(
                        context,
                      ).rankingRecordWithWinRate(total, wins, losses, winRate),
                      style: Cartoon.userText(
                        size: TypeScale.caption,
                        weight: FontWeight.w600,
                        color: scenicDockInk.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    L10n.of(context).rankingSeasonScore,
                    style: Cartoon.userText(
                      size: TypeScale.caption,
                      weight: FontWeight.w600,
                      color: scenicDockInk.withValues(alpha: 0.75),
                    ),
                  ),
                  Text(
                    '$rating',
                    style: Cartoon.text(
                      size: TypeScale.headline,
                      color: const Color(0xFFFFE29A),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 4등부터의 한 줄.
  Widget _buildRankItem(int rank, Map<String, dynamic> row) {
    final nickname = row['nickname']?.toString() ?? '';
    final rating = row['rating'] ?? 0;
    final wins = row['wins'] ?? 0;
    final losses = row['losses'] ?? 0;
    final total = row['total_games'] ?? 0;
    final winRate = row['win_rate'] ?? 0;
    final bannerKey = row['banner_key']?.toString();

    final game = context.read<GameService>();
    final bannerGradient = game.bannerGradient(bannerKey);
    final bannerOverride = game.bannerTextColor(bannerKey);
    // 글자는 읽히기만 하면 된다 — 배너가 어두우면 흰색으로 뒤집는다.
    // 관리자가 그 배너에 색을 지정했으면 그 값이 이긴다.
    final bannerTextOverride = profileBannerInk(bannerGradient, bannerOverride);
    return InkWell(
      onTap: nickname.isEmpty
          ? null
          // Opens on the same game whose ranking you tapped, so a Skull King
          // row lands on Skull King records rather than Tichu.
          : () => showPlayerProfileDialog(
              context,
              nickname,
              game,
              initialGame: _rankingGameType,
            ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        // 장착한 배너는 그 줄의 배경으로 — 내가 산 걸 남이 알아본다.
        decoration: scenicCard().copyWith(gradient: bannerGradient),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: Cartoon.text(
                  size: TypeScale.title,
                  color: bannerTextOverride.withValues(alpha: 0.7),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Cartoon.userText(
                      size: TypeScale.bodyLarge,
                      weight: FontWeight.w900,
                      color: bannerTextOverride,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    L10n.of(
                      context,
                    ).rankingRecordWithWinRate(total, wins, losses, winRate),
                    style: Cartoon.userText(
                      size: TypeScale.caption,
                      weight: FontWeight.w600,
                      color: bannerTextOverride.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$rating',
              style: Cartoon.text(
                size: TypeScale.headline,
                // 순위 숫자의 보라는 뜻이 있는 색이다. 밝은 배너에서는
                // 그대로 두고, 어두운 배너에서만 읽히게 바꾼다.
                color: onBannerAccent(
                  bannerGradient,
                  bannerOverride,
                  light: Cartoon.onSurface(const Color(0xFF4A4080)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
