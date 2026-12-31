import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

enum _Source { inline, asset, network, custom }

/// A WebVTT track loaded on demand. Constructing a track performs no I/O.
@immutable
final class SubtitleTrack {
  /// Calls [loader] each time this track is loaded, including on retries.
  const SubtitleTrack(String label, Future<String> Function() loader)
    : this._(label, _Source.custom, loader);

  /// Uses the supplied WebVTT text directly.
  const SubtitleTrack.inline(String label, String webVtt)
    : this._(label, _Source.inline, webVtt);

  /// Loads a UTF-8 file from the application's Flutter asset bundle.
  const SubtitleTrack.asset(String label, String asset)
    : this._(label, _Source.asset, asset);

  /// Fetches a UTF-8 WebVTT file with a snapshot of [headers].
  SubtitleTrack.network(
    String label,
    Uri url, {
    Map<String, String> headers = const {},
  }) : this._(label, _Source.network, url, Map.unmodifiable(headers));

  const SubtitleTrack._(
    this.label,
    this._kind,
    this._source, [
    this._headers = const {},
  ]);

  /// The name presented in the subtitle picker.
  final String label;
  final _Source _kind;
  final Object _source;
  final Map<String, String> _headers;

  /// Loads and parses the cues. Throws [FormatException] for an unreadable
  /// track or a file without cues. Source errors propagate to the caller.
  Future<ClosedCaptionFile> load() async {
    final text = switch (_kind) {
      _Source.inline => _source as String,
      _Source.asset => await rootBundle.loadString(_source as String),
      _Source.network => await _download(_source as Uri),
      _Source.custom => await (_source as Future<String> Function())(),
    };
    // video_player expects exactly one space on either side of the arrow.
    final normalized = text
        .trimLeft()
        .replaceAll(RegExp(r'[ \t]+-->[ \t]+'), ' --> ')
        .replaceAll('\t', ' ');
    final file = WebVTTCaptionFile(normalized);
    if (file.captions.isEmpty) {
      throw const FormatException('No WebVTT cues found.');
    }
    return file;
  }

  Future<String> _download(Uri url) async {
    final client = http.Client();
    try {
      final response = await client
          .get(url, headers: _headers)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw http.ClientException(
          'Subtitle request failed (HTTP ${response.statusCode}).',
        );
      }
      // A missing HTTP charset can make Response.body default to Latin-1.
      return utf8.decode(response.bodyBytes);
    } finally {
      client.close();
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SubtitleTrack &&
          label == other.label &&
          _kind == other._kind &&
          _source == other._source &&
          mapEquals(_headers, other._headers);

  @override
  int get hashCode => Object.hash(
    label,
    _kind,
    _source,
    Object.hashAllUnordered(
      _headers.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}
