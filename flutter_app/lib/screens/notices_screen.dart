import '../theme/type_scale.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../services/game_service.dart';
import '../theme/cartoon.dart';
import '../widgets/coupon_redeem.dart';
import '../widgets/notice_body.dart';
import '../widgets/scenic_page.dart';
import '../widgets/scenic_table.dart';

class NoticesScreen extends StatefulWidget {
  final Set<int> unreadIds;

  const NoticesScreen({super.key, required this.unreadIds});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  // IDs the user has opened during this screen visit. We dim their NEW
  // badge immediately after backing out of the detail view, even though
  // the global read-set was already updated in initState — widget.unreadIds
  // is the snapshot we display NEW from, so we mask off opened ones here.
  final Set<int> _openedThisVisit = <int>{};

  @override
  void initState() {
    super.initState();
    final game = context.read<GameService>();
    // Both of these call notifyListeners(), and initState runs inside the
    // build phase — a Provider rebuild from here trips "setState() called
    // during build". The read-marking was already deferred; requestNotices
    // was left behind and threw the same assertion the moment this screen
    // opened. They go together.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      game.markCurrentNoticesAsRead();
      game.requestNotices(markReadOnReceive: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);

    return ScenicPage(
      title: l10n.noticeTitle,
      resizeToAvoidBottomInset: kIsWeb ? false : null,
      bottom: const SizedBox.shrink(),
      child: Consumer<GameService>(
        builder: (context, game, _) {
          Widget content;
          if (game.noticesLoading) {
            content = _fillScrollable(
              const CircularProgressIndicator(
                color: Cartoon.orange,
                strokeWidth: 4,
              ),
            );
          } else if (game.noticesError != null) {
            content = _fillScrollable(
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    localizeServiceMessage(
                      game.noticesError!,
                      L10n.of(context),
                    ),
                    style: TextStyle(
                      color: Cartoon.onSurface(const Color(0xFFCC6666)),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => game.requestNotices(),
                    child: Text(l10n.noticeRetry),
                  ),
                ],
              ),
            );
          } else if (game.notices.isEmpty) {
            content = _fillScrollable(
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CartoonFloat(
                    amplitude: 8,
                    child: Image.asset(
                      'assets/dragon_head.webp',
                      width: 90,
                      height: 90,
                      color: Colors.white.withValues(alpha: 0.35),
                      colorBlendMode: BlendMode.modulate,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.noticeEmpty,
                    style: Cartoon.userText(
                      size: TypeScale.bodyLarge,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            );
          } else {
            content = ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                14,
                16,
                14,
                24 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              itemCount: game.notices.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = game.notices[index];
                return CartoonEntrance(
                  key: ValueKey('notice-${item['id']}'),
                  delay: Duration(milliseconds: 40 * index.clamp(0, 7)),
                  from: const Offset(0, 18),
                  // 맨 위 글은 본문 두 줄까지 보여 준다.
                  child: _buildNoticeItem(item, l10n, preview: index == 0),
                );
              },
            );
          }
          return RefreshIndicator(
            onRefresh: () async {
              game.requestNotices();
              await Future.delayed(const Duration(milliseconds: 500));
            },
            child: content,
          );
        },
      ),
    );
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

  Widget _buildNoticeItem(
    Map<String, dynamic> item,
    L10n l10n, {
    bool preview = false,
  }) {
    final title = item['title']?.toString() ?? '';
    final category = item['category']?.toString() ?? 'general';
    final isPinned = item['is_pinned'] == true;
    // 기한이 지났거나 꺼졌거나 소진된 쿠폰은 표시를 떼 — 서버가 coupon_dead 로 알린다
    // (옛 서버는 이 필드를 안 보내므로 없으면 살아 있는 것으로 본다).
    final hasCoupon =
        (item['coupon_code']?.toString() ?? '').isNotEmpty &&
        item['coupon_dead'] != true;
    final publishedAt = _formatShortDate(item['published_at']);
    final titleColor = noticeTitleColor(item['title_color']);
    final noticeId = item['id'];
    final isNew =
        noticeId is int &&
        widget.unreadIds.contains(noticeId) &&
        !_openedThisVisit.contains(noticeId);

    // 첫 줄만 남긴 본문: 마크다운 기호는 뺀다.
    final excerpt = preview
        ? (item['content']?.toString() ?? '')
              .replaceAll(RegExp(r'[*#`>_]+'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim()
        : '';

    // 위 줄: 꼬리표(고정 · NEW · 분류 · 쿠폰)와 날짜. 아래: 제목이 카드 폭을 통째로.
    final card = Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: scenicCard(edge: isNew ? scenicGold : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isPinned)
                      const Icon(
                        Icons.push_pin_rounded,
                        size: 16,
                        color: scenicAccent,
                      ),
                    if (isNew)
                      const _NoticeChip(label: 'NEW', color: Color(0xFFD8431F)),
                    _NoticeChip(
                      label: _categoryLabel(l10n, category),
                      color: _categoryColor(category),
                    ),
                    // Shown on every platform: knowing which post carries a
                    // coupon is worth as much on iOS, where the code itself is
                    // withheld and the reader has to ask.
                    if (hasCoupon) const CouponTag(),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                publishedAt,
                style: Cartoon.userText(
                  size: TypeScale.caption,
                  weight: FontWeight.w500,
                  color: Cartoon.ink.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: Cartoon.userText(
              size: TypeScale.bodyLarge,
              weight: isNew ? FontWeight.w900 : FontWeight.w700,
              height: 1.3,
              // 운영자가 고른 색이 있으면 그 색으로. 목록과 상세가 같아야
              // 눌렀을 때 "다른 글인가" 하지 않는다.
              color: titleColor ?? Cartoon.ink,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (excerpt.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              excerpt,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Cartoon.userText(
                size: TypeScale.caption,
                weight: FontWeight.w500,
                height: 1.6,
                color: Cartoon.ink.withValues(alpha: 0.78),
              ),
            ),
          ],
        ],
      ),
    );

    return CartoonPressable(
      scale: 0.97,
      onTap: () {
        if (noticeId is int) {
          context.read<GameService>().markNoticeRead(noticeId);
          setState(() => _openedThisVisit.add(noticeId));
        }
        _showNoticeDetail(item, l10n);
      },
      child: card,
    );
  }

  void _showNoticeDetail(Map<String, dynamic> item, L10n l10n) {
    final title = item['title']?.toString() ?? '';
    final content = item['content']?.toString() ?? '';
    final category = item['category']?.toString() ?? 'general';
    final publishedAt = _formatShortDate(item['published_at']);
    // Shown everywhere now: the ticket prints the code on every platform and
    // only its redeem stub is gated.
    final couponCode = item['coupon_dead'] == true
        ? ''
        : (item['coupon_code']?.toString() ?? '');

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _NoticeDetailPage(
          title: title,
          content: content,
          category: category,
          publishedAt: publishedAt,
          couponCode: couponCode,
          titleColor: noticeTitleColor(item['title_color']),
        ),
      ),
    );
  }

  String _formatShortDate(dynamic value) {
    try {
      final dt = DateTime.parse(value.toString()).toLocal();
      return '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return '-';
    }
  }

  String _categoryLabel(L10n l10n, String value) {
    switch (value) {
      case 'release':
        return l10n.noticeCategoryRelease;
      case 'update':
        return l10n.noticeCategoryUpdate;
      case 'preview':
        return l10n.noticeCategoryPreview;
      default:
        return l10n.noticeCategoryGeneral;
    }
  }
}

/// A category's fill; the label on it is white.
Color _categoryColor(String value) {
  switch (value) {
    case 'release':
      return const Color(0xFF2C7A52);
    case 'update':
      return scenicAccentInk;
    case 'preview':
      return const Color(0xFF6C49B8);
    default:
      return const Color(0xFF6E5A66);
  }
}

class _NoticeChip extends StatelessWidget {
  const _NoticeChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: Cartoon.text(size: TypeScale.caption, color: Colors.white),
    ),
  );
}

class _NoticeDetailPage extends StatelessWidget {
  final String title;
  final String content;
  final Color? titleColor;
  final String category;
  final String publishedAt;

  /// The coupon this notice hands out, if any.
  final String couponCode;

  const _NoticeDetailPage({
    required this.title,
    required this.content,
    this.titleColor,
    required this.category,
    required this.publishedAt,
    this.couponCode = '',
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final categoryLabel = switch (category) {
      'release' => l10n.noticeCategoryRelease,
      'update' => l10n.noticeCategoryUpdate,
      'preview' => l10n.noticeCategoryPreview,
      _ => l10n.noticeCategoryGeneral,
    };

    return ScenicPage(
      title: l10n.noticeTitle,
      resizeToAvoidBottomInset: kIsWeb ? false : null,
      bottom: const SizedBox.shrink(),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          14,
          16,
          14,
          20 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: scenicCard(radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _NoticeChip(
                    label: categoryLabel,
                    color: _categoryColor(category),
                  ),
                  const Spacer(),
                  Text(
                    publishedAt,
                    style: Cartoon.userText(
                      size: TypeScale.caption,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: Cartoon.userText(
                  size: TypeScale.title,
                  weight: FontWeight.w900,
                  color: titleColor ?? Cartoon.ink,
                ),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: Cartoon.ink.withValues(alpha: 0.12)),
              const SizedBox(height: 14),
              // 마크다운 몇 가지를 알아본다 — 운영자가 이미 **굵게** 를 쓰고
              // 있었는데 별표째로 보였다.
              NoticeBody(content: content),
              // Below the text, not above it: the post says what the coupon is
              // for, and the code is what you act on once you have read that.
              if (couponCode.isNotEmpty) ...[
                const SizedBox(height: 18),
                NoticeCouponBlock(code: couponCode),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
