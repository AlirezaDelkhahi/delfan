import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';

import '../../core/api/models/media_details.dart';
import '../../core/api/protocol.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/player/stream_url_resolver.dart';
import '../../core/theme/delfan_theme.dart';
import '../shell/app_state_controller.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.session,
    this.enableNativeEngine = true,
    this.playerFactory,
    this.videoControllerFactory,
    this.isMobileOverride,
    this.streamUrlResolver,
  });

  final ActivePlaybackSession session;
  final bool enableNativeEngine;
  final Player Function()? playerFactory;
  final VideoController Function(Player)? videoControllerFactory;
  final bool? isMobileOverride;
  final StreamUrlResolver? streamUrlResolver;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const MethodChannel _windowChannel = MethodChannel(
    'com.delfan/window',
  );

  late final AppStateController _appController;
  final FocusNode _focusNode = FocusNode();

  late final ValueNotifier<Duration> _positionNotifier;
  late final ValueNotifier<Duration> _durationNotifier;
  late final ValueNotifier<bool> _bufferingNotifier;
  late final ValueNotifier<String?> _errorNotifier;
  late final ValueNotifier<List<String>> _subtitleLinesNotifier;

  Player? _player;
  VideoController? _videoController;
  Timer? _saveTimer;
  Timer? _osdTimer;
  Timer? _seekFeedbackTimer;

  bool _disposed = false;
  bool _isOpening = false;
  int _openSeq = 0;
  Duration _lastPosition = Duration.zero;

  bool _isPlaying = true;
  bool _isMuted = false;
  bool _isFullscreen = false;
  bool _mobileUiRestored = false;
  bool _showOsd = true;
  double _volume = 100.0;
  double _rate = 1.0;
  double _subtitleDelaySeconds = 0.0;
  bool _completedForSeq = false;
  bool _upNextDismissedForSeq = false;
  bool _upNextVisible = false;
  double? _dragSeconds;
  double? _lastDoubleTapX;
  String? _seekFeedbackLabel;
  IconData? _seekFeedbackIcon;
  Alignment _seekFeedbackAlignment = const Alignment(0.5, 0);

  bool get _isMobile =>
      widget.isMobileOverride ?? (Platform.isAndroid || Platform.isIOS);

  List<AudioTrack> _audioTracks = const [];
  AudioTrack? _selectedAudioTrack;

  List<SubtitleTrack> _mpvSubtitleTracks = const [];
  final Set<String> _knownMpvSubIds = <String>{};
  final Map<String, String> _externalUrlToMpvId = <String, String>{};
  final List<({String url, String title})> _pendingSubAdds = [];
  SubtitleItem? _pendingExternalSubtitle;
  bool _streamLoadedForSeq = false;
  String? _openedTargetUrlForSeq;
  String? _previousTargetUrlForSeq;
  bool _didDirectFallbackForSeq = false;
  String? _lastNetworkLogDetail;
  int _autoPickedSubtitleForSeq = -1;
  bool _userSelectedSubtitle = false;
  bool _subtitlesOff = false;
  String? _activeMpvSubtitleId;
  String _activeExternalSubtitleUrl = '';

  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  void initState() {
    super.initState();
    _appController = context.read<AppStateController>();

    _positionNotifier = ValueNotifier<Duration>(
      Duration(seconds: widget.session.initialPositionSeconds),
    );
    _durationNotifier = ValueNotifier<Duration>(Duration.zero);
    _bufferingNotifier = ValueNotifier<bool>(
      widget.enableNativeEngine || widget.playerFactory != null,
    );
    _errorNotifier = ValueNotifier<String?>(null);
    _subtitleLinesNotifier = ValueNotifier<List<String>>(const <String>[]);
    _subtitlesOff = widget.session.disableSubtitlesInitially;
    _activeExternalSubtitleUrl =
        widget.session.initialSubtitle?.link.trim() ?? '';

    if (widget.playerFactory != null || widget.enableNativeEngine) {
      _initNativePlayer();
    }

    if (_isMobile) {
      _isFullscreen = true;
      unawaited(_enterMobileLandscapeImmersive());
    }

    _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_disposed && mounted) {
        _persistProgressFor(widget.session);
      }
    });
    _resetOsdTimer();
  }

  static bool _isNonFatalPlayerError(String error) {
    final lower = error.trim().toLowerCase();
    if (lower.isEmpty) return true;
    return lower.contains('could not open codec') ||
        lower.contains('hwdec') ||
        lower.contains('hardware decoding') ||
        lower.contains('failed setup for format') ||
        lower.contains('could not create device');
  }

  static final RegExp _failedToOpenUrlRegex = RegExp(
    r'failed to open\s+(https?://\S+)',
    caseSensitive: false,
  );

  static String _stripTrailingDots(String url) =>
      url.trim().replaceFirst(RegExp(r'\.+$'), '');

  static String? _extractFailedToOpenUrl(String error) {
    final match = _failedToOpenUrlRegex.firstMatch(error);
    if (match == null) return null;
    return _stripTrailingDots(match.group(1)!);
  }

  static bool _isStreamOpenError(String error) {
    final lower = error.trim().toLowerCase();
    return lower.contains('failed to open') ||
        lower.startsWith('tcp:') ||
        lower.contains('http error');
  }

  static bool _isRelevantNetworkLog(PlayerLog log) {
    if (log.level != 'fatal' && log.level != 'error' && log.level != 'warn') {
      return false;
    }
    if (log.prefix != 'ffmpeg' &&
        log.prefix != 'stream' &&
        log.prefix != 'demux') {
      return false;
    }
    final text = log.text.trim();
    if (text.isEmpty || _isNonFatalPlayerError(text)) return false;
    final lower = text.toLowerCase();
    return lower.contains('http') ||
        lower.contains('tcp') ||
        lower.contains('tls') ||
        lower.contains('ssl') ||
        lower.contains('timeout') ||
        lower.contains('timed out') ||
        lower.contains('reset') ||
        lower.contains('refused') ||
        lower.contains('resolve') ||
        lower.contains('400') ||
        lower.contains('403') ||
        lower.contains('404') ||
        lower.contains('500') ||
        lower.contains('502') ||
        lower.contains('503') ||
        lower.contains('i/o error') ||
        lower.contains('end of file');
  }

  Future<void> _setNativePropertySafe(
    NativePlayer platform,
    String key,
    String value,
  ) async {
    try {
      await platform.setProperty(key, value);
    } on Object {
      // Ignore if native backend option is unsupported on this libmpv build.
    }
  }

  Future<void> _initNativePlayer() async {
    final player = widget.playerFactory != null
        ? widget.playerFactory!()
        : Player(
            configuration: const PlayerConfiguration(
              logLevel: MPVLogLevel.warn,
            ),
          );
    final VideoController? controller;
    if (widget.videoControllerFactory != null) {
      controller = widget.videoControllerFactory!(player);
    } else if (widget.playerFactory == null) {
      controller = VideoController(
        player,
        configuration: VideoControllerConfiguration(
          hwdec: (Platform.isLinux || Platform.isWindows) ? 'auto-safe' : null,
        ),
      );
    } else {
      controller = null;
    }

    if (_disposed) {
      unawaited(_disposePlayerSafely(player));
      return;
    }

    final platform = player.platform;
    if (platform is NativePlayer) {
      await _setNativePropertySafe(platform, 'network-timeout', '15');
      await _setNativePropertySafe(
        platform,
        'user-agent',
        streamPlayerUserAgent,
      );
      await _setNativePropertySafe(platform, 'stream-lavf-o', 'icy=0');
      if (_disposed) {
        unawaited(_disposePlayerSafely(player));
        return;
      }
    }

    _player = player;
    _videoController = controller;
    if (controller != null && mounted) {
      setState(() {});
    }

    _subs.add(
      player.stream.playing.listen((playing) {
        if (_disposed || _isOpening || !mounted) return;
        setState(() => _isPlaying = playing);
        if (!playing) {
          _persistProgressFor(widget.session);
        }
      }),
    );
    _subs.add(
      player.stream.position.listen((pos) {
        if (_disposed || _isOpening) return;
        _positionNotifier.value = pos;
        if (pos > _lastPosition &&
            pos > Duration.zero &&
            (_isPlaying || player.state.playing) &&
            _errorNotifier.value != null) {
          _errorNotifier.value = null;
          _lastNetworkLogDetail = null;
        }
        _lastPosition = pos;
        _evaluateUpNext(pos, _durationNotifier.value);
      }),
    );
    _subs.add(
      player.stream.duration.listen((dur) {
        if (_disposed || _isOpening) return;
        _durationNotifier.value = dur;
        if (dur > Duration.zero && !_streamLoadedForSeq) {
          _streamLoadedForSeq = true;
          _previousTargetUrlForSeq = null;
          unawaited(_applyPendingExternalSubtitle(_openSeq));
        }
        _evaluateUpNext(_positionNotifier.value, dur);
      }),
    );
    _subs.add(
      player.stream.buffering.listen((buffering) {
        if (_disposed) return;
        _bufferingNotifier.value = buffering;
      }),
    );
    _subs.add(
      player.stream.completed.listen((completed) {
        if (_disposed || _isOpening || !completed) return;
        _completedForSeq = true;
        _persistProgressFor(widget.session, markWatched: true);
        _evaluateUpNext(
          _positionNotifier.value,
          _durationNotifier.value,
          completed: true,
        );
      }),
    );
    _subs.add(
      player.stream.log.listen((log) {
        if (_disposed || _openedTargetUrlForSeq == null) return;
        if (_isRelevantNetworkLog(log)) {
          _lastNetworkLogDetail = log.text.trim();
        }
      }),
    );
    _subs.add(
      player.stream.error.listen((error) {
        if (_disposed || _isNonFatalPlayerError(error)) {
          if (error.trim().isNotEmpty) {
            debugPrint('Ignoring non-fatal player error: $error');
          }
          return;
        }
        final openedUrl = _openedTargetUrlForSeq;
        if (openedUrl == null) return;
        final errUrl = _extractFailedToOpenUrl(error);
        final prevUrl = _previousTargetUrlForSeq;
        if (!_streamLoadedForSeq &&
            !_didDirectFallbackForSeq &&
            errUrl != null &&
            prevUrl != null &&
            errUrl == _stripTrailingDots(prevUrl) &&
            errUrl != _stripTrailingDots(openedUrl)) {
          return;
        }
        if (!_streamLoadedForSeq &&
            _lastPosition == Duration.zero &&
            !_didDirectFallbackForSeq &&
            openedUrl != widget.session.streamUrl &&
            _isStreamOpenError(error)) {
          _didDirectFallbackForSeq = true;
          unawaited(_openSession(widget.session, skipUrlResolution: true));
          return;
        }
        final detail = _lastNetworkLogDetail;
        final displayError =
            (detail != null && detail.isNotEmpty && !error.contains(detail))
                ? '$error\n$detail'
                : error;
        _bufferingNotifier.value = false;
        _errorNotifier.value = displayError;
      }),
    );
    _subs.add(
      player.stream.subtitle.listen((lines) {
        if (_disposed) return;
        final awaitingExternalMap =
            _activeExternalSubtitleUrl.isNotEmpty &&
            !_externalUrlToMpvId.containsKey(_activeExternalSubtitleUrl);
        if (_subtitlesOff ||
            _isOpening ||
            _pendingExternalSubtitle != null ||
            awaitingExternalMap) {
          _subtitleLinesNotifier.value = const <String>[];
        } else {
          _subtitleLinesNotifier.value = lines;
        }
      }),
    );
    _subs.add(
      player.stream.tracks.listen((tracks) {
        if (_disposed || !mounted) return;
        final realAudio = <AudioTrack>[];
        final seenAudioIds = <String>{};
        for (final t in tracks.audio) {
          if (t.id != 'auto' && t.id != 'no' && seenAudioIds.add(t.id)) {
            realAudio.add(t);
          }
        }

        final realSubs = <SubtitleTrack>[];
        final seenSubIds = <String>{};
        for (final t in tracks.subtitle) {
          if (t.id != 'auto' && t.id != 'no' && seenSubIds.add(t.id)) {
            realSubs.add(t);
          }
        }

        if (_pendingSubAdds.isNotEmpty) {
          final unmatchedTracks = realSubs
              .where((t) => !_knownMpvSubIds.contains(t.id))
              .toList();
          if (unmatchedTracks.isNotEmpty) {
            String? lastMappedUrl;
            // Pass 1: match any pending sub-add entry with an exact title match,
            // skipping container tracks that declare an explicit non-auto language.
            for (var i = 0; i < unmatchedTracks.length;) {
              final track = unmatchedTracks[i];
              if (_hasExplicitContainerLang(track)) {
                i++;
                continue;
              }
              final trackTitle = (track.title ?? '').trim();
              final titleIdx = trackTitle.isEmpty
                  ? -1
                  : _pendingSubAdds.indexWhere(
                      (entry) => entry.title.trim() == trackTitle,
                    );
              if (titleIdx >= 0) {
                final entry = _pendingSubAdds.removeAt(titleIdx);
                _externalUrlToMpvId[entry.url] = track.id;
                lastMappedUrl = entry.url;
                unmatchedTracks.removeAt(i);
              } else {
                i++;
              }
            }
            // Pass 2: FIFO fallback only for tracks compatible with the pending
            // external sub-add (skipping tracks with a conflicting non-empty
            // title or explicit non-auto container language).
            var trackIdx = 0;
            while (_pendingSubAdds.isNotEmpty &&
                trackIdx < unmatchedTracks.length) {
              final entry = _pendingSubAdds.first;
              final track = unmatchedTracks[trackIdx];
              final trackTitle = (track.title ?? '').trim();
              final entryTitle = entry.title.trim();
              final titleConflicts =
                  entryTitle.isNotEmpty &&
                  trackTitle.isNotEmpty &&
                  trackTitle != entryTitle;
              if (titleConflicts || _hasExplicitContainerLang(track)) {
                trackIdx++;
                continue;
              }
              _pendingSubAdds.removeAt(0);
              unmatchedTracks.removeAt(trackIdx);
              _externalUrlToMpvId[entry.url] = track.id;
              lastMappedUrl = entry.url;
            }
            // Re-assert desired state when a sub-add resolves because mpv's
            // `sub-add ... select` auto-selects newly loaded external tracks.
            if (lastMappedUrl != null) {
              if (_subtitlesOff) {
                unawaited(player.setSubtitleTrack(SubtitleTrack.no()));
              } else if (_activeMpvSubtitleId != null) {
                for (final t in realSubs) {
                  if (t.id == _activeMpvSubtitleId) {
                    unawaited(
                      _selectEmbeddedSubtitle(
                        t,
                        userInitiated: false,
                        expectedSeq: _openSeq,
                      ),
                    );
                    break;
                  }
                }
              } else if (_activeExternalSubtitleUrl.isNotEmpty &&
                  _activeExternalSubtitleUrl != lastMappedUrl) {
                final targetId =
                    _externalUrlToMpvId[_activeExternalSubtitleUrl];
                if (targetId != null) {
                  for (final t in realSubs) {
                    if (t.id == targetId) {
                      unawaited(player.setSubtitleTrack(t));
                      break;
                    }
                  }
                }
              }
            }
          }
        }
        _knownMpvSubIds.addAll(realSubs.map((t) => t.id));

        final hasRealVideo = tracks.video.any(
          (t) => t.id != 'auto' && t.id != 'no',
        );
        final hasStreamLoaded =
            hasRealVideo || realAudio.isNotEmpty || realSubs.isNotEmpty;
        if (!_isOpening && hasStreamLoaded && !_streamLoadedForSeq) {
          _streamLoadedForSeq = true;
          _previousTargetUrlForSeq = null;
          unawaited(_applyPendingExternalSubtitle(_openSeq));
        } else if (_isOpening && hasStreamLoaded) {
          _streamLoadedForSeq = true;
          _previousTargetUrlForSeq = null;
        }

        setState(() {
          _audioTracks = realAudio;
          if (_selectedAudioTrack != null &&
              !_audioTracks.contains(_selectedAudioTrack)) {
            _selectedAudioTrack = null;
          }
          _mpvSubtitleTracks = realSubs;
          if (_activeMpvSubtitleId != null &&
              !realSubs.any((t) => t.id == _activeMpvSubtitleId)) {
            _activeMpvSubtitleId = null;
          }
        });

        if (!_isOpening &&
            _autoPickedSubtitleForSeq != _openSeq &&
            !_userSelectedSubtitle &&
            !_subtitlesOff &&
            _pendingExternalSubtitle == null &&
            _activeExternalSubtitleUrl.isEmpty &&
            realSubs.isNotEmpty) {
          _autoPickedSubtitleForSeq = _openSeq;
          final preferred = _pickPreferredEmbeddedSubtitle(realSubs);
          if (preferred != null) {
            unawaited(
              _selectEmbeddedSubtitle(
                preferred,
                userInitiated: false,
                expectedSeq: _openSeq,
              ),
            );
          }
        }
      }),
    );
    _subs.add(
      player.stream.track.listen((track) {
        if (_disposed || _isOpening || !mounted) return;
        var changed = false;
        var nextAudio = _selectedAudioTrack;
        if (track.audio.id != 'auto' &&
            track.audio.id != 'no' &&
            _audioTracks.contains(track.audio) &&
            _selectedAudioTrack?.id != track.audio.id) {
          nextAudio = track.audio;
          changed = true;
        }
        var nextSubId = _activeMpvSubtitleId;
        if (!_subtitlesOff &&
            _activeExternalSubtitleUrl.isEmpty &&
            !_userSelectedSubtitle &&
            _activeMpvSubtitleId == null &&
            _autoPickedSubtitleForSeq != _openSeq &&
            track.subtitle.id != 'auto' &&
            track.subtitle.id != 'no' &&
            _mpvSubtitleTracks.any((t) => t.id == track.subtitle.id)) {
          nextSubId = track.subtitle.id;
          changed = true;
        }
        if (changed) {
          setState(() {
            _selectedAudioTrack = nextAudio;
            _activeMpvSubtitleId = nextSubId;
          });
        }
      }),
    );

    await _openSession(widget.session);
  }

  Future<void> _openSession(
    ActivePlaybackSession session, {
    bool skipUrlResolution = false,
  }) async {
    final player = _player;
    if (player == null || _disposed) return;

    final seq = ++_openSeq;
    _isOpening = true;
    _lastPosition = Duration.zero;
    _positionNotifier.value = Duration(seconds: session.initialPositionSeconds);
    _durationNotifier.value = Duration.zero;
    _bufferingNotifier.value = true;
    _errorNotifier.value = null;
    _dragSeconds = null;
    _subtitleDelaySeconds = 0.0;
    _completedForSeq = false;
    _upNextDismissedForSeq = false;
    _upNextVisible = false;

    _audioTracks = const [];
    _selectedAudioTrack = null;
    _mpvSubtitleTracks = const [];
    _knownMpvSubIds.clear();
    _externalUrlToMpvId.clear();
    _pendingSubAdds.clear();
    _pendingExternalSubtitle = null;
    final previousUrl = _openedTargetUrlForSeq;
    final hadOpenTarget = previousUrl != null;
    _streamLoadedForSeq = false;
    _didDirectFallbackForSeq = skipUrlResolution;
    _previousTargetUrlForSeq = skipUrlResolution ? null : previousUrl;
    _openedTargetUrlForSeq = null;
    _lastNetworkLogDetail = null;
    _autoPickedSubtitleForSeq = -1;
    _userSelectedSubtitle = false;
    _subtitlesOff = session.disableSubtitlesInitially;
    _activeMpvSubtitleId = null;
    _activeExternalSubtitleUrl = session.initialSubtitle?.link.trim() ?? '';
    _subtitleLinesNotifier.value = const <String>[];
    if (mounted) {
      setState(() {});
    }

    try {
      if (hadOpenTarget) {
        try {
          await player.stop();
        } on Object {
          // Ignore stop errors before opening the next session.
        }
        if (_disposed || seq != _openSeq) return;
      }

      var targetStreamUrl = session.streamUrl;
      final resolver = skipUrlResolution
          ? null
          : (widget.streamUrlResolver ??
              ((widget.playerFactory == null && widget.enableNativeEngine)
                  ? resolveFinalStreamUrl
                  : null));
      if (resolver != null) {
        final candidate = (await resolver(session.streamUrl)).trim();
        if (_disposed || seq != _openSeq) return;
        if (isValidHttpUrl(candidate)) {
          targetStreamUrl = candidate;
        }
      }

      _openedTargetUrlForSeq = targetStreamUrl;
      _errorNotifier.value = null;
      final platform = player.platform;
      if (platform is NativePlayer) {
        await _setNativePropertySafe(platform, 'sub-delay', '0.0');
      }
      await player.open(
        Media(
          targetStreamUrl,
          start: session.initialPositionSeconds > 0
              ? Duration(seconds: session.initialPositionSeconds)
              : null,
        ),
      );
      if (_disposed || seq != _openSeq) return;
      _isOpening = false;
      _bufferingNotifier.value = player.state.buffering;

      // Seed already-populated tracks from player.state.tracks so any
      // container tracks discovered before the first stream event are known
      // before queueing external sub-adds.
      if (_mpvSubtitleTracks.isEmpty &&
          player.state.tracks.subtitle.isNotEmpty) {
        final existingSubs = <SubtitleTrack>[];
        final seenSubIds = <String>{};
        for (final t in player.state.tracks.subtitle) {
          if (t.id != 'auto' && t.id != 'no' && seenSubIds.add(t.id)) {
            existingSubs.add(t);
          }
        }
        if (existingSubs.isNotEmpty) {
          _knownMpvSubIds.addAll(existingSubs.map((t) => t.id));
          _mpvSubtitleTracks = existingSubs;
          if (mounted) {
            setState(() {});
          }
        }
      }

      if (player.state.duration > Duration.zero) {
        _durationNotifier.value = player.state.duration;
        _streamLoadedForSeq = true;
        _previousTargetUrlForSeq = null;
      }
      if (mounted && _isPlaying != player.state.playing) {
        setState(() => _isPlaying = player.state.playing);
      }

      if (session.disableSubtitlesInitially) {
        if (!_userSelectedSubtitle && _subtitlesOff) {
          await _turnSubtitlesOff(userInitiated: false, expectedSeq: seq);
        }
      } else if (session.initialSubtitle != null) {
        if (!_userSelectedSubtitle && !_subtitlesOff) {
          _pendingExternalSubtitle = session.initialSubtitle;
          if (_streamLoadedForSeq) {
            await _applyPendingExternalSubtitle(seq);
          }
        }
      } else if (!_userSelectedSubtitle &&
          !_subtitlesOff &&
          _autoPickedSubtitleForSeq != seq &&
          _activeMpvSubtitleId == null &&
          _activeExternalSubtitleUrl.isEmpty) {
        if (_mpvSubtitleTracks.isNotEmpty) {
          _autoPickedSubtitleForSeq = seq;
          final preferred = _pickPreferredEmbeddedSubtitle(_mpvSubtitleTracks);
          if (preferred != null) {
            await _selectEmbeddedSubtitle(
              preferred,
              userInitiated: false,
              expectedSeq: seq,
            );
            return;
          }
        }
        await _setNativeSubVisibility(player, false);
        if (_disposed ||
            seq != _openSeq ||
            _userSelectedSubtitle ||
            _subtitlesOff ||
            _autoPickedSubtitleForSeq == seq ||
            _activeMpvSubtitleId != null ||
            _activeExternalSubtitleUrl.isNotEmpty) {
          return;
        }
        await player.setSubtitleTrack(SubtitleTrack.auto());
      }
    } on Object catch (err) {
      if (_disposed || seq != _openSeq) return;
      _isOpening = false;
      _bufferingNotifier.value = false;
      _errorNotifier.value = err.toString();
    }
  }

  @override
  void didUpdateWidget(covariant PlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.streamUrl != widget.session.streamUrl ||
        oldWidget.session.linkId != widget.session.linkId) {
      _persistProgressFor(oldWidget.session, notify: false);
      if (_player != null) {
        unawaited(_openSession(widget.session));
      } else {
        _audioTracks = const [];
        _selectedAudioTrack = null;
        _mpvSubtitleTracks = const [];
        _activeMpvSubtitleId = null;
        _subtitlesOff = widget.session.disableSubtitlesInitially;
        _activeExternalSubtitleUrl =
            widget.session.initialSubtitle?.link.trim() ?? '';
        _subtitleLinesNotifier.value = const <String>[];
        _dragSeconds = null;
        _subtitleDelaySeconds = 0.0;
        _completedForSeq = false;
        _upNextDismissedForSeq = false;
        _upNextVisible = false;
        _positionNotifier.value = Duration(
          seconds: widget.session.initialPositionSeconds,
        );
        _durationNotifier.value = Duration.zero;
        _errorNotifier.value = null;
      }
    }
  }

  Future<void> _disposePlayerSafely(Player player) async {
    try {
      await player.stop();
    } on Object {
      // Ignore stop errors during teardown.
    }
    try {
      await player.dispose();
    } on Object {
      // Ignore dispose errors during teardown.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _openSeq++;
    _saveTimer?.cancel();
    _saveTimer = null;
    _osdTimer?.cancel();
    _osdTimer = null;
    _seekFeedbackTimer?.cancel();
    _seekFeedbackTimer = null;

    try {
      _persistProgressFor(widget.session, notify: false);
    } on Object catch (err) {
      debugPrint('Failed persisting progress on PlayerScreen dispose: $err');
    }

    final subs = List<StreamSubscription<dynamic>>.from(_subs);
    _subs.clear();
    for (final s in subs) {
      try {
        unawaited(s.cancel());
      } on Object {
        // Ignore cancellation errors.
      }
    }

    final player = _player;
    _player = null;
    _videoController = null;
    if (player != null) {
      unawaited(_disposePlayerSafely(player));
    }

    if (_isMobile) {
      if (!_mobileUiRestored) {
        unawaited(_restoreMobileSystemUi());
      }
    } else if (_isFullscreen) {
      unawaited(_setNativeFullscreen(false));
    }

    _focusNode.dispose();
    _positionNotifier.dispose();
    _durationNotifier.dispose();
    _bufferingNotifier.dispose();
    _errorNotifier.dispose();
    _subtitleLinesNotifier.dispose();
    super.dispose();
  }

  void _resetOsdTimer() {
    _osdTimer?.cancel();
    if (!_disposed && !_showOsd && mounted) {
      setState(() => _showOsd = true);
    }
    _osdTimer = Timer(const Duration(seconds: 3), () {
      if (!_disposed && mounted && _isPlaying) {
        setState(() => _showOsd = false);
      }
    });
  }

  void _persistProgressFor(
    ActivePlaybackSession session, {
    bool markWatched = false,
    bool notify = true,
  }) {
    if (!session.recordHistory) {
      return;
    }
    if (_completedForSeq && !markWatched) {
      return;
    }
    final posSec = _positionNotifier.value.inSeconds;
    final durSec = _durationNotifier.value.inSeconds;
    if (!markWatched && posSec <= 0 && durSec <= 0) {
      return;
    }
    _appController.recordPlaybackProgress(
      sessionOverride: session,
      positionSeconds: posSec,
      durationSeconds: durSec,
      markWatched: markWatched,
      notify: notify,
    );
  }

  static const Set<String> _persianLangCodes = <String>{
    'fa',
    'fas',
    'per',
    'fa-ir',
  };

  static const Map<String, String> _isoLangNames = <String, String>{
    'fa': 'Persian / فارسی',
    'fas': 'Persian / فارسی',
    'per': 'Persian / فارسی',
    'fa-ir': 'Persian / فارسی',
    'en': 'English',
    'eng': 'English',
    'en-us': 'English',
    'en-gb': 'English',
    'ar': 'Arabic',
    'ara': 'Arabic',
    'fr': 'French',
    'fre': 'French',
    'fra': 'French',
    'de': 'German',
    'ger': 'German',
    'deu': 'German',
    'es': 'Spanish',
    'spa': 'Spanish',
    'tr': 'Turkish',
    'tur': 'Turkish',
    'ru': 'Russian',
    'rus': 'Russian',
    'ja': 'Japanese',
    'jpn': 'Japanese',
    'ko': 'Korean',
    'kor': 'Korean',
  };

  static bool _isPersianSubtitleTrack(SubtitleTrack track) {
    final lang = (track.language ?? '').trim().toLowerCase();
    if (_persianLangCodes.contains(lang) || lang.startsWith('fa-')) {
      return true;
    }
    final title = (track.title ?? '').trim().toLowerCase();
    return title.contains('persian') ||
        title.contains('farsi') ||
        title.contains('فارسی');
  }

  SubtitleTrack? _pickPreferredEmbeddedSubtitle(List<SubtitleTrack> tracks) {
    if (tracks.isEmpty) return null;
    final persianTracks = tracks.where(_isPersianSubtitleTrack).toList();
    if (persianTracks.isNotEmpty) {
      return persianTracks.firstWhere(
        (t) => t.isDefault == true,
        orElse: () => persianTracks.first,
      );
    }
    return tracks.firstWhere(
      (t) => t.isDefault == true,
      orElse: () => tracks.first,
    );
  }

  List<SubtitleTrack> get _embeddedOnlySubtitleTracks {
    if (_externalUrlToMpvId.isEmpty) {
      return _mpvSubtitleTracks;
    }
    final externalIds = _externalUrlToMpvId.values.toSet();
    return _mpvSubtitleTracks
        .where((t) => !externalIds.contains(t.id))
        .toList();
  }

  String _friendlyLanguageName(String? rawLang) {
    final clean = (rawLang ?? '').trim();
    if (clean.isEmpty || clean.toLowerCase() == 'auto') {
      return '';
    }
    final lower = clean.toLowerCase();
    return _isoLangNames[lower] ?? clean.toUpperCase();
  }

  String _formatSubtitleTrackLabel(SubtitleTrack track, AppStrings strings) {
    final title = (track.title ?? '').trim();
    final langName = _friendlyLanguageName(track.language);
    if (title.isNotEmpty && langName.isNotEmpty) {
      final lowerTitle = title.toLowerCase();
      final baseLangWord = langName.split(' ').first.toLowerCase();
      if (lowerTitle.contains(langName.toLowerCase()) ||
          lowerTitle.contains(baseLangWord) ||
          (_isPersianSubtitleTrack(track) &&
              (lowerTitle.contains('farsi') ||
                  lowerTitle.contains('persian') ||
                  lowerTitle.contains('فارسی')))) {
        return title;
      }
      return '$title ($langName)';
    }
    if (title.isNotEmpty) return title;
    if (langName.isNotEmpty) return langName;
    return '${strings.subtitleLabel} #${track.id}';
  }

  String _activeSubtitleChipLabel(AppStrings strings) {
    if (_subtitlesOff) {
      return strings.subtitleOff;
    }
    if (_activeExternalSubtitleUrl.isNotEmpty) {
      for (final sub in widget.session.subtitles) {
        if (sub.link.trim() == _activeExternalSubtitleUrl) {
          return sub.title;
        }
      }
    }
    if (_activeMpvSubtitleId != null) {
      for (final track in _mpvSubtitleTracks) {
        if (track.id == _activeMpvSubtitleId) {
          return _formatSubtitleTrackLabel(track, strings);
        }
      }
    }
    return strings.subtitleLabel;
  }

  static bool _hasExplicitContainerLang(SubtitleTrack track) {
    final lang = (track.language ?? '').trim().toLowerCase();
    return lang.isNotEmpty && lang != 'auto';
  }

  bool _isBitmapSubtitleCodec(String? codec) {
    final lower = (codec ?? '').toLowerCase();
    return lower.contains('pgs') ||
        lower.contains('dvd_subtitle') ||
        lower == 'dvdsub' ||
        lower.contains('vob') ||
        lower.contains('dvb') ||
        lower.contains('xsub');
  }

  Future<void> _setNativeSubVisibility(Player player, bool visible) async {
    final platform = player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty('sub-visibility', visible ? 'yes' : 'no');
      } on Object {
        // Ignore if backend property is unavailable.
      }
    }
  }

  Future<void> _turnSubtitlesOff({
    bool userInitiated = true,
    int? expectedSeq,
  }) async {
    if (_disposed || !mounted) return;
    final activeSeq = expectedSeq ?? _openSeq;
    if (activeSeq != _openSeq) return;

    setState(() {
      _subtitlesOff = true;
      _activeMpvSubtitleId = null;
      _activeExternalSubtitleUrl = '';
      _pendingExternalSubtitle = null;
      if (userInitiated) {
        _userSelectedSubtitle = true;
      }
    });
    _subtitleLinesNotifier.value = const <String>[];

    final p = _player;
    if (p == null) return;
    await _setNativeSubVisibility(p, false);
    if (_disposed || activeSeq != _openSeq || !_subtitlesOff) return;
    await p.setSubtitleTrack(SubtitleTrack.no());
  }

  Future<void> _selectEmbeddedSubtitle(
    SubtitleTrack track, {
    bool userInitiated = true,
    int? expectedSeq,
  }) async {
    if (_disposed || !mounted) return;
    final activeSeq = expectedSeq ?? _openSeq;
    if (activeSeq != _openSeq) return;

    setState(() {
      _subtitlesOff = false;
      _activeMpvSubtitleId = track.id;
      _activeExternalSubtitleUrl = '';
      _pendingExternalSubtitle = null;
      if (userInitiated) {
        _userSelectedSubtitle = true;
      }
    });
    _subtitleLinesNotifier.value = const <String>[];

    final p = _player;
    if (p == null) return;
    await _setNativeSubVisibility(p, _isBitmapSubtitleCodec(track.codec));
    if (_disposed ||
        activeSeq != _openSeq ||
        _subtitlesOff ||
        _activeMpvSubtitleId != track.id) {
      return;
    }
    await p.setSubtitleTrack(track);
  }

  Future<void> _selectExternalSubtitle(
    SubtitleItem sub, {
    bool userInitiated = true,
    int? expectedSeq,
  }) async {
    if (_disposed || !mounted) return;
    final activeSeq = expectedSeq ?? _openSeq;
    if (activeSeq != _openSeq) return;

    final cleanUrl = sub.link.trim();
    if (cleanUrl.isEmpty) {
      await _turnSubtitlesOff(
        userInitiated: userInitiated,
        expectedSeq: expectedSeq,
      );
      return;
    }

    setState(() {
      _subtitlesOff = false;
      _activeExternalSubtitleUrl = cleanUrl;
      _activeMpvSubtitleId = null;
      _pendingExternalSubtitle = null;
      if (userInitiated) {
        _userSelectedSubtitle = true;
      }
    });
    _subtitleLinesNotifier.value = const <String>[];

    final p = _player;
    if (p == null) return;
    await _setNativeSubVisibility(p, false);
    if (_disposed ||
        activeSeq != _openSeq ||
        _subtitlesOff ||
        _activeExternalSubtitleUrl != cleanUrl) {
      return;
    }

    final mappedId = _externalUrlToMpvId[cleanUrl];
    if (mappedId != null) {
      for (final existing in _mpvSubtitleTracks) {
        if (existing.id == mappedId) {
          await p.setSubtitleTrack(existing);
          return;
        }
      }
    }

    if (_pendingSubAdds.any((entry) => entry.url == cleanUrl)) {
      return;
    }
    _pendingSubAdds.add((url: cleanUrl, title: sub.title));
    await p.setSubtitleTrack(SubtitleTrack.uri(cleanUrl, title: sub.title));
  }

  Future<void> _applyPendingExternalSubtitle(int seq) async {
    if (_disposed ||
        seq != _openSeq ||
        _pendingExternalSubtitle == null ||
        _userSelectedSubtitle ||
        _subtitlesOff) {
      return;
    }
    final pending = _pendingExternalSubtitle!;
    _pendingExternalSubtitle = null;
    await _selectExternalSubtitle(
      pending,
      userInitiated: false,
      expectedSeq: seq,
    );
  }

  Future<void> _handleSubtitleSelection(String value) async {
    if (value == 'tune') {
      await _openSubtitleTuneSheet();
      return;
    }
    if (value == 'off') {
      await _turnSubtitlesOff();
      return;
    }
    if (value.startsWith('mpv:')) {
      final id = value.substring(4);
      for (final track in _embeddedOnlySubtitleTracks) {
        if (track.id == id) {
          await _selectEmbeddedSubtitle(track);
          return;
        }
      }
      return;
    }
    if (value.startsWith('ext:')) {
      final url = value.substring(4);
      for (final sub in widget.session.subtitles) {
        if (sub.link.trim() == url) {
          await _selectExternalSubtitle(sub);
          return;
        }
      }
    }
  }

  void _cycleSubtitleTrack() {
    _resetOsdTimer();
    _focusNode.requestFocus();
    final embedded = _embeddedOnlySubtitleTracks;
    final externals = widget.session.subtitles;
    if (embedded.isEmpty && externals.isEmpty) {
      return;
    }

    final choices = <String>[
      'off',
      for (final t in embedded) 'mpv:${t.id}',
      for (final s in externals) 'ext:${s.link.trim()}',
    ];

    String currentKey = 'off';
    if (!_subtitlesOff) {
      if (_activeExternalSubtitleUrl.isNotEmpty) {
        currentKey = 'ext:$_activeExternalSubtitleUrl';
      } else if (_activeMpvSubtitleId != null) {
        currentKey = 'mpv:$_activeMpvSubtitleId';
      }
    }
    final currentIdx = choices.indexOf(currentKey);
    final nextIdx = currentIdx < 0 ? 1 : (currentIdx + 1) % choices.length;
    unawaited(_handleSubtitleSelection(choices[nextIdx]));
  }

  Future<void> _togglePlayPause() async {
    _resetOsdTimer();
    _focusNode.requestFocus();
    if (_player != null) {
      await _player!.playOrPause();
    } else if (mounted) {
      setState(() => _isPlaying = !_isPlaying);
      if (!_isPlaying) {
        _persistProgressFor(widget.session);
      }
    }
  }

  Future<void> _seekRelative(int deltaSeconds) async {
    _resetOsdTimer();
    _focusNode.requestFocus();
    final durSec = _durationNotifier.value.inSeconds;
    final targetSec = (_positionNotifier.value.inSeconds + deltaSeconds).clamp(
      0,
      durSec > 0 ? durSec : 86400,
    );
    final nextPos = Duration(seconds: targetSec);
    _positionNotifier.value = nextPos;
    await _player?.seek(nextPos);
  }

  Future<void> _setVolume(double newVol) async {
    _resetOsdTimer();
    final clamped = newVol.clamp(0.0, 100.0);
    setState(() {
      _volume = clamped;
      _isMuted = clamped == 0.0;
    });
    await _player?.setVolume(clamped);
  }

  Future<void> _toggleMute() async {
    _resetOsdTimer();
    _focusNode.requestFocus();
    final nextMuted = !_isMuted;
    setState(() => _isMuted = nextMuted);
    await _player?.setVolume(nextMuted ? 0.0 : _volume);
  }

  double _subtitleSizeScale(String size) {
    switch (size) {
      case 'small':
        return 0.82;
      case 'large':
        return 1.28;
      default:
        return 1.0;
    }
  }

  String _formatDelay(double seconds) {
    if (seconds == 0.0) return '0.0s';
    final prefix = seconds > 0 ? '+' : '';
    return '$prefix${seconds.toStringAsFixed(1)}s';
  }

  Future<void> _setSubtitleDelay(double nextSeconds) async {
    final clamped = ((nextSeconds * 2).round() / 2.0).clamp(-30.0, 30.0);
    if (_disposed || !mounted) return;
    setState(() => _subtitleDelaySeconds = clamped);
    final platform = _player?.platform;
    if (platform is NativePlayer) {
      await _setNativePropertySafe(
        platform,
        'sub-delay',
        clamped.toStringAsFixed(1),
      );
    }
    _showSeekFeedback(
      'Sub ${_formatDelay(clamped)}',
      icon: Icons.subtitles_rounded,
      alignment: const Alignment(0, 0.35),
    );
  }

  void _handlePlayNextEpisode() {
    final err = _appController.playNextEpisode();
    if (err != null && err.isNotEmpty && mounted && !_disposed) {
      setState(() => _upNextVisible = false);
      _errorNotifier.value = err;
    }
  }

  Future<void> _openSubtitleTuneSheet() async {
    if (_disposed || !mounted) return;
    _osdTimer?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: DelfanColors.surface,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final controller = sheetCtx.watch<AppStateController>();
          final strings = controller.strings;
          final currentSize = controller.config.subtitleSize;
          return Directionality(
            textDirection: TextDirection.ltr,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.subtitleSettingsTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${strings.subtitleSyncLabel}: ${_formatDelay(_subtitleDelaySeconds)}',
                      key: const ValueKey('player_sub_delay_label'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: DelfanColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          key: const ValueKey('player_sub_delay_minus'),
                          onPressed: () {
                            final next = _subtitleDelaySeconds - 0.5;
                            unawaited(_setSubtitleDelay(next));
                            setSheetState(() {});
                          },
                          child: const Text('-0.5s'),
                        ),
                        FilledButton.tonal(
                          key: const ValueKey('player_sub_delay_reset'),
                          onPressed: () {
                            unawaited(_setSubtitleDelay(0.0));
                            setSheetState(() {});
                          },
                          child: Text('${strings.resetLabel} (0.0s)'),
                        ),
                        OutlinedButton(
                          key: const ValueKey('player_sub_delay_plus'),
                          onPressed: () {
                            final next = _subtitleDelaySeconds + 0.5;
                            unawaited(_setSubtitleDelay(next));
                            setSheetState(() {});
                          },
                          child: const Text('+0.5s'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      strings.subtitleSizeLabel,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: DelfanColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          key: const ValueKey('player_sub_size_small'),
                          label: Text(strings.subSizeSmall),
                          selected: currentSize == 'small',
                          onSelected: (_) {
                            controller.setSubtitleSize('small');
                            setSheetState(() {});
                          },
                        ),
                        ChoiceChip(
                          key: const ValueKey('player_sub_size_medium'),
                          label: Text(strings.subSizeMedium),
                          selected: currentSize == 'medium',
                          onSelected: (_) {
                            controller.setSubtitleSize('medium');
                            setSheetState(() {});
                          },
                        ),
                        ChoiceChip(
                          key: const ValueKey('player_sub_size_large'),
                          label: Text(strings.subSizeLarge),
                          selected: currentSize == 'large',
                          onSelected: (_) {
                            controller.setSubtitleSize('large');
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    _resetOsdTimer();
    _focusNode.requestFocus();
  }

  void _evaluateUpNext(
    Duration pos,
    Duration dur, {
    bool completed = false,
  }) {
    if (_disposed || !mounted) return;
    final hasNext = _appController.findNextEpisodeLink() != null;
    if (!hasNext || _upNextDismissedForSeq) {
      if (_upNextVisible) {
        setState(() => _upNextVisible = false);
      }
      return;
    }
    if (completed) {
      if (!_upNextVisible) {
        setState(() => _upNextVisible = true);
      }
      return;
    }
    if (dur.inSeconds >= 60) {
      final remaining = dur.inSeconds - pos.inSeconds;
      if (remaining <= 25 && remaining >= 0 && !_upNextVisible) {
        setState(() => _upNextVisible = true);
      } else if (remaining > 30 && _upNextVisible) {
        setState(() => _upNextVisible = false);
      }
    }
  }

  Future<void> _setRate(double rate) async {
    _resetOsdTimer();
    _focusNode.requestFocus();
    setState(() => _rate = rate);
    await _player?.setRate(rate);
  }

  Future<void> _enterMobileLandscapeImmersive() async {
    _mobileUiRestored = false;
    try {
      await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } on Object {
      // Ignore when platform channel is unavailable.
    }
  }

  Future<void> _enterMobilePortrait() async {
    _mobileUiRestored = false;
    try {
      await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
        DeviceOrientation.portraitUp,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } on Object {
      // Ignore when platform channel is unavailable.
    }
  }

  Future<void> _restoreMobileSystemUi() async {
    _mobileUiRestored = true;
    try {
      await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } on Object {
      // Ignore when platform channel is unavailable.
    }
  }

  void _showSeekFeedback(
    String label, {
    IconData? icon,
    Alignment? alignment,
  }) {
    _seekFeedbackTimer?.cancel();
    if (_disposed || !mounted) return;
    setState(() {
      _seekFeedbackLabel = label;
      _seekFeedbackIcon = icon ??
          (label.startsWith('-')
              ? Icons.replay_10_rounded
              : Icons.forward_10_rounded);
      _seekFeedbackAlignment = alignment ??
          (label.startsWith('-')
              ? const Alignment(-0.5, 0)
              : const Alignment(0.5, 0));
    });
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 700), () {
      if (!_disposed && mounted) {
        setState(() {
          _seekFeedbackLabel = null;
          _seekFeedbackIcon = null;
        });
      }
    });
  }

  Future<void> _setNativeFullscreen(bool fullscreen) async {
    try {
      await _windowChannel.invokeMethod<bool>('setFullscreen', fullscreen);
    } on Object {
      // Fallback to in-window full-bleed mode when running in tests.
    }
  }

  Future<void> _toggleFullscreen() async {
    _resetOsdTimer();
    _focusNode.requestFocus();
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    if (_isMobile) {
      if (next) {
        await _enterMobileLandscapeImmersive();
      } else {
        await _enterMobilePortrait();
      }
      return;
    }
    await _setNativeFullscreen(next);
  }

  Future<void> _handleBackButton() async {
    _persistProgressFor(widget.session, notify: false);
    if (_isMobile) {
      _isFullscreen = false;
      unawaited(_restoreMobileSystemUi());
    } else if (_isFullscreen) {
      _isFullscreen = false;
      await _setNativeFullscreen(false);
    }
    if (!mounted || _disposed) return;
    _appController.closePlayer();
  }

  Future<void> _handleExit() async {
    _persistProgressFor(widget.session, notify: false);
    if (_isFullscreen) {
      await _toggleFullscreen();
      return;
    }
    if (!mounted || _disposed) return;
    _appController.closePlayer();
  }

  String _formatClock(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${two(hours)}:${two(minutes)}:${two(seconds)}';
    }
    return '${two(minutes)}:${two(seconds)}';
  }

  Widget _buildSubtitleOverlay(Size viewportSize) {
    return Positioned.fill(
      child: IgnorePointer(
        child: ValueListenableBuilder<List<String>>(
          valueListenable: _subtitleLinesNotifier,
          builder: (context, lines, _) {
            final visibleLines = <String>[
              for (final raw in lines)
                for (final part in raw.split('\n'))
                  if (part.trim().isNotEmpty) part.trim(),
            ];
            if (visibleLines.isEmpty) {
              return const SizedBox.shrink();
            }

            final isCompactViewport =
                viewportSize.width < 680 || viewportSize.height < 500;
            final isNarrowPortrait = viewportSize.width < 480;
            final baseFontSize = isCompactViewport
                ? (viewportSize.height * 0.038).clamp(14.0, 24.0)
                : (viewportSize.height * 0.036).clamp(18.0, 34.0);
            final fontSize =
                baseFontSize *
                _subtitleSizeScale(_appController.config.subtitleSize);
            final hPad = isCompactViewport ? 16.0 : 32.0;
            final bPad = _showOsd
                ? (isNarrowPortrait
                      ? 156.0
                      : (isCompactViewport ? 124.0 : 136.0))
                : (isCompactViewport ? 20.0 : 32.0);
            return AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              padding: EdgeInsets.fromLTRB(hPad, 16, hPad, bPad),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  key: const ValueKey('player_subtitle_overlay'),
                  padding: isCompactViewport
                      ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                      : const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final line in visibleLines)
                        Text(
                          line,
                          textDirection: intl.Bidi.detectRtlDirectionality(line)
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Vazirmatn',
                            fontFamilyFallback: const <String>['Inter'],
                            fontSize: fontSize,
                            height: 1.45,
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                            shadows: const <Shadow>[
                              Shadow(
                                color: Colors.black,
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSubtitleMenuButton(AppStrings strings, {double maxWidth = 165}) {
    final embedded = _embeddedOnlySubtitleTracks;
    final externals = widget.session.subtitles;
    final hasAnySubtitles = embedded.isNotEmpty || externals.isNotEmpty;

    if (!hasAnySubtitles) {
      return IconButton(
        key: const ValueKey('player_subtitle_menu_btn'),
        tooltip: strings.noSubtitlesAvailable,
        onPressed: null,
        icon: const Icon(Icons.subtitles_off_rounded),
      );
    }

    final isActive = !_subtitlesOff &&
        (_activeMpvSubtitleId != null || _activeExternalSubtitleUrl.isNotEmpty);
    final label = _activeSubtitleChipLabel(strings);

    return PopupMenuButton<String>(
      key: const ValueKey('player_subtitle_menu_btn'),
      tooltip: strings.subtitleLabel,
      onOpened: () => _osdTimer?.cancel(),
      onCanceled: _resetOsdTimer,
      onSelected: (val) {
        _resetOsdTimer();
        _focusNode.requestFocus();
        unawaited(_handleSubtitleSelection(val));
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'off',
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: _subtitlesOff
                      ? const Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: DelfanColors.accentAmber,
                        )
                      : null,
                ),
                Expanded(
                  child: Text(
                    strings.subtitleOff,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final track in embedded)
          PopupMenuItem<String>(
            value: 'mpv:${track.id}',
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: (!_subtitlesOff && _activeMpvSubtitleId == track.id)
                        ? const Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: DelfanColors.accentAmber,
                          )
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      _formatSubtitleTrackLabel(track, strings),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final sub in externals)
          PopupMenuItem<String>(
            value: 'ext:${sub.link.trim()}',
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: (!_subtitlesOff &&
                            _activeExternalSubtitleUrl == sub.link.trim())
                        ? const Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: DelfanColors.accentAmber,
                          )
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      '${sub.title} (${strings.externalSubtitleTag})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          key: const ValueKey('player_subtitle_tune_item'),
          value: 'tune',
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                const SizedBox(
                  width: 22,
                  child: Icon(Icons.tune_rounded, size: 17),
                ),
                Expanded(
                  child: Text(
                    _subtitleDelaySeconds == 0.0
                        ? strings.subtitleSettingsTitle
                        : '${strings.subtitleSettingsTitle} (${_formatDelay(_subtitleDelaySeconds)})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: DelfanColors.card.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isActive
                  ? DelfanColors.accentAmber.withValues(alpha: 0.7)
                  : DelfanColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isActive
                    ? Icons.subtitles_rounded
                    : Icons.subtitles_off_rounded,
                size: 18,
                color: isActive
                    ? DelfanColors.accentAmber
                    : DelfanColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isActive
                        ? DelfanColors.textPrimary
                        : DelfanColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAudioDropdown({required double maxWidth}) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: DropdownButton<AudioTrack>(
        isExpanded: true,
        value: _audioTracks.contains(_selectedAudioTrack)
            ? _selectedAudioTrack
            : null,
        hint: const Icon(Icons.audiotrack_rounded, size: 18),
        items: [
          for (final track in _audioTracks)
            DropdownMenuItem(
              value: track,
              child: Text(
                track.title ?? track.language ?? track.id,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (track) async {
          _focusNode.requestFocus();
          if (track != null) {
            setState(() => _selectedAudioTrack = track);
            await _player?.setAudioTrack(track);
          }
        },
      ),
    );
  }

  Widget _buildSpeedDropdown() {
    return DropdownButton<double>(
      key: const ValueKey('player_speed_dropdown'),
      value: _rate,
      items: const [
        DropdownMenuItem(value: 0.75, child: Text('0.75x')),
        DropdownMenuItem(value: 1.0, child: Text('1.0x')),
        DropdownMenuItem(value: 1.25, child: Text('1.25x')),
        DropdownMenuItem(value: 1.5, child: Text('1.5x')),
        DropdownMenuItem(value: 2.0, child: Text('2.0x')),
      ],
      onChanged: (val) {
        if (val != null) {
          _setRate(val);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final nextEpisode = controller.findNextEpisodeLink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaQuery = MediaQuery.of(context);
        final effectiveSize =
            constraints.hasBoundedWidth && constraints.hasBoundedHeight
            ? constraints.biggest
            : mediaQuery.size;
        final width = effectiveSize.width;
        final isCompact = width < 680;
        final isNarrowPortrait = width < 480;
        final subtitleMaxWidth = isCompact ? 115.0 : 165.0;
        final audioMaxWidth = isCompact ? 115.0 : 150.0;
        final compactDensity = isCompact ? VisualDensity.compact : null;

    final playPauseBtn = IconButton(
      key: const ValueKey('player_play_pause_btn'),
      visualDensity: compactDensity,
      onPressed: _togglePlayPause,
      icon: Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
    );
    final rewindBtn = IconButton(
      key: const ValueKey('player_rewind_btn'),
      visualDensity: compactDensity,
      onPressed: () => _seekRelative(-10),
      icon: const Icon(Icons.replay_10_rounded),
    );
    final forwardBtn = IconButton(
      key: const ValueKey('player_forward_btn'),
      visualDensity: compactDensity,
      onPressed: () => _seekRelative(10),
      icon: const Icon(Icons.forward_10_rounded),
    );
    final muteBtn = IconButton(
      key: const ValueKey('player_mute_btn'),
      visualDensity: compactDensity,
      onPressed: _toggleMute,
      icon: Icon(
        _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
      ),
    );
    final fullscreenBtn = IconButton(
      key: const ValueKey('player_fullscreen_btn'),
      visualDensity: compactDensity,
      onPressed: _toggleFullscreen,
      icon: Icon(
        _isFullscreen
            ? Icons.fullscreen_exit_rounded
            : Icons.fullscreen_rounded,
      ),
    );
    final subtitleBtn = _buildSubtitleMenuButton(
      strings,
      maxWidth: subtitleMaxWidth,
    );
    final speedDropdown = _buildSpeedDropdown();

    final widgetTree = CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.space): _togglePlayPause,
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _seekRelative(10),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _seekRelative(-10),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _setVolume(_volume + 10),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _setVolume(_volume - 10),
        const SingleActivator(LogicalKeyboardKey.keyM): _toggleMute,
        const SingleActivator(LogicalKeyboardKey.keyF): _toggleFullscreen,
        const SingleActivator(LogicalKeyboardKey.keyC): _cycleSubtitleTrack,
        const SingleActivator(LogicalKeyboardKey.keyG): () =>
            unawaited(_setSubtitleDelay(_subtitleDelaySeconds - 0.5)),
        const SingleActivator(LogicalKeyboardKey.keyH): () =>
            unawaited(_setSubtitleDelay(_subtitleDelaySeconds + 0.5)),
        const SingleActivator(LogicalKeyboardKey.escape): _handleExit,
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: MouseRegion(
          onHover: (_) => _resetOsdTimer(),
          child: Container(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_videoController != null)
                  Video(
                    controller: _videoController!,
                    controls: NoVideoControls,
                    subtitleViewConfiguration:
                        const SubtitleViewConfiguration(visible: false),
                  )
                else
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_circle_outline_rounded,
                          size: 64,
                          color: DelfanColors.accentAmber,
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            widget.session.title,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            widget.session.streamUrl,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: DelfanColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('player_touch_surface'),
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      _focusNode.requestFocus();
                      if (_showOsd) {
                        _osdTimer?.cancel();
                        if (mounted) {
                          setState(() => _showOsd = false);
                        }
                      } else {
                        _resetOsdTimer();
                      }
                    },
                    onDoubleTapDown: (details) {
                      _lastDoubleTapX = details.localPosition.dx;
                    },
                    onDoubleTap: () {
                      final tapX = _lastDoubleTapX;
                      if (tapX == null) return;
                      final isLeft = tapX < width / 2;
                      unawaited(_seekRelative(isLeft ? -10 : 10));
                      _showSeekFeedback(isLeft ? '-10s' : '+10s');
                    },
                  ),
                ),
                _buildSubtitleOverlay(effectiveSize),
                if (_upNextVisible &&
                    nextEpisode != null &&
                    !_upNextDismissedForSeq)
                  Positioned(
                    right: isCompact ? 14 : 24,
                    bottom: _showOsd ? (isCompact ? 116 : 124) : 28,
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        key: const ValueKey('player_up_next_card'),
                        constraints: BoxConstraints(
                          maxWidth: isCompact ? 260 : 320,
                        ),
                        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                        decoration: BoxDecoration(
                          color: DelfanColors.surface.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: DelfanColors.accentAmber.withValues(
                              alpha: 0.65,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    strings.upNextLabel,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: DelfanColors.accentAmber,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    nextEpisode.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textDirection:
                                        intl.Bidi.detectRtlDirectionality(
                                          nextEpisode.name,
                                        )
                                            ? TextDirection.rtl
                                            : TextDirection.ltr,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              key: const ValueKey('player_up_next_play_btn'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _handlePlayNextEpisode,
                              child: Text(strings.playNowLabel),
                            ),
                            IconButton(
                              key: const ValueKey('player_up_next_dismiss_btn'),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                setState(() {
                                  _upNextDismissedForSeq = true;
                                  _upNextVisible = false;
                                });
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_seekFeedbackLabel != null)
                  IgnorePointer(
                    child: Align(
                      alignment: _seekFeedbackAlignment,
                      child: Container(
                        key: const ValueKey('player_seek_feedback'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: DelfanColors.accentAmber.withValues(
                              alpha: 0.55,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _seekFeedbackIcon ?? Icons.forward_10_rounded,
                              color: DelfanColors.accentAmber,
                              size: 22,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _seekFeedbackLabel!,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                // Buffering spinner overlay
                ValueListenableBuilder<bool>(
                  valueListenable: _bufferingNotifier,
                  builder: (context, buffering, _) {
                    if (!buffering) return const SizedBox.shrink();
                    return const IgnorePointer(
                      child: Center(
                        child: CircularProgressIndicator(
                          key: ValueKey('player_buffering_spinner'),
                        ),
                      ),
                    );
                  },
                ),
                // Error overlay with Retry & Back
                ValueListenableBuilder<String?>(
                  valueListenable: _errorNotifier,
                  builder: (context, error, _) {
                    if (error == null) return const SizedBox.shrink();
                    return Container(
                      key: const ValueKey('player_error_overlay'),
                      color: Colors.black.withValues(alpha: 0.82),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(24),
                      child: SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 48,
                                color: DelfanColors.danger,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                strings.playbackErrorTitle,
                                textDirection:
                                    intl.Bidi.detectRtlDirectionality(
                                      strings.playbackErrorTitle,
                                    )
                                        ? TextDirection.rtl
                                        : TextDirection.ltr,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                error,
                                textDirection:
                                    intl.Bidi.detectRtlDirectionality(error)
                                        ? TextDirection.rtl
                                        : TextDirection.ltr,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: DelfanColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  FilledButton.icon(
                                    key: const ValueKey('player_retry_btn'),
                                    onPressed: () =>
                                        _openSession(widget.session),
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: Text(strings.retry),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _handleBackButton,
                                    icon: const Icon(Icons.arrow_back_rounded),
                                    label: Text(strings.back),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (_showOsd)
                  Column(
                    children: [
                      // Top OSD bar
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.85),
                              Colors.transparent,
                            ],
                          ),
                        ),
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: isCompact ? 12 : 20,
                              vertical: isCompact ? 8 : 14,
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  key: const ValueKey('player_back_btn'),
                                  visualDensity: compactDensity,
                                  onPressed: _handleBackButton,
                                  icon: const Icon(Icons.arrow_back_rounded),
                                ),
                                SizedBox(width: isCompact ? 4 : 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.session.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textDirection:
                                            intl.Bidi.detectRtlDirectionality(
                                              widget.session.title,
                                            )
                                                ? TextDirection.rtl
                                                : TextDirection.ltr,
                                        style: TextStyle(
                                          fontSize: isCompact ? 14 : 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (widget
                                              .session
                                              .seasonTitle
                                              .isNotEmpty ||
                                          widget
                                              .session
                                              .qualityLabel
                                              .isNotEmpty)
                                        Text(
                                          [
                                            if (widget
                                                .session
                                                .seasonTitle
                                                .isNotEmpty)
                                              widget.session.seasonTitle,
                                            if (widget
                                                .session
                                                .qualityLabel
                                                .isNotEmpty)
                                              widget.session.qualityLabel,
                                          ].join(' • '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: DelfanColors.textSecondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (nextEpisode != null) ...[
                                  const SizedBox(width: 8),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: isCompact ? 130 : 220,
                                    ),
                                    child: FilledButton.tonal(
                                      key: const ValueKey(
                                        'player_next_episode_btn',
                                      ),
                                      style: isCompact
                                          ? FilledButton.styleFrom(
                                              minimumSize: const Size(0, 34),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                  ),
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            )
                                          : null,
                                      onPressed: _handlePlayNextEpisode,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.skip_next_rounded,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              nextEpisode.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textDirection: intl.Bidi
                                                      .detectRtlDirectionality(
                                                        nextEpisode.name,
                                                      )
                                                  ? TextDirection.rtl
                                                  : TextDirection.ltr,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Bottom OSD controls
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.90),
                              Colors.transparent,
                            ],
                          ),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: isCompact
                                ? const EdgeInsets.fromLTRB(12, 8, 12, 12)
                                : const EdgeInsets.fromLTRB(20, 12, 20, 18),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ValueListenableBuilder<Duration>(
                                  valueListenable: _durationNotifier,
                                  builder: (context, duration, _) {
                                    return ValueListenableBuilder<Duration>(
                                      valueListenable: _positionNotifier,
                                      builder: (context, position, _) {
                                        final maxSec = duration.inSeconds > 0
                                            ? duration.inSeconds.toDouble()
                                            : 3600.0;
                                        final displaySec =
                                            (_dragSeconds ??
                                                    position.inSeconds
                                                        .toDouble())
                                                .clamp(0.0, maxSec);
                                        final displayDur = Duration(
                                          seconds: displaySec.round(),
                                        );
                                        return Row(
                                          children: [
                                            Text(
                                              _formatClock(displayDur),
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                            Expanded(
                                              child: Slider(
                                                key: const ValueKey(
                                                  'player_seek_slider',
                                                ),
                                                value: displaySec,
                                                max: maxSec,
                                                onChanged: (val) {
                                                  _resetOsdTimer();
                                                  setState(
                                                    () => _dragSeconds = val,
                                                  );
                                                },
                                                onChangeEnd: (val) async {
                                                  final pos = Duration(
                                                    seconds: val.round(),
                                                  );
                                                  _positionNotifier.value = pos;
                                                  setState(
                                                    () => _dragSeconds = null,
                                                  );
                                                  _focusNode.requestFocus();
                                                  await _player?.seek(pos);
                                                },
                                              ),
                                            ),
                                            Text(
                                              _formatClock(duration),
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    );
                                  },
                                ),
                                if (isNarrowPortrait) ...[
                                  Row(
                                    children: [
                                      playPauseBtn,
                                      rewindBtn,
                                      forwardBtn,
                                      const Spacer(),
                                      muteBtn,
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Flexible(child: subtitleBtn),
                                            if (_subtitleDelaySeconds != 0.0) ...[
                                              const SizedBox(width: 4),
                                              ActionChip(
                                                key: const ValueKey(
                                                  'player_sub_delay_pill',
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                label: Text(
                                                  _formatDelay(
                                                    _subtitleDelaySeconds,
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                                onPressed:
                                                    _openSubtitleTuneSheet,
                                              ),
                                            ],
                                            if (_audioTracks.length > 1) ...[
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: _buildAudioDropdown(
                                                  maxWidth: audioMaxWidth,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      speedDropdown,
                                      const SizedBox(width: 4),
                                      fullscreenBtn,
                                    ],
                                  ),
                                ] else
                                  Row(
                                    children: [
                                      playPauseBtn,
                                      rewindBtn,
                                      forwardBtn,
                                      muteBtn,
                                      if (!isCompact)
                                        SizedBox(
                                          width: 100,
                                          child: Slider(
                                            value: _isMuted ? 0.0 : _volume,
                                            max: 100.0,
                                            onChanged: _setVolume,
                                          ),
                                        ),
                                      Expanded(
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            Flexible(child: subtitleBtn),
                                            if (_subtitleDelaySeconds != 0.0) ...[
                                              const SizedBox(width: 6),
                                              ActionChip(
                                                key: const ValueKey(
                                                  'player_sub_delay_pill',
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                label: Text(
                                                  _formatDelay(
                                                    _subtitleDelaySeconds,
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                                onPressed:
                                                    _openSubtitleTuneSheet,
                                              ),
                                            ],
                                            if (_audioTracks.length > 1) ...[
                                              SizedBox(
                                                width: isCompact ? 6 : 12,
                                              ),
                                              Flexible(
                                                child: _buildAudioDropdown(
                                                  maxWidth: audioMaxWidth,
                                                ),
                                              ),
                                            ],
                                            SizedBox(width: isCompact ? 6 : 12),
                                            speedDropdown,
                                            SizedBox(width: isCompact ? 4 : 8),
                                            fullscreenBtn,
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    final ltrWidgetTree = Directionality(
      key: const ValueKey('player_ltr_root'),
      textDirection: TextDirection.ltr,
      child: widgetTree,
    );

        if ((effectiveSize.width - mediaQuery.size.width).abs() > 0.5 ||
            (effectiveSize.height - mediaQuery.size.height).abs() > 0.5) {
          return MediaQuery(
            data: mediaQuery.copyWith(size: effectiveSize),
            child: ltrWidgetTree,
          );
        }
        return ltrWidgetTree;
      },
    );
  }
}
