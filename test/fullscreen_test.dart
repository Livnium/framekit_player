import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:framekit_player/framekit_player.dart';
import 'fake_video_platform.dart';

void main() {
  testWidgets('Fullscreen and Back keep the same active video and position', (
    tester,
  ) async {
    final fake = FakeVideoPlatform.install();
    final changes = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              height: 202,
              child: PlayerView(
                source: const PlayerSource.asset('video.mp4'),
                onFullscreenChanged: changes.add,
                startAt: const Duration(seconds: 7),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final surface = find.byKey(const ValueKey('surface-1'));
    expect(tester.getSize(surface).width, lessThanOrEqualTo(360));
    await tester.tap(find.byTooltip('Fullscreen'));
    await tester.pumpAndSettle();
    expect(tester.getSize(surface).width, greaterThan(360));
    expect(fake.sources, hasLength(1));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.getSize(surface).width, lessThanOrEqualTo(360));
    expect(changes, [true, false]);
    expect(fake.positions[1], const Duration(seconds: 7));
    expect(fake.playing, {1});
    await tester.pumpWidget(const SizedBox.shrink());
    expect(fake.disposed, [1]);
  });
  testWidgets('Hidden controls pass a double tap to the video', (tester) async {
    final fake = FakeVideoPlatform.install();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlayerView(source: PlayerSource.asset('clip.mp4')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tapAt(const Offset(600, 280));
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(fake.positions[1], const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
