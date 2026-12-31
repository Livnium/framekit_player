import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:framekit_player/framekit_player.dart';

void main() => runApp(const DemoApp());

const _accent = Color(0xFFFF846C);

void _fullscreen(bool active) {
  if (kIsWeb) return;
  unawaited(
    SystemChrome.setPreferredOrientations(
      active
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [],
    ),
  );
  unawaited(
    SystemChrome.setEnabledSystemUIMode(
      active ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    ),
  );
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Framekit Player',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0D0E15),
        colorScheme: const ColorScheme.dark(primary: _accent),
      ),
      home: const Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: _OrbitDemo(),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbitDemo extends StatelessWidget {
  const _OrbitDemo();
  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 920),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.play_circle_fill_rounded, color: _accent, size: 26),
              SizedBox(width: 9),
              Text(
                'Framekit Player',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: const AspectRatio(
              aspectRatio: 16 / 9,
              child: PlayerView(
                source: PlayerSource.asset(
                  'assets/orbit-720.mp4',
                  label: '720p',
                ),
                qualities: [
                  PlayerSource.asset('assets/orbit-360.mp4', label: '360p'),
                ],
                subtitles: [SubtitleTrack.asset('English', 'assets/orbit.vtt')],
                accentColor: _accent,
                autoPlay: false,
                onFullscreenChanged: _fullscreen,
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Orbit',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            '24 seconds  ·  Silent animation  ·  Offline',
            style: TextStyle(color: Color(0xFFB2B2C2), fontSize: 14),
          ),
          const SizedBox(height: 22),
          const Divider(color: Color(0xFF30303D), height: 1),
          const SizedBox(height: 20),
          const _Hint(
            Icons.settings_outlined,
            'Open settings to switch quality, change speed or enable English captions.',
          ),
          const _Hint(
            Icons.touch_app_outlined,
            'Double-tap either side to skip 10 seconds. Pinch to zoom.',
          ),
          if (!kIsWeb)
            const _Hint(
              Icons.swipe_vertical_rounded,
              'Swipe vertically on the left for brightness or on the right for volume.',
            ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFFC5C5D3), size: 19),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: Color(0xFFD3D3DE),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
