import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/settings/general_preferences.dart';
import 'package:lichess_mobile/src/network/server_status.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/screen.dart';
import 'package:material_ui/material_ui.dart';

/// Message shown in place of the content that needs the lichess server, when
/// that server is unavailable.
///
/// Like the website, which serves a different page in each case, this
/// distinguishes planned maintenance from an outage.
///
/// This is laid out as a plain column so it can either be embedded among other
/// widgets, as on the home tab where offline content is kept around it, or fill
/// a whole screen.
class const ServerOutageDisplay({super.key}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final logo = isDark ? 'assets/images/logo-white.webp' : 'assets/images/logo-black.webp';

    final isMaintenance = ref.watch(serverStatusProvider) == ServerStatus.maintenance;
    // The drawing is a solid picture that would sit awkwardly on top of a background image, so it
    // is only shown over a plain background.
    final hasBackgroundImage = ref.watch(
      generalPreferencesProvider.select((prefs) => prefs.backgroundImage != null),
    );
    final textStyle = Theme.of(context).textTheme.bodyLarge;

    return Padding(
      padding: Styles.bodyPadding,
      child: Column(
        mainAxisAlignment: .center,
        children: [
          if (isMaintenance || hasBackgroundImage)
            Image.asset(logo, width: 150)
          else ...[
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: switch (getScreenType(context)) {
                  ScreenType.tablet => 460.0,
                  ScreenType.desktop => 560.0,
                  _ => double.infinity,
                },
              ),
              child: Image.asset('assets/images/maintenance.webp'),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            isMaintenance
                ? 'The server is undergoing scheduled maintenance. We expect to be back very soon.'
                : 'The server is down. We expect to be back very soon. Thanks for your patience.',
            textAlign: TextAlign.center,
            style: textStyle,
          ),
        ],
      ),
    );
  }
}
