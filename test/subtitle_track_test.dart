import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:framekit_player/framekit_player.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _vtt =
    '\uFEFFWEBVTT\r\n\r\n'
    'opening\r\n'
    '00:01.125\t-->  00:03.500 align:start position:10%\r\n'
    'नमस्कार\r\n'
    'Café\r\n\r\n'
    '01:02:03.000 --> 01:02:04.000\r\n'
    'Later';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final url = Uri.https('example.invalid', '/subtitles.vtt');

  test('preserves multiline WebVTT cues, identifiers and timestamps', () async {
    const track = SubtitleTrack.inline('English', _vtt);
    final cues = (await track.load()).captions;
    expect(cues, hasLength(2));
    expect(cues.first.start, const Duration(milliseconds: 1125));
    expect(cues.first.end, const Duration(milliseconds: 3500));
    expect(cues.first.text, 'नमस्कार\nCafé');
    expect(cues.last.start, const Duration(hours: 1, minutes: 2, seconds: 3));
    expect(cues.last.text, 'Later');
  });

  test('loads a registered Flutter asset', () async {
    const asset = 'assets/test-subtitles.vtt';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final path = utf8.decode(
        message!.buffer.asUint8List(
          message.offsetInBytes,
          message.lengthInBytes,
        ),
      );
      expect(path, asset);
      return ByteData.sublistView(utf8.encode(_vtt));
    });
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      rootBundle.evict(asset);
    });
    const track = SubtitleTrack.asset('English', asset);
    expect((await track.load()).captions.first.text, 'नमस्कार\nCafé');
  });

  test('uses the original headers and UTF-8 even without a charset', () async {
    final headers = {'Accept': 'text/vtt'};
    final track = SubtitleTrack.network('English', url, headers: headers);
    headers.clear();
    final file = await http.runWithClient(
      track.load,
      () => MockClient((request) async {
        expect(request.url, url);
        expect(request.headers['Accept'], 'text/vtt');
        return http.Response.bytes(utf8.encode(_vtt), 200);
      }),
    );
    expect(file.captions.first.text, 'नमस्कार\nCafé');
  });

  test('reports an HTTP error even when the error body has cues', () async {
    final track = SubtitleTrack.network('English', url);
    final load = http.runWithClient(
      track.load,
      () =>
          MockClient((_) async => http.Response.bytes(utf8.encode(_vtt), 403)),
    );
    await expectLater(
      load,
      throwsA(
        isA<http.ClientException>().having(
          (error) => error.message,
          'message',
          contains('403'),
        ),
      ),
    );
  });

  test('rejects a response that contains no cues', () async {
    const track = SubtitleTrack.inline('English', '<html>Unavailable</html>');
    await expectLater(track.load(), throwsFormatException);
  });

  test('a custom loader runs lazily and can retry a failure', () async {
    var attempts = 0;
    final track = SubtitleTrack('English', () async {
      if (++attempts == 1) throw StateError('Not ready');
      return _vtt;
    });
    expect(attempts, 0);
    await expectLater(track.load(), throwsStateError);
    expect((await track.load()).captions, hasLength(2));
    expect(attempts, 2);
  });

  test('compares rebuilt tracks by label, source and headers', () {
    final first = SubtitleTrack.network(
      'English',
      url,
      headers: {'Accept': 'text/vtt', 'Accept-Language': 'en'},
    );
    final rebuilt = SubtitleTrack.network(
      'English',
      url,
      headers: {'Accept-Language': 'en', 'Accept': 'text/vtt'},
    );
    expect({first, rebuilt}, hasLength(1));
    expect(first, isNot(SubtitleTrack.network('English', url)));
    expect(
      const SubtitleTrack.asset('English', 'example.vtt'),
      isNot(const SubtitleTrack.inline('English', 'example.vtt')),
    );
  });
}
