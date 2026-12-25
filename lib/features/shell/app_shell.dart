import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/delfan_theme.dart';
import '../../core/update/app_updater_interface.dart';
import '../catalog/catalog_screen.dart';
import '../details/details_screen.dart';
import '../favorites/favorites_screen.dart';
import '../home/category_list_screen.dart';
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
    final showCategory = controller.activeCategory != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaQuery = MediaQuery.of(context);
        final effectiveSize =
            constraints.hasBoundedWidth && constraints.hasBoundedHeight
            ? constraints.biggest
            : mediaQuery.size;
        final width = effectiveSize.width;
        final isCompact = width < 760;

        final mainShell = isCompact
            ? _buildCompactShell(
                context,
                controller: controller,
                strings: strings,
                showDetails: showDetails,
                showCollection: showCollection,
                showCategory: showCategory,
                showPlayer: showPlayer,
              )
            : _buildDesktopShell(
                context,
                controller: controller,
                strings: strings,
                width: width,
                showDetails: showDetails,
                showCollection: showCollection,
                showCategory: showCategory,
                showPlayer: showPlayer,
              );

        final hasInternalBackTarget =
            showPlayer ||
            showDetails ||
            showCollection ||
            showCategory ||
            controller.currentSection != AppSection.home;

        Widget content = PopScope<Object?>(
          canPop: !hasInternalBackTarget,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (showPlayer) {
              controller.closePlayer();
            } else if (showDetails) {
              controller.closeDetails();
            } else if (showCollection) {
              controller.closeCollection();
            } else if (showCategory) {
              controller.closeCategory();
            } else if (controller.currentSection != AppSection.home) {
              controller.selectSection(AppSection.home);
            }
          },
          child: Stack(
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
          ),
        );

        if ((effectiveSize.width - mediaQuery.size.width).abs() > 0.5 ||
            (effectiveSize.height - mediaQuery.size.height).abs() > 0.5) {
          content = MediaQuery(
            data: mediaQuery.copyWith(size: effectiveSize),
            child: content,
          );
        }

        return content;
      },
    );
  }

  Widget _buildDesktopShell(
    BuildContext context, {
    required AppStateController controller,
    required AppStrings strings,
    required double width,
    required bool showDetails,
    required bool showCollection,
    required bool showCategory,
    required bool showPlayer,
  }) {
    final navDestinations = <(AppSection, IconData, String)>[
      (AppSection.home, Icons.home_rounded, strings.navHome),
      (AppSection.movies, Icons.movie_rounded, strings.navMovies),
      (AppSection.series, Icons.live_tv_rounded, strings.navSeries),
      (AppSection.search, Icons.search_rounded, strings.navSearch),
      (AppSection.favorites, Icons.bookmarks_rounded, strings.navFavorites),
      (AppSection.settings, Icons.settings_rounded, strings.navSettings),
    ];

    final selectedIdx = navDestinations.indexWhere(
      (d) => d.$1 == controller.currentSection,
    );

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            backgroundColor: DelfanColors.surface,
            extended: width >= 1180,
            selectedIndex: selectedIdx < 0 ? 0 : selectedIdx,
            onDestinationSelected: (idx) {
              controller.selectSection(navDestinations[idx].$1);
            },
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildBrandBadge(size: 34),
                  if (width >= 1180) ...[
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
                            _buildMirrorDot(controller),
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
                    ],
                  ),
                ),
                ..._buildStatusBanners(controller, strings, isCompact: false),
                Expanded(
                  child: _buildContentStack(
                    controller,
                    showCategory: showCategory,
                    showCollection: showCollection,
                    showDetails: showDetails,
                    showPlayer: showPlayer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactShell(
    BuildContext context, {
    required AppStateController controller,
    required AppStrings strings,
    required bool showDetails,
    required bool showCollection,
    required bool showCategory,
    required bool showPlayer,
  }) {
    final isSettingsTopLevel =
        controller.currentSection == AppSection.settings &&
        !showDetails &&
        !showCollection &&
        !showCategory;
    final showBottomNav =
        !showDetails &&
        !showCollection &&
        !showCategory &&
        controller.currentSection != AppSection.settings;

    final primaryDestinations = <(AppSection, IconData, String)>[
      (AppSection.home, Icons.home_rounded, strings.navHome),
      (AppSection.movies, Icons.movie_rounded, strings.navMovies),
      (AppSection.series, Icons.live_tv_rounded, strings.navSeries),
      (AppSection.search, Icons.search_rounded, strings.navSearch),
      (AppSection.favorites, Icons.bookmarks_rounded, strings.navFavorites),
    ];

    final selectedIdx = primaryDestinations.indexWhere(
      (d) => d.$1 == controller.currentSection,
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: DelfanColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 56,
        automaticallyImplyLeading: false,
        titleSpacing: isSettingsTopLevel ? 0 : 12,
        leading: isSettingsTopLevel
            ? IconButton(
                key: const ValueKey('mobile_settings_back_btn'),
                tooltip: strings.back,
                onPressed: () => controller.selectSection(AppSection.home),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
        title: isSettingsTopLevel
            ? Text(
                strings.navSettings,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildBrandBadge(size: 30),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      strings.appTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(child: _buildMirrorDot(controller)),
          ),
          OutlinedButton(
            key: const ValueKey('topbar_locale_switch_btn'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: controller.toggleUiLocale,
            child: Text(
              controller.isPersian ? 'EN' : 'فا',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          if (!isSettingsTopLevel)
            IconButton(
              key: const ValueKey('mobile_settings_btn'),
              tooltip: strings.navSettings,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: const EdgeInsets.all(6),
              onPressed: () => controller.selectSection(AppSection.settings),
              icon: const Icon(Icons.settings_rounded, size: 20),
            )
          else
            const SizedBox(width: 8),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: DelfanColors.border),
        ),
      ),
      body: Column(
        children: [
          ..._buildStatusBanners(controller, strings, isCompact: true),
          Expanded(
            child: _buildContentStack(
              controller,
              showCategory: showCategory,
              showCollection: showCollection,
              showDetails: showDetails,
              showPlayer: showPlayer,
            ),
          ),
        ],
      ),
      bottomNavigationBar: showBottomNav
          ? Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: DelfanColors.border)),
              ),
              child: NavigationBarTheme(
                data: NavigationBarThemeData(
                  backgroundColor: DelfanColors.surface,
                  indicatorColor: DelfanColors.accentAmber.withValues(
                    alpha: 0.18,
                  ),
                  labelTextStyle: WidgetStateProperty.resolveWith((states) {
                    final selected = states.contains(WidgetState.selected);
                    return TextStyle(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? DelfanColors.textPrimary
                          : DelfanColors.textSecondary,
                      overflow: TextOverflow.ellipsis,
                    );
                  }),
                ),
                child: NavigationBar(
                  key: const ValueKey('mobile_bottom_nav'),
                  height: 64,
                  selectedIndex: selectedIdx < 0 ? 0 : selectedIdx,
                  onDestinationSelected: (idx) {
                    controller.selectSection(primaryDestinations[idx].$1);
                  },
                  destinations: [
                    for (final d in primaryDestinations)
                      NavigationDestination(
                        icon: Icon(d.$2),
                        label: d.$3,
                      ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildBrandBadge({required double size}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: DelfanColors.accentAmber,
        borderRadius: BorderRadius.circular(size * 0.26),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.play_arrow_rounded,
        color: Colors.black,
        size: size * 0.68,
      ),
    );
  }

  Widget _buildMirrorDot(AppStateController controller) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: controller.isVpnBlocked
            ? DelfanColors.danger
            : DelfanColors.success,
      ),
    );
  }

  Future<void> _openUpdateAction(
    BuildContext context,
    AppStateController controller,
    AppStrings strings,
    String url,
  ) async {
    final opened = await controller.openUpdateUrl(url);
    if (!opened && context.mounted) {
      await Clipboard.setData(ClipboardData(text: url));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.linkCopiedNotice)),
      );
    }
  }

  List<Widget> _buildStatusBanners(
    AppStateController controller,
    AppStrings strings, {
    required bool isCompact,
  }) {
    final hPad = isCompact ? 14.0 : 20.0;
    final updateInfo = controller.latestReleaseInfo;
    return [
      if (controller.hasVisibleUpdateBanner && updateInfo != null)
        Container(
          key: const ValueKey('update_available_banner'),
          width: double.infinity,
          color: DelfanColors.accentAmber.withValues(alpha: 0.16),
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 8),
          child: Row(
            children: [
              const Icon(
                Icons.system_update_alt_rounded,
                size: 18,
                color: DelfanColors.accentAmber,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.updateAvailableBanner(updateInfo.latestVersion),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: DelfanColors.accentAmber,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (controller.canInstallUpdateInApp &&
                  controller.isInstallingUpdate) ...[
                Builder(
                  builder: (context) {
                    final progress = controller.updateInstallProgress;
                    final String statusLabel;
                    switch (progress.phase) {
                      case UpdateInstallPhase.downloading:
                        final fraction = progress.fraction;
                        statusLabel = fraction != null
                            ? '${(fraction * 100).round()}%'
                            : strings.downloadingUpdate;
                      case UpdateInstallPhase.verifying:
                        statusLabel = strings.verifyingUpdate;
                      case UpdateInstallPhase.installing:
                        statusLabel = strings.installingUpdate;
                      case UpdateInstallPhase.idle:
                      case UpdateInstallPhase.completed:
                      case UpdateInstallPhase.error:
                        statusLabel = strings.downloadingUpdate;
                    }
                    return Flexible(
                      child: Text(
                        statusLabel,
                        key: const ValueKey('update_banner_status_text'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: DelfanColors.textPrimary,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: const ValueKey('update_banner_cancel_btn'),
                  visualDensity: VisualDensity.compact,
                  tooltip: strings.cancel,
                  onPressed: controller.updateInstallProgress.phase ==
                          UpdateInstallPhase.installing
                      ? null
                      : controller.cancelUpdateInstall,
                  icon: const Icon(Icons.stop_circle_outlined, size: 18),
                ),
              ] else if (controller.canInstallUpdateInApp)
                FilledButton.tonal(
                  key: const ValueKey('update_banner_install_btn'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: controller.installAvailableUpdate,
                  child: Text(strings.updateNow),
                )
              else
                FilledButton.tonal(
                  key: const ValueKey('update_banner_download_btn'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _openUpdateAction(
                    context,
                    controller,
                    strings,
                    updateInfo.bestActionUrl,
                  ),
                  child: Text(strings.downloadUpdate),
                ),
              IconButton(
                key: const ValueKey('update_banner_dismiss_btn'),
                visualDensity: VisualDensity.compact,
                onPressed: controller.dismissUpdateBanner,
                icon: const Icon(Icons.close_rounded, size: 16),
              ),
            ],
          ),
        ),
      if (controller.isVpnBlocked)
        Container(
          key: const ValueKey('vpn_blocked_banner'),
          width: double.infinity,
          color: DelfanColors.danger.withValues(alpha: 0.18),
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.shield_outlined, color: DelfanColors.danger),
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
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: controller.initialize,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(strings.retry),
              ),
            ],
          ),
        ),
      if (!controller.isVpnBlocked &&
          (controller.errorMessage != null || controller.statusMessage != null))
        Container(
          width: double.infinity,
          color: controller.errorMessage != null
              ? DelfanColors.danger.withValues(alpha: 0.16)
              : DelfanColors.success.withValues(alpha: 0.16),
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 8),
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
                  controller.errorMessage ?? controller.statusMessage ?? '',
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
    ];
  }

  Widget _buildContentStack(
    AppStateController controller, {
    required bool showCategory,
    required bool showCollection,
    required bool showDetails,
    required bool showPlayer,
  }) {
    // Main viewport preserves underlying scroll state for Category, Collection,
    // and Details overlays.
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: showCategory || showCollection || showDetails,
          child: TickerMode(
            enabled:
                !showCategory && !showCollection && !showDetails && !showPlayer,
            child: _buildSectionViewport(controller),
          ),
        ),
        if (showCategory)
          Offstage(
            offstage: showCollection || showDetails,
            child: TickerMode(
              enabled: !showCollection && !showDetails && !showPlayer,
              child: const CategoryListScreen(),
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
