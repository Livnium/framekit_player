import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:framekit_player/src/playback_gestures.dart';

const _brightness = MethodChannel('github.com/aaassseee/screen_brightness');
const _volume = MethodChannel('com.kurenai7968.volume_controller.method');
const _left = Offset(140, 300);
const _right = Offset(660, 300);
const _step = Duration(seconds: 15);

Future<void> _mount(
  WidgetTester tester, {
  bool enableDeviceGestures = true,
  VoidCallback? onTap,
  ValueChanged<Duration>? onSeek,
}) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        child: PlaybackGestures(
          onTap: onTap ?? () {},
          onSeek: onSeek ?? (_) {},
          seekStep: _step,
          accentColor: Colors.teal,
          enableDeviceGestures: enableDeviceGestures,
          child: const ColoredBox(color: Colors.black),
        ),
      ),
    ),
  );
}

void main() {
  late List<MethodCall> calls;

  void mockDevice(Future<Object?> Function(MethodCall call) handler) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final channel in [_brightness, _volume]) {
      messenger.setMockMethodCallHandler(channel, (call) {
        calls.add(call);
        return handler(call);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
  }

  setUp(() {
    calls = [];
    mockDevice((call) async => call.method.startsWith('get') ? 0.5 : null);
  });

  testWidgets('single taps toggle, double taps seek in either direction', (
    tester,
  ) async {
    var taps = 0;
    final seeks = <Duration>[];
    await _mount(tester, onTap: () => taps++, onSeek: seeks.add);
    await tester.tapAt(_left);
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, 1);

    for (final where in [_left, _right]) {
      await tester.tapAt(where);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(where);
      await tester.pump();
      expect(find.text(where == _left ? '−15 s' : '+15 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(Text), findsNothing);
    }
    expect(seeks, [-_step, _step]);
    expect(taps, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 60));
    expect(calls, isEmpty);
  });

  testWidgets('pinch zoom is clipped, bounded, and never adjusts a device', (
    tester,
  ) async {
    await _mount(tester);
    final left = await tester.startGesture(const Offset(350, 300), pointer: 1);
    final right = await tester.startGesture(const Offset(450, 300), pointer: 2);
    await left.moveBy(const Offset(-120, 0));
    await right.moveBy(const Offset(120, 0));
    await tester.pump();
    final zoom = find.descendant(
      of: find.byType(PlaybackGestures),
      matching: find.byType(Transform),
    );
    expect(tester.widget<Transform>(zoom).transform.entry(0, 0), 2.0);
    expect(
      find.ancestor(of: zoom, matching: find.byType(ClipRect)),
      findsWidgets,
    );
    await left.up();
    await right.moveBy(const Offset(0, 100));
    await right.up();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 60));
    expect(calls, isEmpty);
  });

  testWidgets('device gestures respect the flag and ignore horizontal drags', (
    tester,
  ) async {
    await _mount(tester, enableDeviceGestures: false);
    await tester.dragFrom(_left, const Offset(0, -100));
    await tester.dragFrom(_right, const Offset(0, 100));
    await _mount(tester);
    await tester.dragFrom(_left, const Offset(200, 10));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 60));
    expect(calls, isEmpty);
  });

  testWidgets('left swipe adjusts app brightness and restores it on exit', (
    tester,
  ) async {
    await _mount(tester);
    expect(calls, isEmpty);
    await tester.dragFrom(_left, const Offset(0, -150));
    await tester.pump();
    expect(calls.first.method, 'getApplicationScreenBrightness');
    expect(calls.last.method, 'setApplicationScreenBrightness');
    expect(calls.last.arguments['brightness'], closeTo(0.75, 0.001));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 60));
    expect(calls.last.method, 'resetApplicationScreenBrightness');
  });

  testWidgets('right swipe changes volume without touching brightness', (
    tester,
  ) async {
    await _mount(tester);
    await tester.dragFrom(_right, const Offset(0, 150));
    await tester.pump();
    expect(calls.first.method, 'getVolume');
    expect(calls.last.method, 'setVolume');
    expect(calls.last.arguments['volume'], closeTo(0.25, 0.001));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 60));
    expect(calls.every((call) => call.method.endsWith('Volume')), isTrue);
  });

  testWidgets('failed plugin requests leave taps working and skip reset', (
    tester,
  ) async {
    mockDevice((_) async => throw PlatformException(code: 'unsupported'));
    var taps = 0;
    await _mount(tester, onTap: () => taps++);
    await tester.dragFrom(_left, const Offset(0, -100));
    await tester.pump();
    expect(find.text('Unavailable'), findsOneWidget);
    await tester.tapAt(_right);
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 60));
    expect(calls.single.method, 'getApplicationScreenBrightness');
  });

  testWidgets(
    'disposing during a brightness write restores it after completion',
    (tester) async {
      final write = Completer<void>();
      mockDevice((call) async {
        if (call.method.startsWith('get')) return 0.5;
        if (call.method.startsWith('set')) await write.future;
        return null;
      });
      await _mount(tester);
      await tester.dragFrom(_left, const Offset(0, -150));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 60));
      expect(calls.last.method, 'setApplicationScreenBrightness');
      write.complete();
      await tester.pump();
      expect(calls.last.method, 'resetApplicationScreenBrightness');
    },
  );
}
