import 'package:auto_size_text/auto_size_text.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/experimental/mutation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/account/account_repository.dart';
import 'package:lichess_mobile/src/model/auth/auth_controller.dart';
import 'package:lichess_mobile/src/model/common/preloaded_data.dart';
import 'package:lichess_mobile/src/model/message/message_repository.dart';
import 'package:lichess_mobile/src/model/team/team_providers.dart';
import 'package:lichess_mobile/src/model/user/user.dart';
import 'package:lichess_mobile/src/network/connectivity.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/l10n_context.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/view/account/parental_pin_dialog.dart';
import 'package:lichess_mobile/src/view/account/profile_screen.dart';
import 'package:lichess_mobile/src/view/message/contacts_screen.dart';
import 'package:lichess_mobile/src/view/settings/settings_screen.dart';
import 'package:lichess_mobile/src/view/team/team_updates_screen.dart';
import 'package:lichess_mobile/src/widgets/adaptive_action_sheet.dart';
import 'package:lichess_mobile/src/widgets/adaptive_bottom_sheet.dart';
import 'package:lichess_mobile/src/widgets/feedback.dart';
import 'package:lichess_mobile/src/widgets/list.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:lichess_mobile/src/widgets/user.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the account menu ([AccountMenuScreen]).
///
/// On iOS it is the first page of a navigation sheet ([showAdaptiveNavigationSheet]) covering the
/// tab bar, in which the screens it opens are pushed. On Android it is pushed as a full-screen page
/// sliding from the right.
///
/// With [expandAccount], the account tile is expanded, showing the account switching.
Future<void> showAccountMenu(BuildContext context, {bool expandAccount = false}) {
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return showAdaptiveNavigationSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => AccountMenuScreen(expandAccount: expandAccount),
    );
  }

  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      pageBuilder: (_, a, b) => AccountMenuScreen(expandAccount: expandAccount),
      transitionsBuilder: (_, animation, b, child) {
        final tween = Tween(
          begin: const Offset(1.0, 0.0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeInOut));
        return SlideTransition(position: animation.drive(tween), child: child);
      },
    ),
  );
}

/// Account menu screen, opened by [AccountMenuButton] with [showAccountMenu].
class const AccountMenuScreen({
  super.key,

  /// Whether the account tile is expanded at first.
  final bool expandAccount = false,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<AccountMenuScreen> createState() => _AccountMenuScreenState();
}

class _AccountMenuScreenState() extends ConsumerState<AccountMenuScreen> {
  /// Whether the account tile is expanded, showing the account switching and sign out.
  late bool _isAccountExpanded = widget.expandAccount;

  @override
  Widget build(BuildContext context) {
    final isOnline = ref.watch(isDeviceOnlineProvider);
    final signOutState = ref.watch(signOutMutation);
    final switchAccountState = ref.watch(switchAccountMutation);

    ref.listen(switchAccountMutation, (_, next) {
      if (next case MutationError(:final error)) {
        showSnackBar(
          context,
          error is AccountSessionExpiredException
              ? 'Your session has expired, please sign in again.'
              : context.l10n.mobileSomethingWentWrong,
          type: SnackBarType.error,
        );
      }
    });
    final account = ref.watch(accountProvider);
    final authUser = ref.watch(authControllerProvider);
    final otherAccounts = ref.watch(otherAccountsProvider).value ?? const IListConst([]);
    final kidMode = account.value?.kid ?? false;
    final LightUser? user = account.value?.lightUser ?? authUser?.user;
    final unreadMessages = ref.watch(unreadMessagesProvider).value?.unread ?? 0;
    final unreadTeamUpdates = ref.watch(unreadTeamUpdatesCountProvider).value ?? 0;

    return PlatformScaffold(
      appBar: PlatformAppBar(
        title: Text(context.l10n.mobileAccount),
        // On iOS the close button of the sheet is implied.
        automaticallyImplyLeading: Theme.of(context).platform == TargetPlatform.iOS,
        actions: [
          if (Theme.of(context).platform != TargetPlatform.iOS)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: context.l10n.close,
              onPressed: () => Navigator.of(context).pop(),
            ),
        ],
      ),
      body: ListView(
        children: [
          if (user != null)
            // Animates the height of the section when the account tile expands or collapses.
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.fastOutSlowIn,
              alignment: Alignment.topCenter,
              child: ListSection(
                hasLeading: true,
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    leading: switch (account) {
                      AsyncData(:final value) =>
                        value == null
                            ? const Icon(Icons.account_circle_outlined, size: 30)
                            : AccountAvatar(initials: value.initials, flair: value.flair),
                      _ =>
                        authUser == null
                            ? const Icon(Icons.account_circle_outlined, size: 30)
                            : AccountAvatar(
                                initials: authUser.initials,
                                flair: authUser.user.flair,
                              ),
                    },
                    trailing: AnimatedRotation(
                      turns: _isAccountExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(Icons.expand_more),
                    ),
                    title: AutoSizeText(
                      user.name,
                      style: Styles.callout,
                      maxLines: 1,
                      minFontSize: 14,
                      maxFontSize: 18,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => setState(() => _isAccountExpanded = !_isAccountExpanded),
                  ),
                  if (_isAccountExpanded) ...[
                    switch (signOutState) {
                      MutationPending() => const ListTile(
                        leading: Icon(Icons.logout_outlined),
                        enabled: false,
                        title: Center(child: ButtonLoadingIndicator()),
                      ),
                      _ => ListTile(
                        leading: const Icon(Icons.logout_outlined),
                        title: Text(context.l10n.logOut),
                        enabled: isOnline,
                        onTap: () async {
                          if (!await confirmLeavingAccount(context, ref) || !context.mounted) {
                            return;
                          }
                          _showSignOutConfirmDialog(context, ref);
                        },
                      ),
                    },
                    if (otherAccounts.isNotEmpty) ...[
                      const ListSectionSeparator(title: Text('Switch account')),
                      for (final other in otherAccounts)
                        _SwitchAccountTile(
                          account: other,
                          enabled: isOnline && switchAccountState is! MutationPending,
                          onTap: () => _switchTo(context, other),
                        ),
                    ],
                  ],
                ],
              ),
            )
          else if (otherAccounts.isNotEmpty)
            ListSection(
              hasLeading: true,
              header: const Text('Switch account'),
              children: [
                for (final other in otherAccounts)
                  _SwitchAccountTile(
                    account: other,
                    enabled: isOnline && switchAccountState is! MutationPending,
                    onTap: () => _switchTo(context, other),
                  ),
              ],
            ),
          ListSection(
            hasLeading: true,
            children: [
              if (user != null)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  trailing: Theme.of(context).platform == TargetPlatform.iOS
                      ? const CupertinoListTileChevron()
                      : null,
                  title: Text(context.l10n.profile),
                  enabled: isOnline,
                  onTap: () {
                    _navigate(context, ProfileScreen.buildRoute());
                  },
                ),
              if (user != null && account.hasValue && !kidMode) ...[
                ListTile(
                  leading: Badge.count(
                    isLabelVisible: unreadMessages > 0,
                    count: unreadMessages,
                    child: const Icon(Icons.mail_outline),
                  ),
                  trailing: Theme.of(context).platform == TargetPlatform.iOS
                      ? const CupertinoListTileChevron()
                      : null,
                  title: Text(context.l10n.inbox),
                  enabled: isOnline,
                  onTap: () {
                    _navigate(context, ContactsScreen.buildRoute());
                  },
                ),
                ListTile(
                  leading: Badge.count(
                    isLabelVisible: unreadTeamUpdates > 0,
                    count: unreadTeamUpdates,
                    child: const Icon(Icons.groups_outlined),
                  ),
                  trailing: Theme.of(context).platform == TargetPlatform.iOS
                      ? const CupertinoListTileChevron()
                      : null,
                  title: Text(context.l10n.teamTeamUpdates),
                  enabled: isOnline,
                  onTap: () {
                    _navigate(context, TeamUpdatesScreen.buildRoute());
                  },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                trailing: Theme.of(context).platform == TargetPlatform.iOS
                    ? const CupertinoListTileChevron()
                    : null,
                title: Text(context.l10n.settingsSettings),
                onTap: () {
                  _navigate(context, SettingsScreen.buildRoute());
                },
              ),
            ],
          ),
          ListSection(
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.info_outline),
                trailing: Theme.of(context).platform == TargetPlatform.iOS
                    ? const CupertinoListTileChevron()
                    : null,
                title: Text(context.l10n.about),
                onTap: () {
                  _navigate(context, AboutScreen.buildRoute());
                },
              ),
            ],
          ),
          const SocketPingRatingListTile(),
        ],
      ),
    );
  }

  Future<void> _switchTo(BuildContext context, AuthUser account) async {
    if (!await confirmLeavingAccount(context, ref) || !context.mounted) return;
    // The error is surfaced by the [ref.listen] on [switchAccountMutation] in [build]; ignore the
    // rethrown future so it does not become an unhandled exception.
    switchAccountMutation.run(ref, (tsx) async {
      await tsx.get(authControllerProvider.notifier).switchAccount(account);
    }).ignore();
  }

  void _navigate(BuildContext context, Route<dynamic> route) {
    Navigator.of(context).push(route);
  }

  void _showSignOutConfirmDialog(BuildContext context, WidgetRef ref) {
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      showCupertinoActionSheet<void>(
        context: context,
        actions: [
          BottomSheetAction(
            makeLabel: (context) => Text(context.l10n.logOut),
            isDestructiveAction: true,
            onPressed: () async {
              await signOutMutation.run(ref, (tsx) async {
                await tsx.get(authControllerProvider.notifier).signOut();
              });
            },
          ),
        ],
      );
    } else {
      showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: Text(context.l10n.logOut),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(context.l10n.cancel),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await signOutMutation.run(ref, (tsx) async {
                    await tsx.get(authControllerProvider.notifier).signOut();
                  });
                },
                child: Text(context.l10n.mobileOkButton),
              ),
            ],
          );
        },
      );
    }
  }
}

/// Avatar button that opens the account menu ([showAccountMenu]).
///
/// When signed in, a long press opens it with the account tile expanded, as a shortcut to switch
/// accounts.
class const AccountMenuButton({super.key}) extends ConsumerWidget {
  static const _materialAnonIconSize = 30.0;
  static const _cupertinoAnonIconSize = 32.0;

  /// Size of the button on iOS, where it fills the glass capsule of the navigation bar.
  static const _cupertinoButtonSize = 44.0;
  static const _cupertinoAvatarRadius = 20.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final authUser = ref.watch(authControllerProvider);
    final kidMode = account.value?.kid ?? false;
    final unreadMessages = ref.watch(unreadMessagesProvider).value?.unread ?? 0;
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;

    void openMenu() => showAccountMenu(context);

    return switch (account) {
      AsyncData(:final value) => Badge.count(
        offset: const Offset(-4, 0),
        count: unreadMessages,
        isLabelVisible: !kidMode && unreadMessages > 0,
        child: IconButton(
          padding: isIOS ? EdgeInsets.zero : null,
          constraints: isIOS
              ? const BoxConstraints.tightFor(
                  width: _cupertinoButtonSize,
                  height: _cupertinoButtonSize,
                )
              : null,
          // No tooltip when signed in: it would take the long press, which opens the menu. The
          // username is the semantics label instead. Not "Sign in" when signed out: the account
          // menu has a sign in button with that label, and Android flags the duplicate.
          tooltip: value == null ? context.l10n.mobileAccount : null,
          icon: value == null
              ? Icon(
                  Icons.account_circle_outlined,
                  size: isIOS ? _cupertinoAnonIconSize : _materialAnonIconSize,
                )
              : Semantics(
                  label: value.username,
                  child: AccountAvatar(
                    initials: value.initials,
                    flair: value.flair,
                    radius: isIOS ? _cupertinoAvatarRadius : _materialAnonIconSize / 2 + 1,
                  ),
                ),
          onPressed: openMenu,
          onLongPress: value == null
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  showAccountMenu(context, expandAccount: true);
                },
        ),
      ),
      _ => IconButton(
        padding: isIOS ? EdgeInsets.zero : null,
        constraints: isIOS
            ? const BoxConstraints.tightFor(
                width: _cupertinoButtonSize,
                height: _cupertinoButtonSize,
              )
            : null,
        // Keep showing the signed-in avatar while the account request is loading.
        icon: authUser == null
            ? Icon(
                Icons.account_circle_outlined,
                size: isIOS ? _cupertinoAnonIconSize : _materialAnonIconSize,
              )
            : Semantics(
                label: authUser.user.name,
                child: AccountAvatar(
                  initials: authUser.initials,
                  flair: authUser.user.flair,
                  radius: isIOS ? _cupertinoAvatarRadius : _materialAnonIconSize / 2 + 1,
                ),
              ),
        tooltip: authUser == null ? context.l10n.mobileAccount : null,
        onPressed: openMenu,
        onLongPress: authUser == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                showAccountMenu(context, expandAccount: true);
              },
      ),
    };
  }
}

/// About screen with links to various lichess resources and legal information.
class const AboutScreen({super.key}) extends ConsumerWidget {
  static Route<void> buildRoute() {
    return buildScreenRoute(screen: const AboutScreen());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packageInfo = ref.read(preloadedDataProvider).requireValue.packageInfo;

    return PlatformScaffold(
      appBar: PlatformAppBar(title: Text(context.l10n.about), largeTitle: true),
      body: ListView(
        children: [
          ListSection(
            hasLeading: true,
            children: [
              ListTile(
                leading: const Icon(Icons.copyright_outlined),
                title: Text(context.l10n.mobileViewLicenses),
                trailing: Theme.of(context).platform == TargetPlatform.iOS
                    ? const CupertinoListTileChevron()
                    : null,
                onTap: () {
                  showLicensePage(
                    context: context,
                    applicationName: 'chessgambit',
                    applicationVersion: packageInfo.version,
                    applicationIcon: Image.asset(
                      'assets/images/chessgambit_logo.png',
                      width: 32,
                      height: 32,
                    ),
                  );
                },
              ),
            ],
          ),
          Padding(
            padding: Styles.bodySectionPadding,
            child: Text('v${packageInfo.version}', style: TextTheme.of(context).bodySmall),
          ),
        ],
      ),
    );
  }
}

/// A tile of the account menu that switches to the other [account] the user is signed in to.
class const _SwitchAccountTile({
  required final AuthUser account,
  required final bool enabled,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ListTile(
      // Icon sized, to line up with the icons of the other menu entries.
      leading: AccountAvatar(initials: account.initials, flair: account.user.flair, radius: 12),
      title: UserFullNameWidget(user: account.user, showFlair: false),
      enabled: enabled,
      onTap: onTap,
    );
  }
}
