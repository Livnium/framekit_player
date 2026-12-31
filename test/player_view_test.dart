import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:framekit_player/framekit_player.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'fake_video_platform.dart';

const _subtitles = '''WEBVTT

00:10.000 --> 00:20.000
The first scene

00:21.000 --> 00:30.000
The second scene
''';

PlayerView _player({PlayerSource? source, bool autoPlay = true}) {
  return PlayerView(
    source:
        source ??
        PlayerSource.network(
          Uri.parse('https://test.invalid/master.m3u8'),
          label: 'Auto',
        ),
    qualities: [
      PlayerSource.network(
        Uri.parse('https://test.invalid/720.mp4'),
        label: '720p',
      ),
    ],
    subtitles: const [SubtitleTrack.inline('English', _subtitles)],
    autoPlay: autoPlay,
    enableDeviceGestures: false,
  );
}

// Bound the time spent advancing routes so an intentionally pending video
// never has to settle its progress indicator.
Future<void> _advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _open(WidgetTester tester, {bool autoPlay = true}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(body: _player(autoPlay: autoPlay)),
              ),
            ),
            child: const Text('Open player'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open player'));
  await _advance(tester);
}

Future<void> _pop(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(PlayerView))).pop();
  await _advance(tester);
  expect(find.text('Open player'), findsOneWidget);
}

Future<void> _choose(
  WidgetTester tester,
  String category,
  String option,
) async {
  await tester.tap(find.byTooltip('Settings'));
  await _advance(tester);
  await tester.tap(find.text(category).last);
  await _advance(tester);
  final choice = find.text(option).last;
  await tester.ensureVisible(choice);
  await tester.pump();
  await tester.tap(choice);
  await _advance(tester);
}

Future<void> _advanceVideo(
  WidgetTester tester,
  FakeVideoPlatform fake,
  int id,
  int seconds,
) async {
  fake.positions[id] = Duration(seconds: seconds);
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump();
}

void main() {
  late FakeVideoPlatform fake;
  setUp(() {
    fake = FakeVideoPlatform.install();
  });

  testWidgets('local playback needs no HTTP requests or caption prefetch', (
    tester,
  ) async {
    final requests = <Uri>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PlayerView(
                source: PlayerSource.file('/videos/saved clip.mp4'),
                autoPlay: true,
                enableDeviceGestures: false,
                subtitles: [
                  SubtitleTrack.network(
                    'Optional',
                    Uri.parse('https://test.invalid/captions.vtt'),
                  ),
                ],
              ),
            ),
          ),
        );
        await _advance(tester);
      },
      () => MockClient((request) async {
        requests.add(request.url);
        return http.Response('', 503);
      }),
    );

    expect(requests, isEmpty);
    expect(fake.sources.single.sourceType, DataSourceType.file);
    expect(
      fake.sources.single.uri,
      Uri.file('/videos/saved clip.mp4').toString(),
    );
    expect(fake.playing, {1});
  });

  testWidgets(
    'rebuilding the same source keeps playback, replacing it resets',
    (tester) async {
      Future<void> render(String path) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: _player(source: PlayerSource.asset(path))),
          ),
        );
        await _advance(tester);
      }

      await render('assets/first.mp4');
      expect(fake.sources.single.sourceType, DataSourceType.asset);
      await _advanceVideo(tester, fake, 1, 15);
      await render('assets/first.mp4');
      expect(fake.sources, hasLength(1));
      expect(fake.disposed, isEmpty);
      await render('assets/next.mp4');
      expect(fake.sources.last.asset, 'assets/next.mp4');
      expect(fake.disposed, [1]);
      expect(fake.playing, {2});
      expect(fake.positions[2] ?? Duration.zero, Duration.zero);
    },
  );

  testWidgets('elapsed time and progress follow the current controller', (
    tester,
  ) async {
    await _open(tester);
    await _advanceVideo(tester, fake, 1, 15);
    expect(find.textContaining('0:15'), findsOneWidget);
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(
      (slider.value - slider.min) / (slider.max - slider.min),
      closeTo(0.25, 0.001),
    );
  });

  testWidgets('play, pause and exit cancel all timers', (tester) async {
    await _open(tester, autoPlay: false);
    expect(fake.playing, isEmpty);
    await tester.tap(find.byTooltip('Play'));
    await _advance(tester);
    expect(fake.playing, {1});
    await tester.tap(find.byTooltip('Pause'));
    await _advance(tester);
    expect(fake.playing, isEmpty);
    await tester.tap(find.byTooltip('Play'));
    await _advance(tester);
    await _pop(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(fake.playing, isEmpty);
    expect(fake.disposed, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving before initialization releases the pending source', (
    tester,
  ) async {
    fake.held.add(1);
    await _open(tester);
    expect(fake.sources, hasLength(1));
    await _pop(tester);
    fake.initialize(1);
    await _advance(tester);
    expect(fake.disposed, [1]);
    expect(fake.playing, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed initial source can be retried', (tester) async {
    fake.failOnOpen.add(1);
    await _open(tester);
    await tester.tap(find.text('Retry'));
    await _advance(tester);
    expect(fake.disposed, [1]);
    expect(fake.playing, {2});
    expect(find.text('Retry'), findsNothing);
    expect(fake.sources.last.uri, fake.sources.first.uri);
  });

  testWidgets(
    'switching quality preserves playback and closes only the picker',
    (tester) async {
      await _open(tester);
      expect(fake.sources.single.uri, 'https://test.invalid/master.m3u8');
      await _advanceVideo(tester, fake, 1, 15);
      await _choose(tester, 'Speed', '1.5×');
      expect(fake.speeds[1], 1.5);
      await _choose(tester, 'Quality', '720p');
      expect(fake.sources.last.uri, 'https://test.invalid/720.mp4');
      expect(fake.disposed, [1]);
      expect(fake.playing, {2});
      expect(fake.positions[2], const Duration(seconds: 15));
      expect(fake.speeds[2], 1.5);
      expect(find.byKey(const ValueKey('surface-2')), findsOneWidget);
      expect(find.text('Open player'), findsNothing);
      await _advanceVideo(tester, fake, 2, 24);
      expect(find.textContaining('0:24'), findsOneWidget);
      await _pop(tester);
      expect(fake.disposed, [1, 2]);
    },
  );

  testWidgets('a delayed quality change keeps a paused video paused', (
    tester,
  ) async {
    fake.held.add(2);
    await _open(tester);
    await _advanceVideo(tester, fake, 1, 18);
    await tester.tap(find.byTooltip('Pause'));
    await _advance(tester);
    await _choose(tester, 'Quality', '720p');
    expect(fake.sources, hasLength(2));
    await tester.pump(const Duration(seconds: 1));
    fake.initialize(2);
    await _advance(tester);
    expect(fake.playing, isEmpty);
    expect(fake.positions[2], const Duration(seconds: 18));
    expect(fake.disposed, [1]);
    expect(find.byKey(const ValueKey('surface-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing during a quality change releases both players', (
    tester,
  ) async {
    fake.held.add(2);
    await _open(tester);
    await _choose(tester, 'Quality', '720p');
    expect(fake.sources, hasLength(2));
    await _pop(tester);
    fake.initialize(2);
    await _advance(tester);
    expect(fake.disposed, unorderedEquals([1, 2]));
    expect(fake.playing, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed quality change keeps the working stream available', (
    tester,
  ) async {
    fake.failOnOpen.add(2);
    await _open(tester);
    await _choose(tester, 'Quality', '720p');
    expect(fake.disposed, [2]);
    expect(fake.playing, {1});
    expect(find.byKey(const ValueKey('surface-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('subtitles follow quality changes and can be switched off', (
    tester,
  ) async {
    await _open(tester);
    await _advanceVideo(tester, fake, 1, 15);
    await _choose(tester, 'Subtitles', 'English');
    expect(find.textContaining('The first scene'), findsOneWidget);
    await _choose(tester, 'Quality', '720p');
    await _advanceVideo(tester, fake, 2, 25);
    expect(find.textContaining('The first scene'), findsNothing);
    expect(find.textContaining('The second scene'), findsOneWidget);
    await _choose(tester, 'Subtitles', 'Off');
    expect(find.textContaining('The second scene'), findsNothing);
  });

  testWidgets(
    'the replacement still opens if the first source fails during a switch',
    (tester) async {
      fake.held.add(2);
      await _open(tester);
      await _choose(tester, 'Quality', '720p');
      fake.fail(1);
      await _advance(tester);
      fake.initialize(2);
      await _advance(tester);
      expect(find.byKey(const ValueKey('surface-2')), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(fake.disposed, [1]);
    },
  );

  testWidgets(
    'a stalled seek releases the pending video and resumes the previous one',
    (tester) async {
      fake.stalledSeeks.add(2);
      await _open(tester);
      await _advanceVideo(tester, fake, 1, 15);
      await _choose(tester, 'Quality', '720p');
      expect(fake.playing, isEmpty);
      await tester.pump(const Duration(seconds: 11));
      await _advance(tester);
      expect(fake.playing, {1});
      expect(fake.disposed, [2]);
      expect(find.byKey(const ValueKey('surface-1')), findsOneWidget);
    },
  );

  testWidgets('initialization timeout makes retry available', (tester) async {
    fake.held.add(1);
    await _open(tester);
    await tester.pump(const Duration(seconds: 31));
    await _advance(tester);
    expect(find.text('Retry'), findsOneWidget);
    expect(fake.disposed, [1]);
    await tester.tap(find.text('Retry'));
    await _advance(tester);
    expect(fake.playing, {2});
  });
}
