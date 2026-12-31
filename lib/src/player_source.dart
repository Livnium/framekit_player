import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

enum _Kind { network, asset, file }

/// One playable rendition of a video. Use distinct [label]s in the quality menu.
@immutable
class PlayerSource {
  /// An HTTP(S) media URL, for example an MP4 or HLS manifest.
  /// The optional [headers] only apply to this video.
  PlayerSource.network(
    Uri url, {
    this.label = 'Auto',
    Map<String, String> headers = const {},
  }) : _kind = _Kind.network,
       _location = url.toString(),
       _headers = Map.unmodifiable(headers),
       _package = null {
    if (!['http', 'https'].contains(url.scheme) || url.host.isEmpty) {
      throw ArgumentError('Expected an absolute HTTP or HTTPS video URL.');
    }
  }

  /// A Flutter asset declared in the host or in [package].
  const PlayerSource.asset(
    String asset, {
    this.label = 'Original',
    String? package,
  }) : assert(asset != ''),
       _location = asset,
       _kind = _Kind.asset,
       _package = package,
       _headers = const {};

  /// A local path, not a file URL. No network lookup is performed.
  /// The web player cannot read device file paths.
  const PlayerSource.file(String path, {this.label = 'Original'})
    : assert(path != ''),
      _location = path,
      _kind = _Kind.file,
      _package = null,
      _headers = const {};

  /// User-facing quality label.
  final String label;
  final _Kind _kind;
  final String _location;
  final String? _package;
  final Map<String, String> _headers;

  /// Builds an uninitialized controller. The caller owns the returned controller.
  VideoPlayerController createController() => switch (_kind) {
    _Kind.network => VideoPlayerController.networkUrl(
      Uri.parse(_location),
      httpHeaders: _headers,
    ),
    _Kind.asset => VideoPlayerController.asset(_location, package: _package),
    _Kind.file =>
      kIsWeb
          ? throw UnsupportedError(
              'Local file playback is unavailable on the web.',
            )
          : VideoPlayerController.file(File(_location)),
  };

  @override
  bool operator ==(Object other) =>
      other is PlayerSource &&
      other._kind == _kind &&
      other._location == _location &&
      other.label == label &&
      other._package == _package &&
      mapEquals(other._headers, _headers);

  @override
  int get hashCode => Object.hash(
    _kind,
    _location,
    label,
    _package,
    Object.hashAllUnordered(
      _headers.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}
