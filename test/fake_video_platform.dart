import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Simulates the native player while exercising the real Dart controller.
class FakeVideoPlatform extends VideoPlayerPlatform {
  static FakeVideoPlatform install() {
    final original = VideoPlayerPlatform.instance;
    final fake = FakeVideoPlatform();
    VideoPlayerPlatform.instance = fake;
    addTearDown(() => VideoPlayerPlatform.instance = original);
    return fake;
  }

  final sources = <DataSource>[];
  final disposed = <int>[];
  final playing = <int>{};
  final positions = <int, Duration>{};
  final speeds = <int, double>{};
  final _events = <int, StreamController<VideoEvent>>{};

  /// Player IDs start at 1. Hold an ID to delay its initialization event.
  final held = <int>{};
  final failOnOpen = <int>{};
  final stalledSeeks = <int>{};
  void fail(int id) => _events[id]?.addError(
    PlatformException(code: 'stream', message: 'Stream disconnected'),
  );

  @override
  Future<void> init() async {}

  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource);
    return sources.length;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final events = StreamController<VideoEvent>(onCancel: () async {});
    _events[playerId] = events;
    if (failOnOpen.contains(playerId)) {
      events.addError(
        PlatformException(code: 'load', message: 'Simulated media error'),
      );
    } else if (!held.contains(playerId)) {
      initialize(playerId);
    }
    return events.stream;
  }

  void initialize(int playerId) {
    _events[playerId]?.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(minutes: 1),
        size: const Size(1280, 720),
      ),
    );
  }

  @override
  Future<void> dispose(int playerId) async {
    disposed.add(playerId);
    playing.remove(playerId);
    await _events.remove(playerId)?.close();
  }

  @override
  Future<void> play(int playerId) async {
    playing.add(playerId);
  }

  @override
  Future<void> pause(int playerId) async {
    playing.remove(playerId);
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {
    speeds[playerId] = speed;
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    if (stalledSeeks.contains(playerId)) return Completer<void>().future;
    positions[playerId] = position;
  }

  @override
  Future<Duration> getPosition(int playerId) async =>
      positions[playerId] ?? Duration.zero;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => ColoredBox(
    key: ValueKey('surface-${options.playerId}'),
    color: const Color(0xff101010),
  );
}
