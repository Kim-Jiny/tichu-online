import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/cartoon.dart';

/// The colour that stands for each game.
///
/// The room-creation picker is where people learn which colour is which game,
/// so that is the palette everywhere else has to agree with. It was written out
/// by hand in three places and the profile popup had drifted to a different
/// four — purple Tichu, green Mighty — which made the same game look like two.
Color gameTypeColor(String gameType) {
  switch (gameType) {
    case 'skull_king':
      return Cartoon.onSurface(const Color(0xFF21455F));
    case 'love_letter':
      return Cartoon.onSurface(const Color(0xFFE91E63));
    case 'mighty':
      return Cartoon.onSurface(const Color(0xFF5C6BC0));
    default:
      return const Color(0xFF64B5F6);
  }
}

/// The painted picture that stands for each game; any other key, including
/// null for "every game", gets the hand of cards.
String gameTypeAsset(String? gameType) => switch (gameType) {
  'tichu' ||
  'skull_king' ||
  'love_letter' ||
  'mighty' => 'assets/icons/lobby_$gameType.webp',
  _ => 'assets/icons/lobby_all.webp',
};

/// [gameTypeAsset] as a widget, sized like an [Icon] of the same [size]. It
/// carries its own colours, so unlike a glyph it takes no tint.
Widget gameTypeSymbol(String? gameType, {double size = 20}) => Image.asset(
  gameTypeAsset(gameType),
  width: size,
  height: size,
  fit: BoxFit.contain,
  excludeFromSemantics: true,
);

/// The game's name, in the player's language.
String gameTypeLabel(L10n l10n, String gameType) {
  switch (gameType) {
    case 'skull_king':
      return l10n.lobbySkullKing;
    case 'love_letter':
      return l10n.lobbyLoveLetter;
    case 'mighty':
      return l10n.lobbyMighty;
    default:
      return l10n.lobbyTichu;
  }
}

/// Text colour to put on top of [gameTypeColor] when it is used as a fill.
///
/// Tichu's blue is light enough that white on it is hard to read, so it takes
/// dark text while the other three take white.
Color gameTypeOnColor(String gameType) {
  return gameTypeColor(gameType).computeLuminance() > 0.42
      ? Cartoon.onSurface(const Color(0xFF1B3A50))
      : Colors.white;
}
