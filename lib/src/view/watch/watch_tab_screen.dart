import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/tv/featured_player.dart';
import 'package:lichess_mobile/src/model/tv/tv_channel.dart';
import 'package:lichess_mobile/src/model/tv/tv_game.dart';
import 'package:lichess_mobile/src/model/tv/tv_repository.dart';
import 'package:lichess_mobile/src/network/connectivity.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/tab_navigation.dart';
import 'package:lichess_mobile/src/utils/focus_detector.dart';
import 'package:lichess_mobile/src/utils/l10n_context.dart';
import 'package:lichess_mobile/src/utils/screen.dart';
import 'package:lichess_mobile/src/view/account/account_menu.dart';
import 'package:lichess_mobile/src/view/watch/live_tv_channels_screen.dart';
import 'package:lichess_mobile/src/view/watch/tv_screen.dart';
import 'package:lichess_mobile/src/widgets/haptic_refresh_indicator.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:lichess_mobile/src/widgets/server_outage_display.dart';
import 'package:lichess_mobile/src/widgets/shimmer.dart';
import 'package:lichess_mobile/src/widgets/user.dart';
import 'package:material_ui/material_ui.dart';

final featuredChannelsProvider = FutureProvider.autoDispose<IList<TvGameSnapshot>>((ref) async {
  final repository = ref.watch(tvRepositoryProvider);
  final channels = await repository.channels();
  return TvChannel.values
      .map((channel) => MapEntry(channel, channels[channel]))
      .where((entry) => entry.value != null)
      .map(
        (entry) => TvGameSnapshot(
          channel: entry.key,
          id: entry.value!.id,
          orientation: entry.value!.side ?? Side.white,
          player: FeaturedPlayer(
            name: entry.value!.user.name,
            title: entry.value!.user.title,
            side: entry.value!.side ?? Side.white,
            rating: entry.value!.rating,
          ),
        ),
      )
      .toIList();
});

class const WatchTabScreen({super.key}) extends ConsumerStatefulWidget {
  @override
  _WatchScreenState createState() => _WatchScreenState();
}

class _WatchScreenState() extends ConsumerState<WatchTabScreen> {
  final _androidRefreshKey = GlobalKey<RefreshIndicatorState>();
  DateTime? _focusLostAt;

  @override
  Widget build(BuildContext context) {
    final connectionStatus = ref.watch(lichessConnectionStatusProvider);
    return FocusDetector(
      onFocusLost: () {
        _focusLostAt = DateTime.now();
      },
      onFocusRegained: () {
        if (context.mounted && _focusLostAt != null) {
          final duration = DateTime.now().difference(_focusLostAt!);
          if (duration.inSeconds < 10) {
            return;
          }
          _refreshData();
        }
      },
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (bool didPop, _) {
          if (!didPop) {
            ref.read(currentBottomTabProvider.notifier).state = BottomTab.home;
          }
        },
        child: PlatformScaffold(
          appBar: PlatformAppBar(
            title: Text(context.l10n.watch),
            centerTitle: false,
            actions: const [AccountMenuButton()],
          ),
          body: switch (connectionStatus) {
            LichessConnectionStatus.online => HapticRefreshIndicator(
              key: _androidRefreshKey,
              onRefresh: _refreshData,
              child: const _Body(),
            ),
            // Pulling to refresh is not gated on the connectivity status: the device may be marked
            // offline while its network is back, and the responses to these requests are what tell
            // the connectivity check to run again.
            LichessConnectionStatus.networkDown => HapticRefreshIndicator(
              onRefresh: _refreshData,
              child: const CustomScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text('No internet connection.', style: Styles.noResultTextStyle),
                    ),
                  ),
                ],
              ),
            ),
            // Nothing on this tab works without the server, so the outage message
            // takes the whole screen. Pulling to refresh is the way out of it:
            // the requests it makes update the server status on their own.
            LichessConnectionStatus.serverMaintenance ||
            LichessConnectionStatus.serverDown => HapticRefreshIndicator(
              onRefresh: _refreshData,
              child: const CustomScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                slivers: [SliverFillRemaining(hasScrollBody: false, child: ServerOutageDisplay())],
              ),
            ),
          },
        ),
      ),
    );
  }

  Future<void> _refreshData() async {
    if (!mounted) return;
    return await _doRefreshDataForRef(ref);
  }
}

class const _Body() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featuredChannels = ref.watch(featuredChannelsProvider);
    return ListView(
      controller: watchScrollController,
      children: [_WatchTvWidget(featuredChannels)],
    );
  }
}

Future<void> _doRefreshDataForRef(WidgetRef ref) async {
  try {
    await Future.wait([ref.refresh(featuredChannelsProvider.future)]);
  } catch (_) {
    // Refreshing while the server is unavailable is expected to fail. Each
    // provider surfaces its own error, and the failed responses are what keep
    // the server status up to date, so there is nothing to do here.
  }
}

class const _WatchTvWidget(final AsyncValue<IList<TvGameSnapshot>> featuredChannels)
    extends ConsumerWidget {
  static const _handsetFeaturedChannelsSet = ISetConst({
    TvChannel.best,
    TvChannel.bullet,
    TvChannel.blitz,
    TvChannel.rapid,
    TvChannel.classical,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTablet = isTabletOrLarger(context);
    return featuredChannels.when(
      data: (data) {
        if (data.isEmpty) {
          return const SizedBox.shrink();
        }
        return ListSection(
          header: const Text('chessgambit TV'),
          hasLeading: true,
          onHeaderTap: () => Navigator.of(context).push(LiveTvChannelsScreen.buildRoute()),
          children: data
              .where((snapshot) {
                if (isTablet) return true;
                return _handsetFeaturedChannelsSet.contains(snapshot.channel);
              })
              .map((snapshot) {
                return ListTile(
                  leading: Icon(snapshot.channel.icon),
                  trailing: Theme.of(context).platform == TargetPlatform.iOS
                      ? const CupertinoListTileChevron()
                      : null,
                  title: Text(snapshot.channel.label(context.l10n)),
                  subtitle: UserFullNameWidget.player(
                    user: snapshot.player.asPlayer.user,
                    aiLevel: snapshot.player.asPlayer.aiLevel,
                    rating: snapshot.player.rating,
                  ),
                  onTap: () => Navigator.of(context).pushHidingTabBar(
                    TvScreen.buildRoute(
                      channel: snapshot.channel,
                      gameId: snapshot.id,
                      orientation: snapshot.player.side,
                    ),
                  ),
                );
              })
              .toList(growable: false),
        );
      },
      error: (error, stackTrace) {
        debugPrint('SEVERE: [WatchTvWidget] could not load TV channels data; $error\n $stackTrace');
        return const Padding(
          padding: Styles.bodySectionPadding,
          child: Text('Could not load TV channels'),
        );
      },
      loading: () => Shimmer(
        child: ShimmerLoading(
          isLoading: true,
          child: ListSection.loading(itemsNumber: 4, header: true, hasLeading: true),
        ),
      ),
    );
  }
}
