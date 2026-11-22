import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/delfan_theme.dart';
import '../auth/login_dialog.dart';
import '../catalog/catalog_screen.dart';
import '../details/details_screen.dart';
import '../favorites/favorites_screen.dart';
import '../home/collection_screen.dart';
import '../home/home_screen.dart';
import '../player/player_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import 'app_state_controller.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.enableNativePlayerEngine = true,
  });

  final bool enableNativePlayerEngine;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final TextEditingController _quickSearchCtrl = TextEditingController();

  @override
  void dispose() {
    _quickSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final activePlayback = controller.activePlayback;
    final showPlayer = activePlayback != null;
    final showDetails =
        controller.activeDetails != null || controller.isLoadingDetails;
    final showCollection =
        controller.activeCollection != null || controller.isLoadingCollection;

    final navDestinations = <(AppSection, IconData, String)>[
      (AppSection.home, Icons.home_rounded, strings.navHome),
      (AppSection.movies, Icons.movie_rounded, strings.navMovies),
      (AppSection.series, Icons.live_tv_rounded, strings.navSeries),
      (AppSection.search, Icons.search_rounded, strings.navSearch),
      (AppSection.favorites, Icons.favorite_rounded, strings.navFavorites),
      (AppSection.settings, Icons.settings_rounded, strings.navSettings),
    ];

    final selectedIdx = navDestinations.indexWhere(
      (d) => d.$1 == controller.currentSection,
    );

    final mainShell = Scaffold(
      body: Row(
        children: [
          NavigationRail(
            backgroundColor: DelfanColors.surface,
            extended: MediaQuery.sizeOf(context).width >= 1180,
            selectedIndex: selectedIdx < 0 ? 0 : selectedIdx,
            onDestinationSelected: (idx) {
              controller.selectSection(navDestinations[idx].$1);
            },
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: DelfanColors.accentAmber,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.black,
                    ),
                  ),
                  if (MediaQuery.sizeOf(context).width >= 1180) ...[
                    const SizedBox(width: 10),
                    Text(
                      strings.appTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            destinations: [
              for (final d in navDestinations)
                NavigationRailDestination(
                  icon: Icon(d.$2),
                  label: Text(d.$3),
                ),
            ],
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(
            child: Column(
              children: [
                // Top Bar
                Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: const BoxDecoration(
                    color: DelfanColors.surface,
                    border: Border(
                      bottom: BorderSide(color: DelfanColors.border),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 300,
                        height: 40,
                        child: TextField(
                          key: const ValueKey('topbar_quick_search'),
                          controller: _quickSearchCtrl,
                          decoration: InputDecoration(
                            hintText: strings.searchPlaceholder,
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          onSubmitted: (val) {
                            if (val.trim().isNotEmpty) {
                              controller.runSearch(
                                reset: true,
                                quickText: val.trim(),
                              );
                            }
                          },
                        ),
                      ),
                      const Spacer(),
                      // Active Mirror pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: DelfanColors.card,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: DelfanColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: controller.isVpnBlocked
                                    ? DelfanColors.danger
                                    : DelfanColors.success,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              Uri.tryParse(controller.activeBaseUrl)?.host ??
                                  controller.activeBaseUrl,
                              style: const TextStyle(
                                fontSize: 12,
                                color: DelfanColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Live EN / FA language switch
                      OutlinedButton.icon(
                        key: const ValueKey('topbar_locale_switch_btn'),
                        onPressed: controller.toggleUiLocale,
                        icon: const Icon(Icons.translate_rounded, size: 16),
                        label: Text(controller.isPersian ? 'EN' : 'فا'),
                      ),
                      const SizedBox(width: 10),
                      // Account / Sign in button
                      if (controller.session?.loggedIn == true)
                        FilledButton.tonalIcon(
                          key: const ValueKey('topbar_account_btn'),
                          onPressed: () =>
                              controller.selectSection(AppSection.settings),
                          icon: Icon(
                            Icons.person_rounded,
                            size: 16,
                            color: controller.session?.isVip == true
                                ? DelfanColors.accentAmber
                                : null,
                          ),
                          label: Text(
                            controller.session!.name.isNotEmpty
                                ? controller.session!.name
                                : controller.session!.userName,
                          ),
                        )
                      else
                        FilledButton.icon(
                          key: const ValueKey('topbar_login_btn'),
                          onPressed: () {
                            showDialog<bool>(
                              context: context,
                              builder: (_) => const LoginDialog(),
                            );
                          },
                          icon: const Icon(Icons.login_rounded, size: 16),
                          label: Text(strings.login),
                        ),
                    ],
                  ),
                ),
                // VPN Blocked warning banner
                if (controller.isVpnBlocked)
                  Container(
                    key: const ValueKey('vpn_blocked_banner'),
                    width: double.infinity,
                    color: DelfanColors.danger.withValues(alpha: 0.18),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          color: DelfanColors.danger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                strings.vpnBlockedTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: DelfanColors.danger,
                                ),
                              ),
                              Text(
                                strings.vpnBlockedSubtitle,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: DelfanColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: controller.initialize,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(strings.retry),
                        ),
                      ],
                    ),
                  ),
                // Non-VPN error / status notification bar
                if (!controller.isVpnBlocked &&
                    (controller.errorMessage != null ||
                        controller.statusMessage != null))
                  Container(
                    width: double.infinity,
                    color: controller.errorMessage != null
                        ? DelfanColors.danger.withValues(alpha: 0.16)
                        : DelfanColors.success.withValues(alpha: 0.16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          controller.errorMessage != null
                              ? Icons.error_outline_rounded
                              : Icons.info_outline_rounded,
                          size: 18,
                          color: controller.errorMessage != null
                              ? DelfanColors.danger
                              : DelfanColors.success,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            controller.errorMessage ??
                                controller.statusMessage ??
                                '',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: controller.clearMessages,
                          icon: const Icon(Icons.close_rounded, size: 16),
                        ),
                      ],
                    ),
                  ),
                // Main viewport preserves underlying scroll state for Collection and Details.
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Offstage(
                        offstage: showCollection || showDetails,
                        child: TickerMode(
                          enabled:
                              !showCollection && !showDetails && !showPlayer,
                          child: _buildSectionViewport(controller),
                        ),
                      ),
                      if (showCollection)
                        Offstage(
                          offstage: showDetails,
                          child: TickerMode(
                            enabled: !showDetails && !showPlayer,
                            child: const CollectionScreen(),
                          ),
                        ),
                      if (showDetails) const DetailsScreen(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: showPlayer,
          child: TickerMode(
            enabled: !showPlayer,
            child: mainShell,
          ),
        ),
        if (showPlayer)
          Scaffold(
            body: PlayerScreen(
              session: activePlayback,
              enableNativeEngine: widget.enableNativePlayerEngine,
            ),
          ),
      ],
    );
  }

  Widget _buildSectionViewport(AppStateController controller) {
    switch (controller.currentSection) {
      case AppSection.home:
        return const HomeScreen();
      case AppSection.movies:
        return const CatalogScreen(
          key: ValueKey('catalog_movies'),
          isMovie: true,
        );
      case AppSection.series:
        return const CatalogScreen(
          key: ValueKey('catalog_series'),
          isMovie: false,
        );
      case AppSection.search:
        return const SearchScreen();
      case AppSection.favorites:
        return const FavoritesScreen();
      case AppSection.settings:
        return const SettingsScreen();
    }
  }
}
