import '../theme/type_scale.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/cartoon.dart';
import '../widgets/scenic_art_page.dart';
import '../widgets/scenic_lobby.dart';

/// 강제 업데이트 화면.
///
/// 이 버전 미만의 앱은 서버가 쓸 수 없게 막는다. 막힌 사람이 보는 첫 화면이라, 겁주는 경고
/// 대신 "새 버전이 나왔어요" 라는 반가운 소식처럼 — 귀여운 용, 짧은 설명, 큰 버튼 하나.
/// 웹에서는 설치할 게 없어서 새로고침이 곧 업데이트다(문구와 버튼이 다르다).
class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({
    super.key,
    required this.isWeb,
    required this.onPressed,
  });

  final bool isWeb;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ScenicArtPage(
      card: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.appForceUpdateTitle,
            textAlign: TextAlign.center,
            style: Cartoon.text(size: TypeScale.headline),
          ),
          const SizedBox(height: 10),
          Text(
            // 웹: 새로고침이 곧 업데이트(페이지는 늘 최신 번들을 준다).
            isWeb ? l10n.appForceUpdateBodyWeb : l10n.appForceUpdateBody,
            textAlign: TextAlign.center,
            style: Cartoon.userText(
              size: TypeScale.body,
              weight: FontWeight.w600,
              height: 1.6,
              color: Cartoon.ink.withValues(alpha: 0.78),
            ),
          ),
          const SizedBox(height: 18),
          ScenicPrimaryButton(
            label: isWeb
                ? l10n.appForceUpdateButtonWeb
                : l10n.appForceUpdateButton,
            onTap: onPressed,
          ),
          const SizedBox(height: 14),
          Text(
            l10n.appForceUpdateLater,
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
}
