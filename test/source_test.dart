import 'package:flutter_test/flutter_test.dart';
import 'package:framekit_player/framekit_player.dart';

void main() {
  test(
    'Vimeo prefers adaptive, ignores broken and duplicate links, and offers captions',
    () {
      final result = VimeoPlayback.fromResponse(
        {
          'files': [
            null,
            {'link': 'bad'},
            {'link': 'https://example.invalid/720.mp4', 'rendition': '720p'},
            {
              'link': 'https://example.invalid/list.m3u8',
              'rendition': 'adaptive',
            },
            {'link': 'https://example.invalid/720.mp4', 'rendition': '720p'},
          ],
        },
        textTracks: {
          'data': [
            {},
            {
              'link': 'https://example.invalid/en.vtt',
              'display_language': 'English',
            },
          ],
        },
      );
      expect(result.source.label, 'Auto');
      expect(result.qualities.single.label, '720p');
      expect(result.subtitles.single.label, 'English');
    },
  );
  test('Vimeo fallback works without captions or an adaptive stream', () {
    final result = VimeoPlayback.fromResponse({
      'files': [
        {'link': 'https://example.invalid/first.mp4', 'quality': 'hd'},
      ],
    });
    expect(result.source.label, 'hd');
    expect(result.qualities, isEmpty);
    expect(result.subtitles, isEmpty);
    expect(() => VimeoPlayback.fromResponse({}), throwsFormatException);
  });
  test('Headers are isolated per source, including equality on rebuild', () {
    final headers = {'X-Video': 'a'};
    final url = Uri.parse('https://example.invalid/video.mp4');
    final source = PlayerSource.network(url, headers: headers);
    headers['X-Video'] = 'b';
    expect(source.createController().httpHeaders['X-Video'], 'a');
    expect(source, PlayerSource.network(url, headers: {'X-Video': 'a'}));
    expect(source, isNot(PlayerSource.network(url, headers: headers)));
    expect(
      () => PlayerSource.network(Uri.parse('file:///tmp/clip.mp4')),
      throwsArgumentError,
    );
  });
}
