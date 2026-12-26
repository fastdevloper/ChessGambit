import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:material_ui/material_ui.dart';

import '../../test_container.dart';

void main() {
  group('BoardTheme.gambitForgeTeal', () {
    test('uses #0F766E dark squares and #E6F4F2 light squares', () {
      final colors = BoardTheme.gambitForgeTeal.colors;
      expect(colors.darkSquare, const Color(0xFF0F766E));
      expect(colors.lightSquare, const Color(0xFFE6F4F2));
      expect(BoardTheme.gambitForgeTeal.gifApiName, 'green');
    });

    test('custom Emerald and Slate themes expose expected palettes and GIF fallbacks', () {
      expect(BoardTheme.chessGambitEmerald.colors.darkSquare, const Color(0xFF14532D));
      expect(BoardTheme.chessGambitEmerald.colors.lightSquare, const Color(0xFFDCFCE7));
      expect(BoardTheme.chessGambitEmerald.gifApiName, 'green');

      expect(BoardTheme.chessGambitSlate.colors.darkSquare, const Color(0xFF334155));
      expect(BoardTheme.chessGambitSlate.colors.lightSquare, const Color(0xFFE2E8F0));
      expect(BoardTheme.chessGambitSlate.gifApiName, 'grey');
    });

    test('fromJson keeps brown fallback for missing or unknown boardTheme values', () {
      final missingJson = BoardPrefs.defaults.toJson()..remove('boardTheme');
      expect(BoardPrefs.fromJson(missingJson).boardTheme, BoardTheme.brown);

      final unknownJson = BoardPrefs.defaults.toJson()..['boardTheme'] = 'nonexistentTheme';
      expect(BoardPrefs.fromJson(unknownJson).boardTheme, BoardTheme.brown);
    });

    test('toggleGambitForgeTheme switches between gambitForgeTeal and fallback', () async {
      final container = await makeContainer();
      final notifier = container.read(boardPreferencesProvider.notifier);

      expect(container.read(boardPreferencesProvider).boardTheme, BoardTheme.gambitForgeTeal);

      await notifier.toggleGambitForgeTheme();
      expect(container.read(boardPreferencesProvider).boardTheme, BoardTheme.brown);

      await notifier.toggleGambitForgeTheme();
      expect(container.read(boardPreferencesProvider).boardTheme, BoardTheme.gambitForgeTeal);

      await notifier.toggleGambitForgeTheme(fallback: BoardTheme.blue);
      expect(container.read(boardPreferencesProvider).boardTheme, BoardTheme.blue);

      await notifier.toggleGambitForgeTheme(fallback: BoardTheme.blue);
      expect(container.read(boardPreferencesProvider).boardTheme, BoardTheme.gambitForgeTeal);
    });
  });
}
