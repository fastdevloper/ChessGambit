import 'package:auto_size_text/auto_size_text.dart';
import 'package:lichess_mobile/src/utils/l10n_context.dart';
import 'package:material_ui/material_ui.dart';

class const AppBarLichessTitle({super.key, final double iconSize = 24}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: .middle,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(iconSize * 0.22),
              child: Image.asset(
                'assets/images/chessgambit_logo.png',
                width: iconSize,
                height: iconSize,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const TextSpan(text: ' chess'),
          TextSpan(
            text: 'gambit',
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// A widget that displays a title in the app bar with auto-sizing text.
class const AppBarTitleText(
  final String text, {
  super.key,
  final double? minFontSize,
  final double? maxFontSize,
  final int maxLines = 1,
}) extends StatelessWidget {
  this : assert(maxLines > 0 && maxLines <= 2);

  @override
  Widget build(BuildContext context) {
    return AutoSizeText(
      text,
      maxLines: maxLines,
      style: maxLines > 1 ? const TextStyle(height: 1) : null,
      minFontSize: minFontSize ?? 15.0,
      maxFontSize:
          maxFontSize ??
          (maxLines > 1 ? 18 : AppBarTheme.of(context).titleTextStyle?.fontSize ?? 20.0),
      overflow: TextOverflow.ellipsis,
    );
  }
}

class const LichessMessage({
  super.key,
  final TextStyle? style,
  final TextAlign textAlign = TextAlign.start,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final trans = context.l10n.xIsAFreeYLibreOpenSourceChessServer(
      'chessgambit',
      context.l10n.really,
    );
    return Text(trans, style: style, textAlign: textAlign);
  }
}

/// An icon that represents opening a button or a link in a external application.
class const OpenInNewIcon() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Icon(Icons.open_in_new, size: 18);
  }
}
