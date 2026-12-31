import 'dart:math' as math;

import '../widgets/app_dialog.dart';
import '../widgets/app_toast.dart';
import '../theme/type_scale.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/missions.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../widgets/scenic_page.dart';
import '../widgets/scenic_table.dart';
import '../widgets/token_cosmetics.dart';
import '../widgets/token_widgets.dart';

/// 상점 탭 순서. 새 종류(배너·테마 등)는 여기에 이름을 더하면 탭이 생긴다.
const _categoryOrder = ['bubble', 'room_highlight'];

/// 토큰 상점. 토큰은 미션으로만 얻고 여기서만 쓴다 — 돈으로도 골드로도 못 산다.
/// 전부 30일짜리 기간제이고, 다시 사면 기간이 늘어난다.
class TokenShopScreen extends StatefulWidget {
  const TokenShopScreen({super.key});

  @override
  State<TokenShopScreen> createState() => _TokenShopScreenState();
}

class _TokenShopScreenState extends State<TokenShopScreen> {
  int _seenResultSeq = 0;
  String _category = _categoryOrder.first;

  @override
  void initState() {
    super.initState();
    final game = context.read<GameService>();
    _seenResultSeq = game.tokenShopResultSeq;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) game.requestTokenShop();
    });
  }

  void _showResult(GameService game) {
    final l10n = L10n.of(context);
    final reason = game.tokenShopReason;
    // 성공 안내는 무엇을 했는지에 맞춰 고른다. 전에는 reason == null 이면
    // 무조건 "구매했어요"였고, 그래서 이미 가진 말풍선에 장착을 눌러도
    // 토큰이 또 빠진 것처럼 읽혔다 — 장착은 아무 확인도 받지 못했다.
    final text = reason == null
        ? switch (game.tokenShopAction) {
            TokenShopAction.equip => l10n.tokenShopEquipDone,
            TokenShopAction.unequip => l10n.tokenShopUnequipDone,
            // 구매(또는 어느 동작인지 모를 때 — 그때는 구매가 맞을 확률이
            // 높고, 장착은 화면의 '장착 중' 표시로도 확인된다).
            _ => l10n.tokenShopBought,
          }
        : (reason == 'not_enough'
              ? l10n.tokenShopNotEnough
              : l10n.missionsErrGeneric);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(appToastBar(text));
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    return ScenicPage(
      title: L10n.of(context).tokenShopTitle,
      trailing: [TokenBalanceChip(balance: game.tokenBalance)],
      bottom: const SizedBox.shrink(),
      child: _body(context, game),
    );
  }

  Widget _body(BuildContext context, GameService game) {
    final l10n = L10n.of(context);
    final shop = game.tokenShopState;
    if (game.tokenShopResultSeq != _seenResultSeq) {
      _seenResultSeq = game.tokenShopResultSeq;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showResult(game);
      });
    }
    if (shop == null) {
      // 받아오는 중이면 스피너, 실패했으면 재시도 — 미션 화면과 같은 모양.
      // 전에는 늘 스피너여서, 응답이 한 번 유실되면 다시 시도할 방법이 없었다.
      return Center(
        child: game.tokenShopLoading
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
                    onPressed: game.requestTokenShop,
                    child: Text(l10n.missionsRetry),
                  ),
                ],
              ),
      );
    }
    // 상품을 종류(말풍선·방 강조, 앞으로는 배너·테마도)로 묶는다. 종류가 늘어도 위의 탭만
    // 한 칸 늘어나고, 각 종류 안은 격자라서 길게 스크롤하지 않아도 한눈에 보인다.
    final categories = [
      for (final c in _categoryOrder)
        if (shop.products.any((p) => p.slot == c)) c,
      for (final c in {for (final p in shop.products) p.slot})
        if (!_categoryOrder.contains(c)) c,
    ];
    if (categories.isEmpty) return const SizedBox.shrink();
    final current = categories.contains(_category)
        ? _category
        : categories.first;
    final products = shop.products.where((p) => p.slot == current).toList();
    final soft = Cartoon.userText(
      size: TypeScale.caption,
      color: Cartoon.ink.withValues(alpha: 0.78),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: ScenicSegment(
            labels: [for (final c in categories) tokenCategoryName(l10n, c)],
            selected: categories.indexOf(current),
            onSelect: (i) => setState(() => _category = categories[i]),
          ),
        ),
        Expanded(
          child: ListView(
            // 아래 시스템 내비게이션 바(홈 바) 높이만큼 더 띄운다 — 마지막 줄이 가려지지 않게.
            padding: EdgeInsets.fromLTRB(
              14,
              0,
              14,
              28 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(tokenCategoryDesc(l10n, current), style: soft),
              ),
              _grid(context, game, shop, products),
              const SizedBox(height: 14),
              Text(
                l10n.tokenShopHint,
                textAlign: TextAlign.center,
                style: soft,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 상품 격자: 폭에 따라 2칸(폰) 또는 3칸(태블릿·웹).
  static const double _cardPadding = 10;
  static const double _buttonGap = 6;

  Widget _grid(
    BuildContext context,
    GameService game,
    TokenShopState shop,
    List<TokenProduct> products,
  ) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 10.0;
        // Two columns only while the two buttons of an owned card can be read
        // side by side, which depends on the language and the text size.
        final l10n = L10n.of(context);
        final button =
            (c.maxWidth - gap) / 2 / 2 - _cardPadding - _buttonGap / 2;
        final labels = [
          l10n.tokenShopExtend,
          l10n.tokenShopEquip,
          l10n.tokenShopEquipped,
        ];
        final widest = labels.map((label) {
          final painter = TextPainter(
            text: TextSpan(
              text: label,
              style: Cartoon.text(size: TypeScale.body),
            ),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }).reduce(math.max);
        // 16 for the pill's own padding and edge; a tenth of shrinking is fine.
        final fits = widest * 0.9 + 16 <= button;
        final cols = c.maxWidth >= 560 ? 3 : (fits ? 2 : 1);
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final p in products)
              SizedBox(width: w, child: _productCard(context, game, shop, p)),
          ],
        );
      },
    );
  }

  void _confirmBuy(
    BuildContext context,
    GameService game,
    TokenShopState shop,
    TokenProduct p,
  ) {
    final l10n = L10n.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AppDialog(
        title: Text(l10n.shopBuyConfirmTitle),
        content: Text(
          l10n.tokenShopBuyConfirm(
            tokenProductName(l10n, p.key),
            p.price,
            shop.balance,
            shop.balance - p.price,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              game.buyTokenItem(p.key);
            },
            child: Text(p.owned ? l10n.tokenShopExtend : l10n.tokenShopBuy),
          ),
        ],
      ),
    );
  }

  Widget _productCard(
    BuildContext context,
    GameService game,
    TokenShopState shop,
    TokenProduct p,
  ) {
    final l10n = L10n.of(context);
    final canAfford = shop.balance >= p.price;
    // 응답을 기다리는 동안 다시 누르면 같은 요청이 한 번 더 나가고, 서버는 둘 다
    // 정상 구매로 처리한다 — 토큰이 두 번 빠지고 기간도 두 배가 된다.
    final pending = game.isTokenShopPending(p.key);
    // 판매가 내려간 상품은 서버가 거절한다. 눌리게 두면 왜 안 되는지 모른 채
    // 오류만 본다.
    final enabled = p.canBuy && canAfford && !pending;
    final status = !p.canBuy
        ? l10n.tokenShopNotForSale
        : (pending ? l10n.tokenShopBuying : null);
    final soft = Cartoon.userText(
      size: TypeScale.caption,
      color: Cartoon.ink.withValues(alpha: 0.78),
    );
    return Container(
      padding: const EdgeInsets.all(_cardPadding),
      decoration: scenicCard(),
      // 테두리는 위에 덧그린다 — 장착해도 카드 크기가 변하지 않게.
      foregroundDecoration: p.equipped
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scenicGold, width: 2),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 미리보기 칸은 높이를 맞춰서 카드가 가지런히 서게 한다.
          Container(
            height: 52,
            alignment: Alignment.center,
            child: p.kind == 'room_highlight'
                ? RoomHighlightPreview(
                    styleKey: p.key,
                    name: l10n.tokenShopRoomPreviewName,
                  )
                : BubblePreview(
                    styleKey: p.key,
                    text: l10n.tokenShopPreviewText,
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            tokenProductName(l10n, p.key),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Cartoon.text(size: TypeScale.body),
          ),
          // 높이를 고정해 가진 카드와 안 가진 카드가 같게.
          SizedBox(
            height: 18,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(l10n.tokenShopDays(p.days.toString()), style: soft),
                // 가진 상품은 버튼이 연장·장착이라 값을 여기에 둔다.
                if (p.owned) ...[
                  const SizedBox(width: 6),
                  const TokenCoin(size: 14),
                  const SizedBox(width: 3),
                  Text('${p.price}', style: soft),
                ],
              ],
            ),
          ),
          // 보유 기간 줄은 안 가졌어도 자리를 비워 둔다 — 샀다고 카드 높이가 달라지지 않게.
          SizedBox(
            height: 16,
            child: p.owned
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      l10n.tokenShopOwnedUntil(_date(p.ownedUntil!)),
                      style: soft,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 6),
          // 안 가진 상품은 값이 적힌 버튼 하나, 가진 상품은 연장 + 장착.
          SizedBox(
            height: 36,
            child: p.owned
                ? Row(
                    children: [
                      Expanded(
                        child: ScenicPill(
                          label: status ?? l10n.tokenShopExtend,
                          compact: true,
                          outlined: true,
                          onTap: enabled
                              ? () => _confirmBuy(context, game, shop, p)
                              : null,
                        ),
                      ),
                      const SizedBox(width: _buttonGap),
                      Expanded(
                        child: ScenicPill(
                          label: p.equipped
                              ? l10n.tokenShopEquipped
                              : l10n.tokenShopEquip,
                          outlined: p.equipped,
                          compact: true,
                          onTap: () => game.equipTokenItem(
                            p.slot,
                            p.equipped ? null : p.key,
                          ),
                        ),
                      ),
                    ],
                  )
                : ScenicPill(
                    label: status ?? '${p.price}',
                    leading: status == null ? const TokenCoin(size: 18) : null,
                    onTap: enabled
                        ? () => _confirmBuy(context, game, shop, p)
                        : null,
                  ),
          ),
        ],
      ),
    );
  }

  String _date(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
}
