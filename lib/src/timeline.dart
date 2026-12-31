import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class PlayerTimeline extends StatefulWidget {
  const PlayerTimeline({
    super.key,
    required this.player,
    required this.onSeek,
    required this.onScrubbing,
    required this.accent,
    required this.fullscreen,
    required this.onFullscreen,
  });
  final VideoPlayerController player;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool> onScrubbing;
  final Color accent;
  final bool fullscreen;
  final VoidCallback onFullscreen;

  @override
  State<PlayerTimeline> createState() => _PlayerTimelineState();
}

class _PlayerTimelineState extends State<PlayerTimeline> {
  double? _drag;

  String _time(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final hours = d.inHours == 0 ? '' : '${d.inHours}:';
    return '$hours${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: widget.player,
        builder: (context, value, child) {
          final max = value.duration.inMilliseconds.toDouble();
          final position = (_drag ?? value.position.inMilliseconds.toDouble())
              .clamp(0.0, max);
          final elapsed = Duration(milliseconds: position.round());
          return SizedBox(
            height: 51,
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 4, bottom: 3),
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                child: Row(
                  children: [
                    Text(_time(elapsed)),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 5,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 14,
                          ),
                        ),
                        child: Slider(
                          activeColor: widget.accent,
                          inactiveColor: Colors.white30,
                          value: position,
                          max: max,
                          semanticFormatterCallback: (v) =>
                              _time(Duration(milliseconds: v.round())),
                          onChangeStart: (_) => widget.onScrubbing(true),
                          onChanged: max <= 0
                              ? null
                              : (v) => setState(() => _drag = v),
                          onChangeEnd: (v) {
                            setState(() => _drag = null);
                            widget.onSeek(Duration(milliseconds: v.round()));
                            widget.onScrubbing(false);
                          },
                        ),
                      ),
                    ),
                    Text(_time(value.duration)),
                    IconButton(
                      tooltip: widget.fullscreen
                          ? 'Exit fullscreen'
                          : 'Fullscreen',
                      icon: Icon(
                        widget.fullscreen
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                      onPressed: widget.onFullscreen,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}
