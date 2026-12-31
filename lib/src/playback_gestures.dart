import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';

/// The gesture surface below the player's buttons and subtitles.
class PlaybackGestures extends StatefulWidget {
  const PlaybackGestures({
    super.key,
    required this.child,
    required this.onTap,
    required this.onSeek,
    required this.enableDeviceGestures,
    required this.accentColor,
    required this.seekStep,
  });

  final Widget child;
  final VoidCallback onTap;
  final ValueChanged<Duration> onSeek;
  final bool enableDeviceGestures;
  final Color accentColor;
  final Duration seekStep;

  @override
  State<PlaybackGestures> createState() => _PlaybackGesturesState();
}

class _DeviceDrag {
  _DeviceDrag(this.brightness);

  final bool brightness;
  double? initial;
  double? last;
  double delta = 0;
  bool failed = false;
}

class _PlaybackGesturesState extends State<PlaybackGestures> {
  double _scale = 1;
  double _initialScale = 1;
  bool _forward = false;
  Offset? _origin;
  _DeviceDrag? _drag;
  _DeviceDrag? _pending;
  bool _writing = false;
  bool _brightnessChanged = false;
  Timer? _hideTimer;
  ({IconData icon, String label, double x})? _feedback;

  bool get _canAdjustDevice =>
      widget.enableDeviceGestures &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void _show(IconData icon, String label, {double x = 0}) {
    _hideTimer?.cancel();
    setState(() => _feedback = (icon: icon, label: label, x: x));
    _hideTimer = Timer(const Duration(milliseconds: 800), () {
      setState(() => _feedback = null);
    });
  }

  void _seek() {
    final step = widget.seekStep;
    final seconds = step.inMicroseconds / Duration.microsecondsPerSecond;
    final label = seconds == step.inSeconds ? '${step.inSeconds}' : '$seconds';
    _show(
      _forward ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
      '${_forward ? '+' : '−'}$label s',
      x: _forward ? 0.55 : -0.55,
    );
    widget.onSeek(_forward ? step : -step);
  }

  void _update(ScaleUpdateDetails details) {
    if (details.pointerCount >= 2) {
      // Lifting one finger after a pinch must never start a device drag.
      _origin = null;
      _scale = (_initialScale * details.scale).clamp(0.5, 2.0);
      _show(Icons.zoom_in_rounded, '${(_scale * 100).round()}%');
      return;
    }
    final origin = _origin;
    if (origin == null || !_canAdjustDevice) return;
    final movement = details.localFocalPoint - origin;
    if (_drag == null && movement.dx.abs() >= movement.dy.abs()) {
      _origin = null;
      return;
    }
    final size = context.size!;
    final drag = _drag ??= _DeviceDrag(origin.dx < size.width / 2);
    if (drag.failed) return;
    drag.delta = -movement.dy / size.height;
    _pending = drag;
    if (!_writing) unawaited(_applyChanges());
  }

  // Read once per drag. Coalesce moves while a platform call is in flight.
  Future<void> _applyChanges() async {
    _writing = true;
    try {
      while (mounted && _pending != null && _canAdjustDevice) {
        final drag = _pending!;
        _pending = null;
        if (drag.failed) continue;
        final brightness = drag.brightness;
        final icon = brightness ? Icons.brightness_6 : Icons.volume_up_rounded;
        try {
          final initial = drag.initial ??= await (brightness
              ? ScreenBrightness.instance.application
              : VolumeController.instance.getVolume());
          if (!mounted || !_canAdjustDevice || _drag != drag) continue;
          final value = (initial + drag.delta).clamp(0.0, 1.0);
          if (value == (drag.last ?? initial)) continue;
          if (brightness) {
            await ScreenBrightness.instance.setApplicationScreenBrightness(
              value,
            );
            _brightnessChanged = true;
          } else {
            await VolumeController.instance.setVolume(value);
          }
          drag.last = value;
          if (mounted && _drag == drag) {
            _show(
              icon,
              '${(value * 100).round()}%',
              x: brightness ? -0.55 : 0.55,
            );
          }
        } catch (_) {
          drag.failed = true;
          if (mounted && _drag == drag) _show(icon, 'Unavailable');
        }
      }
    } finally {
      _writing = false;
      if (!mounted) await _resetBrightness();
    }
  }

  Future<void> _resetBrightness() async {
    if (!_brightnessChanged) return;
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {
      // The native view may have already detached.
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    // A pending write must finish before resetting the screen.
    if (!_writing) unawaited(_resetBrightness());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        _origin = event.localPosition;
        _drag = null;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onTap: widget.onTap,
        onDoubleTapDown: (details) {
          _forward = details.localPosition.dx >= context.size!.width / 2;
        },
        onDoubleTap: _seek,
        onScaleStart: (_) => _initialScale = _scale,
        onScaleUpdate: _update,
        onScaleEnd: (_) => _origin = null,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Transform.scale(scale: _scale, child: widget.child),
              if (_feedback case final feedback?)
                IgnorePointer(
                  child: Align(
                    alignment: Alignment(feedback.x, 0),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: DecoratedBox(
                        decoration: const ShapeDecoration(
                          shape: StadiumBorder(),
                          color: Colors.black87,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                feedback.icon,
                                color: widget.accentColor,
                                size: 20,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                feedback.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
