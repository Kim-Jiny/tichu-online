import '../theme/type_scale.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../widgets/scenic_page.dart';
import '../widgets/scenic_table.dart';
import '../widgets/game_chrome.dart' show gameButton;
import '../services/iap_service.dart';
import '../widgets/gold_icon.dart';

class GoldShopScreen extends StatefulWidget {
  const GoldShopScreen({super.key});

  @override
  State<GoldShopScreen> createState() => _GoldShopScreenState();
}

class _GoldShopScreenState extends State<GoldShopScreen> {
  // Null on web: in_app_purchase has no web implementation, so there is no
  // store to start, no ProductDetails to resolve, and nothing to detach in
  // dispose(). Web pays by bank transfer instead (see _buildBankPanel).
  IapService? _iap;
  bool _storeReady = false;
  bool _storeUnavailable = false;
  bool _detailsRequested = false;
  String? _busyProductId;
  Map<String, ProductDetails> _details = {};

  @override
  void initState() {
    super.initState();
    final game = context.read<GameService>();
    if (!kIsWeb) {
      // Use the APP-LIVED instance (not a screen-scoped one) so pending-purchase
      // reconciliation keeps working after this screen is closed.
      game.ensureIapStarted();
      final iap = game.iap!;
      _iap = iap;
      iap
        ..onSuccess = _handleSuccess
        ..onError = _handleError
        ..onPending = () {
          // L10n.of(context) 는 _toast 의 가드보다 먼저 평가된다. 화면이
          // 사라진 뒤에 이 콜백이 불리면 죽은 context 에서 번역을 읽게
          // 되는데, _buy 의 주석이 경계하는 바로 그 상황이다.
          // (dispose 가 콜백을 떼므로 창은 좁지만, 떼기 전에 불릴 수 있다)
          if (!mounted) return;
          _toast(L10n.of(context).goldPaymentProcessing);
        }
        ..onSettled = (_) {
          if (mounted) setState(() => _busyProductId = null);
        };
      _initStore();
    }
    // requestGoldProducts() calls notifyListeners() synchronously. initState
    // can run mid-build (e.g. this screen re-inflated during a GameService-
    // triggered ShopScreen rebuild after a prior purchase), so defer it to
    // after the current frame to avoid "notifyListeners during build".
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      game.requestGoldProducts();
      game.requestBankDepositInfo();
    });
  }

  Future<void> _initStore() async {
    final iap = _iap;
    if (iap == null) return;
    await iap.init();
    if (!mounted) return;
    setState(() {
      _storeReady = iap.isAvailable;
      _storeUnavailable = !iap.isAvailable;
    });
  }

  // Server list arrives via WS after requestGoldProducts(); once we have the
  // product ids, resolve their store price/currency exactly once.
  Future<void> _loadStoreDetails(List<Map<String, dynamic>> products) async {
    final iap = _iap;
    if (iap == null || _detailsRequested || !_storeReady || products.isEmpty) {
      return;
    }
    _detailsRequested = true;
    final ids = products
        .map((p) => p['product_id']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
    final details = await iap.loadProducts(ids);
    if (!mounted) return;
    setState(() {
      _details = {for (final d in details) d.id: d};
    });
  }

  void _handleSuccess(int granted, int newGold) {
    if (!mounted) return;
    if (granted <= 0) {
      _toast(L10n.of(context).goldPaymentAlreadyProcessed);
      return;
    }
    // Real-money purchase deserves a clear confirmation (not just a 3s toast),
    // and should surface the new balance.
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Cartoon.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: Cartoon.ink, width: 2.5),
        ),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Cartoon.green,
              size: 56,
            ),
            const SizedBox(height: 14),
            Text(
              L10n.of(ctx).goldPaymentComplete,
              style: Cartoon.text(size: TypeScale.title),
            ),
            const SizedBox(height: 8),
            Text(
              L10n.of(ctx).goldGranted(_fmt(granted)),
              style: Cartoon.userText(
                size: TypeScale.bodyLarge,
                weight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              L10n.of(ctx).goldBalanceNow(_fmt(newGold)),
              style: Cartoon.text(
                size: TypeScale.body,
                color: Cartoon.onSurface(const Color(0xFFB35B19)),
              ),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          gameButton(
            L10n.of(ctx).commonOk,
            () => Navigator.of(ctx).pop(),
            height: 44,
            size: TypeScale.title,
          ),
        ],
      ),
    );
  }

  void _handleError(String message) {
    if (!mounted) return;
    _toast(L10n.of(context).goldPaymentFailed(message));
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _buy(Map<String, dynamic> product) async {
    final iap = _iap;
    if (iap == null) return;
    final id = product['product_id']?.toString() ?? '';
    final pd = _details[id];
    // Resolved before the await: the store call can outlive this screen, and
    // reading localizations off a dead context is an error.
    final l10n = L10n.of(context);
    if (pd == null) {
      _toast(l10n.goldStoreLoadFailed);
      return;
    }
    setState(() => _busyProductId = id);
    try {
      await iap.buy(pd);
    } catch (e) {
      if (mounted) setState(() => _busyProductId = null);
      _toast(l10n.goldPurchaseStartFailed('$e'));
    }
  }

  @override
  void dispose() {
    // The IAP service is app-lived (owned by GameService) — do NOT dispose it
    // here or pending-purchase reconciliation would stop. Just detach our UI
    // callbacks so this screen's State can be GC'd; background reconciliation
    // (verify + completePurchase + balance update) continues without them.
    final iap = _iap;
    if (iap != null) {
      if (identical(iap.onSuccess, _handleSuccess)) iap.onSuccess = null;
      if (identical(iap.onError, _handleError)) iap.onError = null;
      iap.onPending = null;
      iap.onSettled = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameService>();
    return ScenicPage(
      title: L10n.of(context).goldChargeTitle,
      trailing: [
        Container(
          padding: const EdgeInsets.fromLTRB(9, 6, 13, 6),
          decoration: BoxDecoration(
            color: scenicGlass,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scenicGlassEdge),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GoldIcon(size: 20, amount: game.gold),
              const SizedBox(width: 6),
              Text(
                _fmt(game.gold),
                style: Cartoon.text(
                  size: TypeScale.bodyLarge,
                  color: scenicGold,
                ),
              ),
            ],
          ),
        ),
      ],
      bottom: const SizedBox.shrink(),
      child: _buildBody(game),
    );
  }

  Widget _buildBody(GameService game) {
    if (_storeUnavailable) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            L10n.of(context).goldIapUnavailable,
            textAlign: TextAlign.center,
            style: Cartoon.userText(
              size: TypeScale.body,
              color: Cartoon.ink.withValues(alpha: 0.78),
            ),
          ),
        ),
      );
    }
    if (game.goldProductsLoading && game.goldProducts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final products = game.goldProducts;
    if (products.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              L10n.of(context).goldNoProducts,
              style: Cartoon.userText(
                size: TypeScale.body,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
            TextButton(
              onPressed: game.requestGoldProducts,
              child: Text(L10n.of(context).noticeRetry),
            ),
          ],
        ),
      );
    }
    // Trigger store lookup after the server list is in.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _loadStoreDetails(products),
    );

    // Best bonus rate gets a marker, so the tiers are comparable at a glance
    // instead of five near-identical rows.
    var bestPct = 0;
    for (final p in products) {
      final base = (p['gold_amount'] ?? 0) as int;
      final bonus = (p['bonus_gold'] ?? 0) as int;
      if (base > 0) {
        final pct = ((bonus / base) * 100).round();
        if (pct > bestPct) bestPct = pct;
      }
    }

    // On web the account panel follows the tiers, ahead of the fine print.
    const bank = kIsWeb ? 1 : 0;
    return ListView.builder(
      padding: EdgeInsets.only(
        top: 14,
        bottom: 20 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      itemCount: products.length + bank + 1,
      itemBuilder: (context, i) {
        if (bank == 1 && i == products.length) return _buildBankPanel(game);
        if (i == products.length + bank) return _purchaseNotice();
        return CartoonEntrance(
          key: ValueKey('gold-${products[i]['product_id']}'),
          delay: Duration(milliseconds: 60 * i.clamp(0, 6)),
          from: const Offset(0, 22),
          child: _buildTierRow(products[i], bestPct, i, products.length),
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Bank transfer — web only.
  //
  // A browser has no store to buy from, and unlike the app there is no store
  // policy forbidding us from taking the money directly. So the web shop
  // shows an account number, the player transfers, and an admin grants the
  // gold by hand after checking the bank statement. Nothing here moves gold
  // on its own.
  // ---------------------------------------------------------------------

  Widget _buildBankPanel(GameService game) {
    final l10n = L10n.of(context);
    final info = game.bankDepositInfo;
    // Not answered yet, or the admin hasn't configured an account. Both mean
    // "you can't pay right now" — say so rather than showing a dead panel.
    if (info == null || info['enabled'] != true) {
      return Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
        padding: const EdgeInsets.all(14),
        decoration: scenicCard(),
        child: Text(
          l10n.goldBankUnavailable,
          style: Cartoon.userText(
            size: TypeScale.caption,
            weight: FontWeight.w500,
            color: Cartoon.ink.withValues(alpha: 0.78),
          ),
        ),
      );
    }

    final account = info['account']?.toString() ?? '';
    final bank = info['bank']?.toString() ?? '';
    final holder = info['holder']?.toString() ?? '';
    final note = info['note']?.toString() ?? '';
    final channelUrl = info['channelUrl']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: scenicCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_balance,
                size: 17,
                color: Cartoon.onSurface(const Color(0xFFB07A12)),
              ),
              const SizedBox(width: 6),
              Text(
                l10n.goldBankSectionTitle,
                style: Cartoon.text(size: TypeScale.body),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _bankRow(l10n.goldBankLabelBank, bank),
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _bankRow(l10n.goldBankLabelAccount, account)),
              // A 14-digit account number is exactly the thing nobody should
              // be retyping into a banking app from memory.
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: account));
                  _toast(l10n.goldBankCopied);
                },
                icon: const Icon(Icons.copy, size: 14),
                label: Text(
                  l10n.goldBankCopy,
                  style: const TextStyle(fontSize: TypeScale.caption),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: Cartoon.onSurface(const Color(0xFFB07A12)),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
          if (holder.isNotEmpty) ...[
            const SizedBox(height: 3),
            _bankRow(l10n.goldBankLabelHolder, holder),
          ],
          const SizedBox(height: 9),
          Text(
            l10n.goldBankHowTo,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w500,
              color: Cartoon.onSurface(const Color(0xFF7A6A62)),
              height: 1.45,
            ),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              note,
              style: Cartoon.userText(
                size: TypeScale.caption,
                weight: FontWeight.w600,
                color: Cartoon.onSurface(const Color(0xFFB35B19)),
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            l10n.goldBankManualNotice,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w500,
              color: Cartoon.onSurface(const Color(0xFF9A8A82)),
              height: 1.4,
            ),
          ),
          // Escape hatch for "I paid but it wasn't confirmed". The in-app
          // inquiry form is text-only, and settling those cases needs a
          // transfer receipt — an image. The Kakao channel can take one.
          if (channelUrl.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(channelUrl),
                  // New tab: on a phone this hands off to the KakaoTalk app,
                  // and taking the game's tab with it would end their session.
                  webOnlyWindowName: '_blank',
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.chat_bubble_outline, size: 15),
                label: Text(
                  l10n.goldBankContactChannel,
                  style: const TextStyle(fontSize: TypeScale.caption),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Cartoon.onSurface(const Color(0xFF3C1E1E)),
                  backgroundColor: const Color(0xFFFEE500),
                  side: BorderSide.none,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bankRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        SizedBox(
          width: 58,
          child: Text(
            label,
            style: Cartoon.userText(
              size: TypeScale.caption,
              weight: FontWeight.w500,
              color: Cartoon.onSurface(const Color(0xFF9A8A82)),
            ),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: Cartoon.text(size: TypeScale.body),
          ),
        ),
      ],
    );
  }

  // "I've sent the money" — collects the depositor name (the only thing that
  // ties a line on a bank statement to an account) and pings the admins.
  Future<void> _claimDeposit(Map<String, dynamic> product) async {
    final game = context.read<GameService>();
    final l10n = L10n.of(context);
    final id = product['product_id']?.toString() ?? '';
    final price = (product['price_krw'] ?? 0) as int;
    if (id.isEmpty || price <= 0) return;

    final controller = TextEditingController(text: game.playerName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Cartoon.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: Cartoon.ink, width: 2.5),
        ),
        scrollable: true,
        title: Text(
          l10n.goldBankDialogTitle,
          style: Cartoon.userText(
            size: TypeScale.title,
            weight: FontWeight.w500,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.goldBankDialogAmount(_krw(price)),
              style: Cartoon.userText(
                size: TypeScale.body,
                weight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              style: Cartoon.userText(size: TypeScale.bodyLarge),
              controller: controller,
              autofocus: true,
              maxLength: 40,
              decoration:
                  Cartoon.inputDecoration(
                    hint: l10n.goldBankDepositorHint,
                    radius: 14,
                  ).copyWith(
                    labelText: l10n.goldBankDepositorLabel,
                    counterText: '',
                    isDense: true,
                  ),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: TextButton.styleFrom(foregroundColor: Cartoon.ink),
            child: Text(
              l10n.commonCancel,
              style: Cartoon.text(size: TypeScale.bodyLarge),
            ),
          ),
          gameButton(
            l10n.goldBankSubmit,
            () => Navigator.of(ctx).pop(true),
            height: 44,
            size: TypeScale.bodyLarge,
          ),
        ],
      ),
    );
    // The dialog owns the controller's lifetime; read the value before it goes.
    final depositor = controller.text.trim();
    controller.dispose();
    if (confirmed != true || depositor.isEmpty || !mounted) return;

    setState(() => _busyProductId = id);
    final result = await game.requestBankDeposit(id, depositor);
    if (!mounted) return;
    setState(() => _busyProductId = null);
    if (result['success'] == true) {
      _toast(l10n.goldBankRequestSent);
    } else if (result['timeout'] == true) {
      _toast(l10n.goldBankRequestTimeout);
    } else {
      _toast(result['message']?.toString() ?? l10n.goldBankRequestTimeout);
    }
  }

  String _krw(int won) => '₩${_fmt(won)}';

  Widget _buildTierRow(
    Map<String, dynamic> product,
    int bestPct,
    int index,
    int count,
  ) {
    final id = product['product_id']?.toString() ?? '';
    final base = (product['gold_amount'] ?? 0) as int;
    final bonus = (product['bonus_gold'] ?? 0) as int;
    final total = base + bonus;
    // Computed from base/bonus so the % is always correct and shown even if the
    // admin label omits it.
    final bonusPct = base > 0 ? ((bonus / base) * 100).round() : 0;
    final isBest = bonusPct > 0 && bonusPct == bestPct;
    final pd = _details[id];
    final busy = _busyProductId == id;
    // Web has no store to resolve a price from — the won price comes down with
    // the product row, so the button is ready as soon as the list is.
    final priceKrw = (product['price_krw'] ?? 0) as int;
    final priceLabel = kIsWeb ? _krw(priceKrw) : pd?.price;
    final pending = busy || priceLabel == null || (kIsWeb && priceKrw <= 0);

    // Five identical coin icons said nothing about which tier was which. The
    // art itself steps with the amount (coin → pile → hoard) and grows with it,
    // so the ladder is readable before any number is. No plate behind it — the
    // art already reads as gold, and the tinted square only boxed it in.
    final t = count > 1 ? index / (count - 1) : 0.0;
    final artSize = 34 + 12 * t;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: scenicCard(),
      foregroundDecoration: isBest
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scenicGold, width: 2),
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Center(
              child: GoldIcon(size: artSize, amount: total),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _fmt(total),
                          maxLines: 1,
                          style: Cartoon.text(size: TypeScale.headline),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      L10n.of(context).goldUnit,
                      style: Cartoon.userText(
                        size: TypeScale.caption,
                        weight: FontWeight.w600,
                        color: Cartoon.ink.withValues(alpha: 0.78),
                      ),
                    ),
                    if (bonus > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Cartoon.surface(const Color(0xFFE8F5E9)),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+$bonusPct%',
                          style: Cartoon.text(
                            size: TypeScale.caption,
                            color: Cartoon.onSurface(const Color(0xFF2E7D32)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (bonus > 0) ...[
                  const SizedBox(height: 2),
                  // "최대 혜택" sits here, not up with the amount: on the top
                  // line a third chip squeezed the biggest tier's number until
                  // it rendered smaller than the cheaper ones.
                  // Wrap, not Row: German needs a wider "best value" badge and
                  // the bonus line lost its last word to an ellipsis on the very
                  // tier the badge is advertising.
                  Wrap(
                    spacing: 5,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (isBest)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Cartoon.surface(const Color(0xFFFFF3E0)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            L10n.of(context).goldBestValue,
                            style: Cartoon.text(
                              size: TypeScale.micro,
                              color: Cartoon.onSurface(const Color(0xFFE07A1F)),
                            ),
                          ),
                        ),
                      Text(
                        // Shorter than "기본 X + 보너스 Y": with the badge beside
                        // it, that form got ellipsised exactly on the tier it
                        // mattered for.
                        L10n.of(context).goldBonusIncluded(_fmt(bonus)),
                        style: Cartoon.userText(
                          size: TypeScale.caption,
                          weight: FontWeight.w500,
                          color: Cartoon.onSurface(const Color(0xFF2E7D32)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          // The price IS the button — there is nothing else to press on a row.
          SizedBox(
            width: kIsWeb ? 116 : 98,
            child: _priceButton(
              filled: isBest,
              pending: pending,
              priceLabel: priceLabel,
              onTap: () => kIsWeb ? _claimDeposit(product) : _buy(product),
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceButton({
    required bool filled,
    required bool pending,
    required String? priceLabel,
    required VoidCallback onTap,
  }) {
    final ink = filled ? Colors.white : scenicAccentInk;
    return CartoonPressable(
      onTap: pending ? null : onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          color: filled && !pending ? null : Cartoon.paper,
          gradient: filled && !pending
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF08A4B), Color(0xFFCE4A2A)],
                )
              : null,
          border: Border.all(
            color: scenicAccent.withValues(alpha: pending ? 0.4 : 1),
            width: 1.6,
          ),
        ),
        // Spinner both while the purchase is in-flight AND while the store
        // price is still resolving (pd == null) — clearer than a disabled
        // "..." that looks broken.
        child: pending
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: scenicAccent,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      priceLabel!,
                      style: Cartoon.text(
                        size: TypeScale.bodyLarge,
                        color: ink,
                      ),
                    ),
                    // The price alone reads as "buy now" — on web it isn't:
                    // the money moves in a banking app first, and this button
                    // only tells us about it afterwards.
                    if (kIsWeb)
                      Text(
                        L10n.of(context).goldBankConfirm,
                        style: Cartoon.text(
                          size: TypeScale.caption,
                          color: ink,
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  // Pre-purchase disclosure required by 전자상거래법 / 콘텐츠이용자보호지침.
  // Wording is a baseline; the seller is responsible for final/legal review
  // and for filling real 사업자정보 into the EULA/privacy policy.
  //
  // The two lines that actually change a purchase decision (no cash-out, spent
  // gold is not refundable) stay visible; the procedural rest is one tap away.
  // A six-bullet wall used to take a third of the screen above the fold.
  Widget _purchaseNotice() {
    final muted = Cartoon.userText(
      size: TypeScale.caption,
      weight: FontWeight.w500,
      color: Cartoon.ink.withValues(alpha: 0.78),
      height: 1.5,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      decoration: scenicCard(),
      child: Theme(
        // Strips the ExpansionTile's own divider lines, which fight the border.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L10n.of(context).goldNoticeTitle,
              style: Cartoon.text(size: TypeScale.body),
            ),
            const SizedBox(height: 6),
            Text(L10n.of(context).goldNoticeBody, style: muted),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              minTileHeight: 40,
              title: Text(
                L10n.of(context).goldNoticeMore,
                style: Cartoon.userText(
                  size: TypeScale.caption,
                  weight: FontWeight.w600,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
              children: [
                Text(L10n.of(context).goldNoticeDetails, style: muted),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}
