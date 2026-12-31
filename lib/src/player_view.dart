import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'playback_gestures.dart';
import 'playback_session.dart';
import 'player_source.dart';
import 'subtitle_track.dart';
import 'timeline.dart';

enum _Setting { quality, speed, subtitles }

/// Inline player with a full-screen button. The widget owns its controllers.
/// A change to [source] starts a new video. [qualities] are alternative
/// encodings of that same timeline, selectable without losing position.
class PlayerView extends StatefulWidget {
  const PlayerView({
    super.key,
    required this.source,
    this.qualities = const [],
    this.subtitles = const [],
    this.title,
    this.autoPlay = true,
    this.startAt = Duration.zero,
    this.seekStep = const Duration(seconds: 10),
    this.controlsTimeout = const Duration(seconds: 5),
    this.enableDeviceGestures = true,
    this.accentColor = const Color(0xFFFF514B),
    this.onCompleted,
    this.onError,
    this.onFullscreenChanged,
  });

  /// Initial video. Appears alongside alternatives in the quality menu.
  final PlayerSource source;
  final List<PlayerSource> qualities;
  final List<SubtitleTrack> subtitles;
  final String? title;
  final bool autoPlay;
  final Duration startAt;
  final Duration seekStep;
  final Duration controlsTimeout;

  /// Enables system volume and application brightness swipes on mobile.
  final bool enableDeviceGestures;
  final Color accentColor;
  final VoidCallback? onCompleted;

  /// The player shows a generic user-facing error. Handle the cause here.
  final ValueChanged<Object>? onError;

  /// Use this to implement the host app's orientation and system-bar policy.
  final ValueChanged<bool>? onFullscreenChanged;

  @override
  State<PlayerView> createState() => _PlayerViewState();
}

class _PlayerViewState extends State<PlayerView> {
  late final PlaybackSession _session;
  final _portal = OverlayPortalController();
  // Move the same platform view and gesture state between inline and full screen.
  final _surfaceKey = GlobalKey();
  LocalHistoryEntry? _history;
  Timer? _hide;
  Timer? _message;
  bool _visible = true;
  bool _menuOpen = false;
  bool _scrubbing = false;

  @override
  void initState() {
    super.initState();
    _session = PlaybackSession(
      widget.source,
      onError: (error) => widget.onError?.call(error),
      onCompleted: () {
        _reveal();
        widget.onCompleted?.call();
      },
    )..addListener(_refresh);
    _start();
  }

  void _start() {
    _hide?.cancel();
    _message?.cancel();
    _visible = true;
    _scrubbing = false;
    unawaited(
      _session.open(
        widget.source,
        autoPlay: widget.autoPlay,
        startAt: widget.startAt,
      ),
    );
  }

  @override
  void didUpdateWidget(PlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _start();
    } else if (oldWidget.subtitles != widget.subtitles &&
        _session.track != null &&
        !widget.subtitles.contains(_session.track)) {
      unawaited(_session.selectTrack(null));
    }
  }

  void _refresh() {
    if (!mounted) return;
    _message?.cancel();
    if (_session.notice != null) {
      _message = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _session.notice = null);
      });
    }
    _reveal();
  }

  void _scheduleHide() {
    _hide?.cancel();
    if (!_visible ||
        _menuOpen ||
        _scrubbing ||
        _session.controller?.value.isPlaying != true) {
      return;
    }
    _hide = Timer(widget.controlsTimeout, () {
      if (mounted && _session.controller?.value.isPlaying == true) {
        setState(() => _visible = false);
      }
    });
  }

  void _reveal() {
    setState(() => _visible = true);
    _scheduleHide();
  }

  void _toggleFullscreen() {
    if (_history != null) {
      _history!.remove();
      return;
    }
    final route = ModalRoute.of(context);
    if (route == null) return;
    final entry = LocalHistoryEntry(
      onRemove: () {
        if (_history == null) return;
        _history = null;
        _portal.hide();
        _reveal();
        widget.onFullscreenChanged?.call(false);
      },
    );
    _history = entry;
    route.addLocalHistoryEntry(entry);
    _portal.show();
    _reveal();
    widget.onFullscreenChanged?.call(true);
  }

  void _togglePlay() {
    unawaited(
      _session
          .command(
            (player) => player.value.isPlaying ? player.pause() : player.play(),
          )
          .then((_) {
            if (mounted) _scheduleHide();
          }),
    );
    _reveal();
  }

  Future<int?> _choose(String title, List<String> items, {int? selected}) {
    final accent = widget.accentColor;
    return showDialog<int>(
      context: context,
      builder: (dialog) => Theme(
        data: ThemeData.dark(
          useMaterial3: true,
        ).copyWith(colorScheme: ColorScheme.dark(primary: accent)),
        child: SimpleDialog(
          title: Text(
            title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF1A1C22),
          children: [
            for (var i = 0; i < items.length; i++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, i),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        items[i],
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (i == selected)
                      Icon(Icons.check_rounded, color: accent, size: 21),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _settings() async {
    if (_menuOpen) return;
    _menuOpen = true;
    _hide?.cancel();
    final original = widget.source;
    bool current() => mounted && widget.source == original;
    final sources = {widget.source, ...widget.qualities}.toList();
    final tracks = widget.subtitles;
    final options = {
      if (sources.length > 1) _Setting.quality: 'Quality',
      _Setting.speed: 'Speed',
      if (tracks.isNotEmpty) _Setting.subtitles: 'Subtitles',
    };
    try {
      final index = await _choose('Settings', options.values.toList());
      if (!current() || index == null) return;
      final option = options.keys.elementAt(index);
      final title = options[option]!;
      switch (option) {
        case _Setting.quality:
          final selected = await _choose(title, [
            for (final source in sources) source.label,
          ], selected: sources.indexOf(_session.source));
          if (!current() ||
              selected == null ||
              sources[selected] == _session.source) {
            return;
          }
          unawaited(
            _session.open(
              sources[selected],
              autoPlay: widget.autoPlay,
              switchingQuality: true,
            ),
          );
        case _Setting.speed:
          const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
          final selected = await _choose(
            title,
            [
              for (final speed in speeds)
                '${speed == speed.round() ? speed.toInt() : speed}×',
            ],
            selected: speeds.indexOf(
              _session.controller?.value.playbackSpeed ?? 1,
            ),
          );
          if (!current() || selected == null) return;
          unawaited(
            _session.command(
              (player) => player.setPlaybackSpeed(speeds[selected]),
            ),
          );
        case _Setting.subtitles:
          final selected = await _choose(
            title,
            ['Off', for (final track in tracks) track.label],
            selected: _session.track == null
                ? 0
                : tracks.indexOf(_session.track!) + 1,
          );
          if (!current() || selected == null) return;
          unawaited(
            _session.selectTrack(selected == 0 ? null : tracks[selected - 1]),
          );
      }
    } finally {
      _menuOpen = false;
      if (mounted) _reveal();
    }
  }

  @override
  void dispose() {
    _hide?.cancel();
    _message?.cancel();
    final entry = _history;
    _history = null;
    if (entry != null) {
      entry.remove();
      widget.onFullscreenChanged?.call(false);
    }
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (_) => Positioned.fill(child: _surface()),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final content = _history == null
              ? _surface()
              : const ColoredBox(color: Colors.black);
          if (!constraints.hasBoundedHeight || !constraints.hasBoundedWidth) {
            return AspectRatio(aspectRatio: 16 / 9, child: content);
          }
          return SizedBox.expand(child: content);
        },
      ),
    );
  }

  Widget _surface() {
    final player = _session.controller;
    return MouseRegion(
      key: _surfaceKey,
      onHover: (_) {
        if (!_visible) {
          _reveal();
        } else {
          _scheduleHide();
        }
      },
      child: Material(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_session.failed)
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: Colors.white70,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Could not play this video.',
                        style: TextStyle(color: Colors.white),
                      ),
                      TextButton(
                        onPressed: _start,
                        child: Text(
                          'Retry',
                          style: TextStyle(color: widget.accentColor),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (player == null)
              Center(
                child: CircularProgressIndicator(color: widget.accentColor),
              )
            else ...[
              PlaybackGestures(
                key: ValueKey(widget.source),
                onTap: () {
                  if (!_visible) return _reveal();
                  _hide?.cancel();
                  setState(() => _visible = false);
                },
                onSeek: (step) {
                  _scheduleHide();
                  unawaited(
                    _session.command((c) => c.seekTo(c.value.position + step)),
                  );
                },
                enableDeviceGestures: widget.enableDeviceGestures,
                accentColor: widget.accentColor,
                seekStep: widget.seekStep,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: player.value.aspectRatio,
                    child: IgnorePointer(child: VideoPlayer(player)),
                  ),
                ),
              ),
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: player,
                builder: (context, value, child) => IgnorePointer(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (value.isBuffering || _session.switching)
                        Center(
                          child: CircularProgressIndicator(
                            color: widget.accentColor,
                          ),
                        ),
                      if (value.caption.text.isNotEmpty)
                        SafeArea(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                _visible ? 58 : 12,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    value.caption.text,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IgnorePointer(
                ignoring: !_visible,
                child: AnimatedOpacity(
                  opacity: _visible ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x99000000),
                                Colors.transparent,
                                Colors.transparent,
                                Color(0xC9000000),
                              ],
                              stops: [0, 0.35, 0.6, 1],
                            ),
                          ),
                        ),
                      ),
                      SafeArea(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Align(
                              alignment: Alignment.topCenter,
                              child: Row(
                                children: [
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Text(
                                      widget.title ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Settings',
                                    onPressed: _session.switching
                                        ? null
                                        : _settings,
                                    icon: const Icon(
                                      Icons.settings_outlined,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                              ),
                            ),
                            Center(
                              child: ValueListenableBuilder<VideoPlayerValue>(
                                valueListenable: player,
                                builder: (context, value, child) =>
                                    IconButton.filled(
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.black54,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.all(10),
                                      ),
                                      tooltip: value.isPlaying
                                          ? 'Pause'
                                          : 'Play',
                                      onPressed: _togglePlay,
                                      icon: Icon(
                                        value.isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 36,
                                      ),
                                    ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: PlayerTimeline(
                                key: ObjectKey(player),
                                player: player,
                                accent: widget.accentColor,
                                fullscreen: _history != null,
                                onFullscreen: _toggleFullscreen,
                                onScrubbing: (active) {
                                  _scrubbing = active;
                                  _scheduleHide();
                                },
                                onSeek: (position) => unawaited(
                                  _session.command((c) => c.seekTo(position)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_history != null && (player == null || _session.failed))
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    tooltip: 'Exit fullscreen',
                    onPressed: _toggleFullscreen,
                    icon: const Icon(
                      Icons.fullscreen_exit,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            if (_session.notice case final notice?)
              IgnorePointer(
                child: Align(
                  alignment: const Alignment(0, -0.5),
                  child: Container(
                    color: Colors.black87,
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      notice,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
