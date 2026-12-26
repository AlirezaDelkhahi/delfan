import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/delfan_theme.dart';
import '../../core/update/app_updater_interface.dart';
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

  Future<void> _copyText(String text, AppStrings strings) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.linkCopiedNotice)),
    );
  }

  Future<void> _openUrlOrCopy(
    AppStateController controller,
    String url,
  ) async {
    final opened = await controller.openUpdateUrl(url);
    if (!opened && mounted) {
      await _copyText(url, controller.strings);
    }
  }

  Future<void> _showExportBackupDialog(AppStateController controller) async {
    final strings = controller.strings;
    final exported = controller.exportBackup();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DelfanColors.surface,
        title: Text(strings.exportBackup),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.backupExportedNotice,
                  style: const TextStyle(
                    fontSize: 13,
                    color: DelfanColors.textSecondary,
                  ),
                ),
                if (exported.filePath != null) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    exported.filePath!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: DelfanColors.accentAmber,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 180),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: DelfanColors.card,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: DelfanColors.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      exported.json,
                      key: const ValueKey('backup_export_json_text'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(strings.cancel),
          ),
          FilledButton.icon(
            key: const ValueKey('backup_copy_json_btn'),
            onPressed: () => _copyText(exported.json, strings),
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text(strings.copyJson),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportBackupDialog(AppStateController controller) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ImportBackupDialog(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final cfg = controller.config;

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

    final titleLanguageSelector = SegmentedButton<String>(
      key: const ValueKey('settings_title_language_selector'),
      segments: [
        ButtonSegment(value: 'auto', label: Text(strings.titleLangAuto)),
        ButtonSegment(value: 'fa', label: Text(strings.titleLangFa)),
        ButtonSegment(value: 'en', label: Text(strings.titleLangEn)),
      ],
      selected: <String>{cfg.titleLanguage},
      onSelectionChanged: (sel) {
        if (sel.first != cfg.titleLanguage) {
          controller.setTitleLanguagePreference(sel.first);
        }
      },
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
        // Preferences & Player card
        Container(
          padding: EdgeInsets.all(cardPad),
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: DelfanColors.glassBorder),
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
                const SizedBox(height: 14),
                Text(strings.catalogTitleLanguageLabel),
                const SizedBox(height: 10),
                titleLanguageSelector,
              ] else ...[
                Row(
                  children: [
                    Expanded(child: Text(strings.uiLanguage)),
                    uiLanguageSelector,
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: Text(strings.catalogTitleLanguageLabel)),
                    titleLanguageSelector,
                  ],
                ),
              ],
              const SizedBox(height: 10),
              SwitchListTile(
                key: const ValueKey('settings_exclude_asian_anime_switch'),
                contentPadding: EdgeInsets.zero,
                title: Text(strings.excludeAsianAndAnimeLabel),
                subtitle: Text(
                  strings.excludeAsianAndAnimeHint,
                  style: const TextStyle(
                    fontSize: 12,
                    color: DelfanColors.textSecondary,
                  ),
                ),
                value: cfg.excludeAsianAndAnime,
                onChanged: controller.setExcludeAsianAndAnime,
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
              Builder(
                builder: (context) {
                  final prefQualityDropdown = DropdownButton<String>(
                    key: const ValueKey('settings_pref_quality_dropdown'),
                    isExpanded: isCompact,
                    value: cfg.preferredQuality,
                    items: [
                      DropdownMenuItem(
                        value: 'auto',
                        child: Text(strings.prefAuto),
                      ),
                      const DropdownMenuItem(value: '1080', child: Text('1080p')),
                      const DropdownMenuItem(value: '720', child: Text('720p')),
                      const DropdownMenuItem(value: '480', child: Text('480p')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        controller.setPreferredMediaOptions(quality: val);
                      }
                    },
                  );
                  final prefTrackDropdown = DropdownButton<String>(
                    key: const ValueKey('settings_pref_track_dropdown'),
                    isExpanded: isCompact,
                    value: cfg.preferredTrack,
                    items: [
                      DropdownMenuItem(
                        value: 'auto',
                        child: Text(strings.prefAuto),
                      ),
                      DropdownMenuItem(
                        value: 'sub',
                        child: Text(strings.prefSubbed),
                      ),
                      DropdownMenuItem(
                        value: 'dub',
                        child: Text(strings.prefDubbed),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        controller.setPreferredMediaOptions(track: val);
                      }
                    },
                  );
                  final subSizeSelector = SegmentedButton<String>(
                    key: const ValueKey('settings_subtitle_size_selector'),
                    segments: [
                      ButtonSegment(
                        value: 'small',
                        label: Text(strings.subSizeSmall),
                      ),
                      ButtonSegment(
                        value: 'medium',
                        label: Text(strings.subSizeMedium),
                      ),
                      ButtonSegment(
                        value: 'large',
                        label: Text(strings.subSizeLarge),
                      ),
                    ],
                    selected: <String>{cfg.subtitleSize},
                    onSelectionChanged: (sel) =>
                        controller.setSubtitleSize(sel.first),
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isCompact) ...[
                        Text(strings.preferredQualityLabel),
                        const SizedBox(height: 6),
                        prefQualityDropdown,
                        const SizedBox(height: 12),
                        Text(strings.preferredTrackLabel),
                        const SizedBox(height: 6),
                        prefTrackDropdown,
                        const SizedBox(height: 12),
                        Text(strings.subtitleSizeLabel),
                        const SizedBox(height: 8),
                        subSizeSelector,
                      ] else ...[
                        Row(
                          children: [
                            Expanded(child: Text(strings.preferredQualityLabel)),
                            prefQualityDropdown,
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: Text(strings.preferredTrackLabel)),
                            prefTrackDropdown,
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: Text(strings.subtitleSizeLabel)),
                            subSizeSelector,
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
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
        // Local Backup & Transfer card (zero secrets exported)
        Container(
          key: const ValueKey('settings_backup_card'),
          padding: EdgeInsets.all(cardPad),
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: DelfanColors.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.backupSection,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                strings.backupHint,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: DelfanColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.tonalIcon(
                    key: const ValueKey('settings_export_backup_btn'),
                    onPressed: () => _showExportBackupDialog(controller),
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: Text(strings.exportBackup),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('settings_import_backup_btn'),
                    onPressed: () => _showImportBackupDialog(controller),
                    icon: const Icon(Icons.download_for_offline_outlined, size: 18),
                    label: Text(strings.importBackup),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // App Updates card (GitHub Releases)
        Builder(
          builder: (context) {
            final info = controller.latestReleaseInfo;
            return Container(
              key: const ValueKey('settings_updates_card'),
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
                    strings.updatesSection,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${strings.currentVersionLabel}: v${controller.appVersion}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: DelfanColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    key: const ValueKey('settings_check_updates_btn'),
                    onPressed: controller.isCheckingUpdates
                        ? null
                        : () => controller.checkForUpdates(userInitiated: true),
                    icon: controller.isCheckingUpdates
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.system_update_alt_rounded, size: 18),
                    label: Text(
                      controller.isCheckingUpdates
                          ? strings.checkingUpdates
                          : strings.checkForUpdates,
                    ),
                  ),
                  if (controller.updateCheckError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      controller.updateCheckError!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: DelfanColors.danger,
                      ),
                    ),
                  ] else if (info != null && info.hasUpdate) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: DelfanColors.accentAmber.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: DelfanColors.accentAmber.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.updateAvailableBanner(info.latestVersion),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: DelfanColors.accentAmber,
                            ),
                          ),
                          if (info.recommendedAssetName.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              info.recommendedAssetName,
                              style: const TextStyle(
                                fontSize: 12,
                                color: DelfanColors.textSecondary,
                              ),
                            ),
                          ],
                          if (info.releaseNotes.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              info.releaseNotes,
                              style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.45,
                                color: DelfanColors.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          if (controller.canInstallUpdateInApp &&
                              controller.isInstallingUpdate) ...[
                            Builder(
                              builder: (context) {
                                final progress =
                                    controller.updateInstallProgress;
                                final String label;
                                switch (progress.phase) {
                                  case UpdateInstallPhase.downloading:
                                    final dlMb = (progress.downloadedBytes /
                                            (1024 * 1024))
                                        .toStringAsFixed(1);
                                    final total = progress.totalBytes;
                                    final totalMb =
                                        (total != null && total > 0)
                                            ? (total / (1024 * 1024))
                                                .toStringAsFixed(1)
                                            : null;
                                    label = progress.downloadedBytes > 0
                                        ? strings.downloadingUpdateProgress(
                                            dlMb,
                                            totalMb,
                                          )
                                        : strings.downloadingUpdate;
                                  case UpdateInstallPhase.verifying:
                                    label = strings.verifyingUpdate;
                                  case UpdateInstallPhase.installing:
                                    label = strings.installingUpdate;
                                  case UpdateInstallPhase.idle:
                                  case UpdateInstallPhase.completed:
                                  case UpdateInstallPhase.error:
                                    label = strings.downloadingUpdate;
                                }
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      label,
                                      key: const ValueKey(
                                        'settings_update_status_text',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: DelfanColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    LinearProgressIndicator(
                                      key: const ValueKey(
                                        'settings_update_progress_bar',
                                      ),
                                      value: progress.phase ==
                                              UpdateInstallPhase.downloading
                                          ? progress.fraction
                                          : null,
                                      color: DelfanColors.accentAmber,
                                      backgroundColor: DelfanColors.border,
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          key: const ValueKey(
                                            'settings_cancel_update_btn',
                                          ),
                                          onPressed: progress.phase ==
                                                  UpdateInstallPhase.installing
                                              ? null
                                              : controller.cancelUpdateInstall,
                                          icon: const Icon(
                                            Icons.close_rounded,
                                            size: 16,
                                          ),
                                          label: Text(strings.cancel),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                          ] else ...[
                            if (controller.canInstallUpdateInApp &&
                                controller.updateInstallProgress.phase ==
                                    UpdateInstallPhase.error &&
                                controller
                                        .updateInstallProgress.errorMessage !=
                                    null) ...[
                              Text(
                                strings.updateFailedNotice(
                                  controller
                                      .updateInstallProgress.errorMessage!,
                                ),
                                key: const ValueKey(
                                  'settings_update_error_text',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: DelfanColors.danger,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ] else if (controller.canInstallUpdateInApp &&
                                controller.updateInstallProgress.phase ==
                                    UpdateInstallPhase.completed) ...[
                              Text(
                                strings.updateInstallerOpened,
                                key: const ValueKey(
                                  'settings_update_completed_text',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: DelfanColors.success,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (controller.canInstallUpdateInApp)
                                  FilledButton.icon(
                                    key: const ValueKey(
                                      'settings_install_update_btn',
                                    ),
                                    onPressed:
                                        controller.installAvailableUpdate,
                                    icon: Icon(
                                      controller.updateInstallProgress.phase ==
                                              UpdateInstallPhase.error
                                          ? Icons.refresh_rounded
                                          : Icons.system_update_alt_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      controller.updateInstallProgress.phase ==
                                              UpdateInstallPhase.error
                                          ? strings.retryUpdate
                                          : strings.updateNow,
                                    ),
                                  )
                                else
                                  FilledButton.icon(
                                    key: const ValueKey(
                                      'settings_download_update_btn',
                                    ),
                                    onPressed: () => _openUrlOrCopy(
                                      controller,
                                      info.bestActionUrl,
                                    ),
                                    icon: const Icon(
                                      Icons.download_rounded,
                                      size: 16,
                                    ),
                                    label: Text(strings.downloadUpdate),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () => _openUrlOrCopy(
                                    controller,
                                    info.releaseUrl,
                                  ),
                                  icon: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 16,
                                  ),
                                  label: Text(strings.openReleasePage),
                                ),
                                TextButton.icon(
                                  onPressed: () => _copyText(
                                    info.bestActionUrl,
                                    strings,
                                  ),
                                  icon:
                                      const Icon(Icons.copy_rounded, size: 16),
                                  label: Text(strings.copyLink),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else if (controller.hasCheckedUpdates && info != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      strings.upToDateMessage,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: DelfanColors.success,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        // Mirror & Diagnostics (masked IDs, zero raw tokens)
        Container(
          padding: EdgeInsets.all(cardPad),
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: DelfanColors.glassBorder),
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

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog({required this.controller});

  final AppStateController controller;

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  final TextEditingController _textCtrl = TextEditingController();
  bool _merge = true;
  String? _errorText;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.controller.strings;
    return AlertDialog(
      backgroundColor: DelfanColors.surface,
      title: Text(strings.importBackup),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text(strings.mergeMode)),
                  ButtonSegment(value: false, label: Text(strings.replaceMode)),
                ],
                selected: <bool>{_merge},
                onSelectionChanged: (sel) =>
                    setState(() => _merge = sel.first),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  key: const ValueKey('backup_load_file_btn'),
                  onPressed: () {
                    try {
                      final raw = widget.controller.readLocalBackupFile();
                      if (raw == null) {
                        setState(() => _errorText = strings.backupFileNotFound);
                      } else {
                        _textCtrl.text = raw;
                        setState(() => _errorText = null);
                      }
                    } on Object catch (err) {
                      setState(() => _errorText = err.toString());
                    }
                  },
                  icon: const Icon(Icons.file_open_outlined, size: 16),
                  label: Text(strings.loadBackupFile),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('backup_import_field'),
                controller: _textCtrl,
                minLines: 4,
                maxLines: 8,
                decoration: InputDecoration(
                  hintText: strings.pasteBackupJson,
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: DelfanColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancel),
        ),
        FilledButton(
          key: const ValueKey('backup_import_confirm_btn'),
          onPressed: () {
            try {
              widget.controller.importBackupJson(
                _textCtrl.text,
                merge: _merge,
              );
              Navigator.of(context).pop();
            } on Object catch (err) {
              setState(() => _errorText = err.toString());
            }
          },
          child: Text(strings.importBackup),
        ),
      ],
    );
  }
}
