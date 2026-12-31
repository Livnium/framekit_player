import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:framekit_player/framekit_player.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'the example bundles both videos and readable English subtitles',
    () async {
      for (final quality in [360, 720]) {
        final data = await rootBundle.load('assets/orbit-$quality.mp4');
        expect(
          String.fromCharCodes(
            data.buffer.asUint8List(data.offsetInBytes + 4, 4),
          ),
          'ftyp',
        );
      }
      final track = await const SubtitleTrack.asset(
        'English',
        'assets/orbit.vtt',
      ).load();
      expect(track.captions, hasLength(5));
    },
  );
}
