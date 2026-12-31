# Framekit Player

A reusable Flutter video player for network streams, local video files, and bundled assets. The player owns its playback controllers. Your app supplies media and handles authentication, storage and downloads.

## Install

Run this in your Flutter app.

```sh
flutter pub add framekit_player
```

For version 0.1.0, the equivalent entry in `pubspec.yaml` is `framekit_player: ^0.1.0` under `dependencies`. Enable `uses-material-design: true` under `flutter` for the control icons.

## Play a video

```dart
import 'package:flutter/material.dart';
import 'package:framekit_player/framekit_player.dart';

Widget video(Uri stream, Uri hd, Uri englishVtt) {
  return AspectRatio(
    aspectRatio: 16 / 9,
    child: PlayerView(
      source: PlayerSource.network(stream, label: 'Auto'),
      qualities: [PlayerSource.network(hd, label: '720p')],
      subtitles: [SubtitleTrack.network('English', englishVtt)],
      autoPlay: false,
      title: 'My video',
    ),
  );
}
```

Use a playable media URL, such as an MP4 file or a supported streaming manifest. A webpage URL will not work. The initial source is automatically included in the quality menu. Supply alternatives from the same timeline with distinct labels. Switching keeps the position, speed, captions and play/pause state. If a replacement fails to load, the existing player remains available.

Use a `MaterialApp` with a navigator. Give `PlayerView` a bounded area, or constrain one dimension for its 16:9 fallback. Changing the primary source starts a new video. Equivalent source objects are safe to recreate in `build`.

### Offline files and assets

```dart
Widget downloaded(String path) => PlayerView(source: PlayerSource.file(path));

const bundled = PlayerView(
  source: PlayerSource.asset('assets/clip.mp4'),
  subtitles: [SubtitleTrack.asset('English', 'assets/clip.vtt')],
);
```

Use a path the app can read. Declare bundled files under `flutter.assets` in the host app. Local video starts without requesting metadata. Captions load only when selected. For stored WebVTT text, use `SubtitleTrack.inline('English', text)` or provide a loader such as `SubtitleTrack('English', () => file.readAsString())`.

### Optional Vimeo adapter

Pass the authorized data from your application or backend. The adapter reads only `files` from the video response and `data` from the optional text-track response. It prefers the adaptive rendition and falls back to the first valid media link. Missing text tracks are safe. An empty or unusable file list throws a `FormatException`.

```dart
Widget fromVimeo(Map<String, dynamic> video, Map<String, dynamic>? tracks) {
  final media = VimeoPlayback.fromResponse(video, textTracks: tracks);
  return PlayerView(
    source: media.source,
    qualities: media.qualities,
    subtitles: media.subtitles,
  );
}
```

Keep privileged credentials on your server. Pass playable links, refresh expiring URLs in the host, and handle missing access before creating the widget. Both network constructors accept optional `headers` separately. The package never copies video headers to a subtitle URL.

## Controls and behavior

| Input | Action |
| --- | --- |
| Center button | Play, pause or replay |
| Tap outside the buttons | Show or hide controls |
| Double-tap left or right | Skip backward or forward by `seekStep`, 10 seconds by default |
| Drag the timeline | Preview the position, then seek on release |
| Pinch | Scale the video from 0.5× to 2× |
| Swipe vertically on mobile | Change app brightness on the left or system volume on the right |
| Settings | Pick speed from 0.5× to 2×, switch quality or turn captions on and off |
| Fullscreen | Expand within the app. Back restores the inline player |

Set `enableDeviceGestures: false` to disable brightness and volume changes. The player resets its brightness override when removed. Volume is a system setting. The player leaves the chosen volume in place.

Playback starts automatically by default. Set `autoPlay: false` for tap-to-play, especially in browsers. Use `startAt` for a saved position. Controls hide after five seconds while playing. Customize `controlsTimeout` and `accentColor` as needed. Use `onCompleted`, `onError` and `onFullscreenChanged` for host behavior. The package itself leaves screen orientation and system bars to the host.

## Try the example

Clone the [repository](https://github.com/Livnium/framekit_player) and run the following commands from its root with Flutter installed. The example has a silent 24-second animation, two resolutions and an English subtitle track. It works without any account or video service.

```sh
cd example
flutter pub get
flutter run
```

Select **Play**. Open **Settings** to switch from 720p to 360p, change the speed, or select **Subtitles → English**. Use the fullscreen icon to expand the video. The example requests landscape orientation on mobile and releases that request on exit.

### Migrating an existing player

If only your old player imports `volume_controller` 2.x or `screen_brightness` 0.2.x, remove those direct dependencies when you replace that player. Framekit brings compatible versions of both. Keep `video_player` as a direct dependency if other screens still import it. For a saved video, pass the existing file path to `PlayerSource.file`. For streaming, pass the authorized media URL or use the [Vimeo adapter](#optional-vimeo-adapter). A numeric Vimeo ID by itself does not contain a playback URL.

## Media formats

Framekit uses [Flutter's video_player](https://pub.dev/packages/video_player). The example includes MP4 files and WebVTT captions. For other sources, check both the container and the codecs on each target device.

- For adaptive streams, pass an HLS playlist URL (`.m3u8`) to `PlayerSource.network` on [iOS](https://developer.apple.com/streaming/) or [Android](https://developer.android.com/media/media3/exoplayer/supported-formats).
- Android's ExoPlayer also supports DASH manifests (`.mpd`), WebM and Matroska (`.mkv`) with compatible codecs.
- On [web](https://pub.dev/packages/video_player_web), use a format the browser can play directly. Test playback in each browser you support.

## Platform notes

- Tested with Flutter 3.44.0 and Dart 3.12.0. The package declares Flutter 3.38+ and Dart 3.10+. Compatible plugin versions depend on the installed SDK.
- For Android network playback, add `<uses-permission android:name="android.permission.INTERNET" />` inside the manifest. The example already includes it. Use HTTPS for remote media.
- On iOS, allow landscape in the host if it requests landscape fullscreen. The example includes simulator launch files. Physical devices need the host's signing setup.
- Web supports assets and network sources, subject to browser codec, autoplay and cross-origin restrictions. Device file paths, brightness and system-volume gestures are unavailable on web.

## Verify

From the package root run `flutter pub get`, `flutter analyze`, and `flutter test`. From `example/`, run `flutter test` to verify both media assets and the caption file. The package tests use a fake native player and mocked device channels.

## License

[MIT](https://github.com/Livnium/framekit_player/blob/main/LICENSE) · Livnium LLP
