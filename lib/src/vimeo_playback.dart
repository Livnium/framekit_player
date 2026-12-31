import 'player_source.dart';
import 'subtitle_track.dart';

/// Converts already authorized Vimeo file and caption metadata to player inputs.
/// This adapter does not contact Vimeo or require an account token.
class VimeoPlayback {
  VimeoPlayback._(this.source, this.qualities, this.subtitles);

  /// The video should contain a `files` array. Pass the optional text-track
  /// response separately. Prefer an adaptive rendition, then the first
  /// available file. Missing or invalid text tracks never block video playback.
  factory VimeoPlayback.fromResponse(
    Map<String, dynamic> video, {
    Map<String, dynamic>? textTracks,
  }) {
    final sources = <PlayerSource>[];
    final captions = <SubtitleTrack>[];
    final links = <Uri>{};
    var preferred = 0;
    for (final file in _entries(video['files'])) {
      final link = _url(file['link']);
      if (link == null || !links.add(link)) continue;
      final rendition = _string(file['rendition']);
      final adaptive = rendition?.toLowerCase() == 'adaptive';
      if (adaptive) preferred = sources.length;
      final label = adaptive
          ? 'Auto'
          : rendition ??
                _string(file['quality']) ??
                'Source ${sources.length + 1}';
      sources.add(PlayerSource.network(link, label: label));
    }
    if (sources.isEmpty) {
      throw const FormatException(
        'No playable video URL in the Vimeo files list.',
      );
    }
    for (final track in _entries(textTracks?['data'])) {
      final link = _url(track['link']);
      if (link == null) continue;
      final name =
          _string(track['display_language']) ??
          _string(track['language']) ??
          _string(track['name']) ??
          'Track ${captions.length + 1}';
      captions.add(SubtitleTrack.network(name, link));
    }
    final primary = sources.removeAt(preferred);
    return VimeoPlayback._(
      primary,
      List.unmodifiable(sources),
      List.unmodifiable(captions),
    );
  }

  /// Initial stream, preferably adaptive.
  final PlayerSource source;

  /// Alternative renditions of the same video.
  final List<PlayerSource> qualities;

  /// Subtitle files loaded on demand.
  final List<SubtitleTrack> subtitles;

  static Iterable<Map> _entries(Object? value) =>
      value is List ? value.whereType<Map>() : const [];
  static String? _string(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;
  static Uri? _url(Object? value) {
    final url = Uri.tryParse(_string(value) ?? '');
    return url != null &&
            (url.scheme == 'http' || url.scheme == 'https') &&
            url.host.isNotEmpty
        ? url
        : null;
  }
}
