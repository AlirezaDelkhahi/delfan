import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/delfan_theme.dart';
import '../../core/theme/obsidian_glass.dart';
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
        final isCompact = width < kCompactShellBreakpoint;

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
    final navItems = <(AppSection, IconData, String)>[
      (AppSection.home, Icons.home_rounded, strings.navHome),
      (AppSection.movies, Icons.movie_rounded, strings.navMovies),
      (AppSection.series, Icons.live_tv_rounded, strings.navSeries),
      (AppSection.favorites, Icons.bookmarks_rounded, strings.navFavorites),
    ];

    final searchWidth = width >= 1120 ? 228.0 : (width >= 900 ? 184.0 : 148.0);
    final showPillIcon = width < 880 || width >= 1120;
    final showPillLabel = width >= 880;
    final isSettingsActive =
        controller.currentSection == AppSection.settings &&
        !showDetails &&
        !showCollection &&
        !showCategory;
    final hostLabel =
        Uri.tryParse(controller.activeBaseUrl)?.host ??
        controller.activeBaseUrl;

    return Scaffold(
      backgroundColor: DelfanColors.canvas,
      body: ObsidianAmbientBackground(
        child: Column(
          children: [
            // Concept E: Floating Smoked-Glass Top Bar (no left sidebar)
            Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xCC07090E),
                    Color(0x0007090E),
                  ],
                ),
              ),
              child: Row(
                children: [
                  // Start: Brand pill + mirror dot
                  Tooltip(
                    message: hostLabel,
                    child: ObsidianGlassPill(
                      blurSigma: 14,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      onTap: () => controller.selectSection(AppSection.home),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildBrandBadge(size: 28),
                          const SizedBox(width: 8),
                          Text(
                            strings.appTitle,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              color: DelfanColors.textPrimary,
                              shadows: [
                                Shadow(
                                  color: Color(0x4DF59E0B),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildMirrorDot(controller),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Center: Floating Smoked-Glass Navigation Pill
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ObsidianGlassPill(
                          key: const ValueKey('desktop_top_nav_pill'),
                          blurSigma: 18,
                          padding: const EdgeInsets.all(4),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x55000000),
                              blurRadius: 24,
                              offset: Offset(0, 8),
                            ),
                          ],
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final item in navItems)
                                _DesktopNavPillItem(
                                  key: ValueKey('desktop_nav_${item.$1.name}'),
                                  label: item.$3,
                                  icon: item.$2,
                                  showIcon: showPillIcon,
                                  showLabel: showPillLabel,
                                  selected:
                                      !showDetails &&
                                      !showCollection &&
                                      !showCategory &&
                                      controller.currentSection == item.$1,
                                  onTap: () => controller.selectSection(item.$1),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // End: Frosted Search Pill (with Filters button) + EN/FA + Settings
                  SizedBox(
                    width: searchWidth,
                    height: 38,
                    child: ObsidianGlassPill(
                      blurSigma: 14,
                      padding: EdgeInsets.zero,
                      child: TextField(
                        key: const ValueKey('topbar_quick_search'),
                        controller: _quickSearchCtrl,
                        style: const TextStyle(
                          fontSize: 13,
                          color: DelfanColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          hintText: strings.searchPlaceholder,
                          hintStyle: const TextStyle(
                            fontSize: 12.5,
                            color: DelfanColors.textMuted,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 17,
                            color: DelfanColors.textSecondary,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 34,
                          ),
                          suffixIcon: IconButton(
                            key: const ValueKey(
                              'topbar_open_search_filters_btn',
                            ),
                            tooltip: strings.advancedFilters,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 34,
                            ),
                            iconSize: 16,
                            onPressed: () =>
                                controller.selectSection(AppSection.search),
                            icon: Icon(
                              Icons.tune_rounded,
                              color:
                                  controller.currentSection ==
                                              AppSection.search &&
                                          !showDetails &&
                                          !showCollection &&
                                          !showCategory
                                      ? DelfanColors.accentCyan
                                      : DelfanColors.textSecondary,
                            ),
                          ),
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 34,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 9,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        onSubmitted: (val) {
                          if (val.trim().isNotEmpty) {
                            controller.runSearch(
                              reset: true,
                              quickText: val.trim(),
                            );
                          } else {
                            controller.selectSection(AppSection.search);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ObsidianGlassPill(
                    key: const ValueKey('topbar_locale_switch_btn'),
                    blurSigma: 14,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    onTap: controller.toggleUiLocale,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.translate_rounded,
                          size: 15,
                          color: DelfanColors.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          controller.isPersian ? 'EN' : 'فا',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: DelfanColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: strings.navSettings,
                    child: ObsidianGlassPill(
                      key: const ValueKey('desktop_settings_btn'),
                      blurSigma: isSettingsActive ? 0 : 14,
                      color: isSettingsActive
                          ? Colors.white
                          : DelfanColors.glassSurface,
                      padding: const EdgeInsets.all(9),
                      onTap: () =>
                          controller.selectSection(AppSection.settings),
                      child: Icon(
                        Icons.settings_rounded,
                        size: 18,
                        color: isSettingsActive
                            ? DelfanColors.canvas
                            : DelfanColors.textPrimary,
                      ),
                    ),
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
      backgroundColor: DelfanColors.canvas,
      body: ObsidianAmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  // Concept E: Clean floating glass compact top bar
                  SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          if (isSettingsTopLevel) ...[
                            ObsidianGlassPill(
                              key: const ValueKey('mobile_settings_back_btn'),
                              blurSigma: 14,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              onTap: () =>
                                  controller.selectSection(AppSection.home),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.arrow_back_rounded,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    strings.back,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                strings.navSettings,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ] else ...[
                            ObsidianGlassPill(
                              blurSigma: 14,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildBrandBadge(size: 26),
                                  const SizedBox(width: 7),
                                  Text(
                                    strings.appTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      shadows: [
                                        Shadow(
                                          color: Color(0x4DF59E0B),
                                          blurRadius: 10,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  _buildMirrorDot(controller),
                                ],
                              ),
                            ),
                            const Spacer(),
                          ],
                          ObsidianGlassPill(
                            key: const ValueKey('topbar_locale_switch_btn'),
                            blurSigma: 14,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            onTap: controller.toggleUiLocale,
                            child: Text(
                              controller.isPersian ? 'EN' : 'فا',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (!isSettingsTopLevel) ...[
                            const SizedBox(width: 8),
                            Tooltip(
                              message: strings.navSettings,
                              child: ObsidianGlassPill(
                                key: const ValueKey('mobile_settings_btn'),
                                blurSigma: 14,
                                padding: const EdgeInsets.all(8),
                                onTap: () => controller.selectSection(
                                  AppSection.settings,
                                ),
                                child: const Icon(
                                  Icons.settings_rounded,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  ..._buildStatusBanners(
                    controller,
                    strings,
                    isCompact: true,
                  ),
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
              if (showBottomNav)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ObsidianGlassPill(
                        key: const ValueKey('mobile_bottom_nav'),
                        blurSigma: 20,
                        borderRadius: 999,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 5,
                        ),
                        color: const Color(0xCC0D111C),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x70000000),
                            blurRadius: 28,
                            offset: Offset(0, 10),
                          ),
                        ],
                        child: Row(
                          children: [
                            for (var i = 0; i < primaryDestinations.length; i++)
                              Expanded(
                                child: _MobilePillNavItem(
                                  icon: primaryDestinations[i].$2,
                                  label: primaryDestinations[i].$3,
                                  selected:
                                      (selectedIdx < 0 ? 0 : selectedIdx) == i,
                                  onTap: () => controller.selectSection(
                                    primaryDestinations[i].$1,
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
      ),
    );
  }

  Widget _buildBrandBadge({required double size}) {
    final radius = BorderRadius.circular(size * 0.24);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x70F59E0B),
            blurRadius: 12,
            spreadRadius: 0.5,
          ),
          BoxShadow(
            color: Color(0x3038BDF8),
            blurRadius: 16,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.asset(
          'assets/branding/fanoos_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Container(
            width: size,
            height: size,
            color: DelfanColors.accentAmber,
            alignment: Alignment.center,
            child: Icon(
              Icons.play_arrow_rounded,
              color: Colors.black,
              size: size * 0.72,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMirrorDot(AppStateController controller) {
    return Container(
      width: 7,
      height: 7,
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
          margin: EdgeInsets.fromLTRB(hPad, 4, hPad, 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: DelfanColors.accentAmber.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: DelfanColors.accentAmber.withValues(alpha: 0.35),
            ),
          ),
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
          margin: EdgeInsets.fromLTRB(hPad, 4, hPad, 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: DelfanColors.danger.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: DelfanColors.danger.withValues(alpha: 0.35),
            ),
          ),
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
          margin: EdgeInsets.fromLTRB(hPad, 4, hPad, 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: controller.errorMessage != null
                ? DelfanColors.danger.withValues(alpha: 0.14)
                : DelfanColors.success.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: (controller.errorMessage != null
                      ? DelfanColors.danger
                      : DelfanColors.success)
                  .withValues(alpha: 0.35),
            ),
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

class _DesktopNavPillItem extends StatelessWidget {
  const _DesktopNavPillItem({
    super.key,
    required this.label,
    required this.icon,
    required this.showIcon,
    required this.showLabel,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool showIcon;
  final bool showLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? DelfanColors.canvas : DelfanColors.textSecondary;
    final pill = Material(
      color: selected ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: showLabel ? 14 : 12,
            vertical: 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showIcon || !showLabel) Icon(icon, size: 17, color: fg),
              if (showIcon && showLabel) const SizedBox(width: 6),
              if (showLabel)
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!showLabel) {
      return Tooltip(message: label, child: pill);
    }
    return pill;
  }
}

class _MobilePillNavItem extends StatelessWidget {
  const _MobilePillNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? DelfanColors.canvas : DelfanColors.textSecondary;
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
