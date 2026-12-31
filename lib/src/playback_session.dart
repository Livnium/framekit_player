import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import 'player_source.dart';
import 'subtitle_track.dart';

/// Owns one active controller and, during a switch, one pending controller.
/// The old video stays usable until the new source has initialized.
final class PlaybackSession extends ChangeNotifier {
  PlaybackSession(
    this.source, {
    required this.onError,
    required this.onCompleted,
  });

  final ValueChanged<Object> onError;
  final VoidCallback onCompleted;
  PlayerSource source;
  VideoPlayerController? controller;
  VideoPlayerController? _pending;
  Completer<void>? _cancel;
  SubtitleTrack? track;
  ClosedCaptionFile? _captions;
  int _trackRevision = 0;
  bool _disposed = false;
  bool failed = false;
  bool _ended = false;
  bool _committing = false;
  bool get switching => _pending != null && controller != null;
  String? notice;

  void _release(VideoPlayerController? player) {
    if (player == null) return;
    player.removeListener(_watch);
    unawaited(
      player.dispose().catchError((Object error) {
        if (!_disposed) onError(error);
      }),
    );
  }

  void _cancelPreparation() {
    _committing = false;
    _cancel?.complete();
    _cancel = null;
    _release(_pending);
    _pending = null;
  }

  Future<void> open(
    PlayerSource next, {
    required bool autoPlay,
    Duration startAt = Duration.zero,
    bool switchingQuality = false,
  }) async {
    _cancelPreparation();
    final old = controller;
    if (!switchingQuality) {
      controller = null;
      _release(old);
      source = next;
      _trackRevision++;
      _captions = null;
      track = null;
    }
    failed = false;
    notice = null;
    final cancel = _cancel = Completer<void>();
    bool current() => !_disposed && _cancel == cancel;
    // Every platform call in a source change must finish, fail, or be
    // cancelled. In particular a hung seek must not strand a paused stream.
    Future<void> prepare(Future<void> call, {int seconds = 10}) =>
        Future.any([call, cancel.future]).timeout(Duration(seconds: seconds));
    bool resume = false;
    try {
      final candidate = _pending = next.createController();
      notifyListeners();
      await prepare(candidate.initialize(), seconds: 30);
      if (!current()) return;
      if (!candidate.value.isInitialized) {
        throw StateError('Video initialization failed.');
      }
      var target = startAt;
      var play = autoPlay;
      if (switchingQuality && old != null) {
        _committing = true;
        play = resume = old.value.isPlaying;
        if (play) await prepare(old.pause());
        if (!current()) return;
        target = old.value.position;
        await prepare(candidate.setPlaybackSpeed(old.value.playbackSpeed));
        if (!current()) return;
      }
      if (target > Duration.zero) await prepare(candidate.seekTo(target));
      if (!current()) return;
      if (play) await prepare(candidate.play());
      if (!current()) return;
      // The subtitle selection can change while the rendition loads.
      if (_captions != null) {
        await prepare(candidate.setClosedCaptionFile(Future.value(_captions!)));
        if (!current()) return;
      }
      if (candidate.value.hasError) {
        throw StateError('Could not prepare this video.');
      }
      failed = false;
      _committing = false;
      _cancel = null;
      _pending = null;
      controller = candidate;
      source = next;
      _ended = false;
      candidate.addListener(_watch);
      if (switchingQuality) _release(old);
      notifyListeners();
    } catch (error) {
      if (!current()) return;
      _cancelPreparation();
      if (controller == null) {
        failed = true;
      } else {
        notice = 'Quality unavailable. Keeping the current video.';
        if (resume) unawaited(command((player) => player.play()));
      }
      notifyListeners();
      onError(error);
    }
  }

  void _watch() {
    final value = controller?.value;
    if (_disposed || value == null) return;
    if (value.hasError && !failed) {
      failed = true;
      notifyListeners();
      onError(StateError(value.errorDescription ?? 'Playback failed.'));
    } else if (!_ended && value.isCompleted) {
      _ended = true;
      onCompleted();
    } else if (!value.isCompleted) {
      _ended = false;
    }
  }

  Future<void> command(
    Future<void> Function(VideoPlayerController) action,
  ) async {
    final player = controller;
    if (player == null || failed || _disposed || _committing) return;
    try {
      await action(player);
    } catch (error) {
      if (_disposed || player != controller) return;
      notice = 'Playback control unavailable.';
      notifyListeners();
      onError(error);
    }
  }

  Future<void> selectTrack(SubtitleTrack? next) async {
    final revision = ++_trackRevision;
    try {
      final loaded = await next?.load();
      if (_disposed || revision != _trackRevision) return;
      _captions = loaded;
      track = next;
      await controller?.setClosedCaptionFile(
        loaded == null ? null : Future.value(loaded),
      );
      if (_disposed || revision != _trackRevision) return;
      notice = null;
      notifyListeners();
    } catch (error) {
      if (_disposed || revision != _trackRevision) return;
      notice = 'Could not load subtitles.';
      notifyListeners();
      onError(error);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelPreparation();
    _release(controller);
    controller = null;
    super.dispose();
  }
}
