import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_assets_service.dart';
import '../theme/cartoon.dart';
import 'scenic_lobby.dart';

/// A full-screen notice: the art, the mascot over it, and one card at the
/// bottom that says what happened and what to do. Used before login too, so
/// it asks nothing of GameService.
class ScenicArtPage extends StatelessWidget {
  const ScenicArtPage({super.key, required this.card});

  /// What goes in the card.
  final Widget card;

  @override
  Widget build(BuildContext context) {
    const bundled = AssetImage('assets/background.webp');
    final image =
        context.watch<AppAssetsService?>()?.backgroundImage ?? bundled;
    final short = MediaQuery.sizeOf(context).height < 640;
    return Theme(
      data: cartoonTheme(Theme.of(context)),
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: image,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  const Image(image: bundled, fit: BoxFit.cover),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - 40,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            top: short ? 0 : 48,
                            bottom: 16,
                          ),
                          child: CartoonEntrance(
                            from: const Offset(0, -40),
                            child: CartoonFloat(
                              amplitude: 6,
                              child: Image.asset(
                                'assets/dragon_head.webp',
                                width: short ? 130 : 190,
                              ),
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: CartoonEntrance(
                            delay: const Duration(milliseconds: 160),
                            from: const Offset(0, 30),
                            pop: false,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(
                                22,
                                24,
                                22,
                                20,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(28),
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: scenicPaper,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x73280A14),
                                    blurRadius: 30,
                                    offset: Offset(0, 12),
                                  ),
                                ],
                              ),
                              child: card,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
