import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/delfan_theme.dart';
import '../auth/login_dialog.dart';
import '../shell/app_state_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final AppStateController _controller;
  late final TextEditingController _customPathCtrl;
  bool _isCustomPathValid = false;

  @override
  void initState() {
    super.initState();
    _controller = context.read<AppStateController>();
    final cfg = _controller.config;
    _customPathCtrl = TextEditingController(text: cfg.customPlayerPath);
    final initial = cfg.customPlayerPath.trim();
    _isCustomPathValid =
        initial.isNotEmpty && _controller.isExecutableAvailable(initial);
  }

  void _onCustomPathChanged(String val) {
    final clean = val.trim();
    final valid = clean.isNotEmpty && _controller.isExecutableAvailable(clean);
    setState(() => _isCustomPathValid = valid);
  }

  void _saveCustomPlayer() {
    final clean = _customPathCtrl.text.trim();
    _controller.setDefaultPlayer('custom', customPath: clean);
    setState(() {
      _isCustomPathValid =
          clean.isNotEmpty && _controller.isExecutableAvailable(clean);
    });
  }

  @override
  void dispose() {
    _customPathCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmAndClearHistory(AppStateController controller) async {
    final strings = controller.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DelfanColors.surface,
        title: Text(strings.confirmClearHistoryTitle),
        content: Text(strings.confirmClearHistoryBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(strings.clearHistory),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      controller.clearWatchHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final session = controller.session;
    final cfg = controller.config;

    final isLoggedIn = session?.loggedIn == true;
    final activeTitleLang =
        (session?.languegTitleMovies ?? 'Fa').trim().toLowerCase();
    final isCatalogEn = activeTitleLang == 'en';
    final typedCustomPath = _customPathCtrl.text.trim();
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final pad = isCompact ? 16.0 : 24.0;
    final cardPad = isCompact ? 16.0 : 20.0;

    final uiLanguageSelector = SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'fa', label: Text('فارسی (RTL)')),
        ButtonSegment(value: 'en', label: Text('English (LTR)')),
      ],
      selected: <String>{cfg.uiLocale},
      onSelectionChanged: (sel) {
        if (sel.first != cfg.uiLocale) {
          controller.toggleUiLocale();
        }
      },
    );

    final catalogTitleLanguageControls = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (!isCatalogEn)
          FilledButton.tonal(
            onPressed: isLoggedIn
                ? () => controller.changeCatalogTitleLanguage('Fa')
                : null,
            child: const Text('فارسی (Fa)'),
          )
        else
          OutlinedButton(
            onPressed: isLoggedIn
                ? () => controller.changeCatalogTitleLanguage('Fa')
                : null,
            child: const Text('فارسی (Fa)'),
          ),
        if (isCatalogEn)
          FilledButton.tonal(
            onPressed: isLoggedIn
                ? () => controller.changeCatalogTitleLanguage('EN')
                : null,
            child: const Text('English (EN)'),
          )
        else
          OutlinedButton(
            onPressed: isLoggedIn
                ? () => controller.changeCatalogTitleLanguage('EN')
                : null,
            child: const Text('English (EN)'),
          ),
      ],
    );

    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        Text(
          strings.navSettings,
          style: TextStyle(
            fontSize: isCompact ? 20 : 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        // Account card
        Container(
          padding: EdgeInsets.all(cardPad),
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: DelfanColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.accountSection,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    isLoggedIn
                        ? Icons.verified_user_rounded
                        : Icons.person_outline_rounded,
                    color: session?.isVip == true
                        ? DelfanColors.accentAmber
                        : DelfanColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isLoggedIn
                          ? '${session!.name.isNotEmpty ? session.name : session.userName} '
                              '(${session.isVip ? strings.vipBadge : strings.freeAccountBadge})'
                          : strings.guestBadge,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              if (session?.tosal.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(
                  '${strings.subscriptionExpiry}: ${session!.tosal}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: DelfanColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (isLoggedIn) ...[
                    FilledButton.tonalIcon(
                      onPressed: controller.refreshAccount,
                      icon: const Icon(Icons.sync_rounded),
                      label: Text(strings.refreshAccount),
                    ),
                    OutlinedButton.icon(
                      onPressed: controller.logout,
                      icon: const Icon(Icons.logout_rounded),
                      label: Text(strings.logout),
                    ),
                  ] else
                    FilledButton.icon(
                      onPressed: () {
                        showDialog<bool>(
                          context: context,
                          builder: (_) => const LoginDialog(),
                        );
                      },
                      icon: const Icon(Icons.login_rounded),
                      label: Text(strings.login),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Preferences & Player card
        Container(
          padding: EdgeInsets.all(cardPad),
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: DelfanColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.preferencesSection,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              if (isCompact) ...[
                Text(strings.uiLanguage),
                const SizedBox(height: 10),
                uiLanguageSelector,
              ] else
                Row(
                  children: [
                    Expanded(child: Text(strings.uiLanguage)),
                    uiLanguageSelector,
                  ],
                ),
              const SizedBox(height: 16),
              if (isCompact) ...[
                Text(strings.catalogTitleLanguage),
                const SizedBox(height: 10),
                catalogTitleLanguageControls,
              ] else
                Row(
                  children: [
                    Expanded(child: Text(strings.catalogTitleLanguage)),
                    catalogTitleLanguageControls,
                  ],
                ),
              if (controller.supportsVlcPlayer ||
                  controller.supportsDesktopExternalPlayers) ...[
                const SizedBox(height: 16),
                Builder(
                  builder: (context) {
                    final allowedPlayerValues = <String>{
                      'builtin',
                      if (controller.supportsVlcPlayer) 'vlc',
                      if (controller.supportsDesktopExternalPlayers) ...[
                        'mpv',
                        'custom',
                      ],
                    };
                    final selectedDefaultPlayer =
                        allowedPlayerValues.contains(cfg.defaultPlayer)
                            ? cfg.defaultPlayer
                            : 'builtin';
                    final dropdown = DropdownButton<String>(
                      key: const ValueKey('settings_default_player_dropdown'),
                      isExpanded: isCompact,
                      value: selectedDefaultPlayer,
                      items: [
                        const DropdownMenuItem(
                          value: 'builtin',
                          child: Text(
                            'Built-in (media_kit / libmpv)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (controller.supportsVlcPlayer)
                          const DropdownMenuItem(
                            value: 'vlc',
                            child: Text(
                              'VLC Media Player',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        if (controller.supportsDesktopExternalPlayers) ...[
                          const DropdownMenuItem(
                            value: 'mpv',
                            child: Text(
                              'External mpv',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const DropdownMenuItem(
                            value: 'custom',
                            child: Text(
                              'Custom Executable',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          controller.setDefaultPlayer(
                            val,
                            customPath: _customPathCtrl.text.trim(),
                          );
                        }
                      },
                    );
                    if (isCompact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(strings.defaultPlayerLabel),
                          const SizedBox(height: 6),
                          dropdown,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: Text(strings.defaultPlayerLabel)),
                        dropdown,
                      ],
                    );
                  },
                ),
                if (controller.supportsDesktopExternalPlayers &&
                    cfg.defaultPlayer == 'custom') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('settings_custom_player_field'),
                          controller: _customPathCtrl,
                          decoration: InputDecoration(
                            labelText: strings.customPlayerPathLabel,
                            hintText: Platform.isWindows
                                ? r'C:\Program Files\VideoLAN\VLC\vlc.exe'
                                : '/usr/bin/celluloid',
                          ),
                          onChanged: _onCustomPathChanged,
                          onSubmitted: (_) => _saveCustomPlayer(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.tonalIcon(
                        key: const ValueKey('settings_save_custom_player_btn'),
                        onPressed: _saveCustomPlayer,
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: Text(strings.save),
                      ),
                    ],
                  ),
                  if (typedCustomPath.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          _isCustomPathValid
                              ? Icons.check_circle_outline_rounded
                              : Icons.warning_amber_rounded,
                          size: 16,
                          color: _isCustomPathValid
                              ? DelfanColors.success
                              : DelfanColors.danger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _isCustomPathValid
                                ? strings.customPlayerFound
                                : strings.customPlayerNotFound,
                            style: TextStyle(
                              fontSize: 12,
                              color: _isCustomPathValid
                                  ? DelfanColors.success
                                  : DelfanColors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _confirmAndClearHistory(controller),
                icon: const Icon(Icons.delete_sweep_rounded),
                label: Text(strings.clearHistory),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Mirror & Diagnostics (masked IDs, zero raw tokens)
        Container(
          padding: EdgeInsets.all(cardPad),
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: DelfanColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.diagnosticsSection,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${strings.activeMirror}: ${controller.activeBaseUrl}',
                style: const TextStyle(
                  fontSize: 13,
                  color: DelfanColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${strings.deviceId}: ${controller.maskedAndroidId}',
                style: const TextStyle(
                  fontSize: 13,
                  color: DelfanColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
