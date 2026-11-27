import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'angle_math.dart';
import 'theme.dart';

/// Spirit level: lay the phone flat for a bubble, or hold an edge against a
/// surface to read its angle. Tap the screen to zero against the current
/// position (tap again to clear).
class LevelPage extends StatefulWidget {
  const LevelPage({super.key});

  @override
  State<LevelPage> createState() => _LevelPageState();
}

class _LevelPageState extends State<LevelPage> with WidgetsBindingObserver {
  StreamSubscription<AccelerometerEvent>? _sub;
  double _x = 0, _y = 9.81, _z = 0;
  bool _hasData = false;
  String? _error;

  // Reference reading set by tapping, so you can compare against a surface
  // that isn't level.
  double? _zeroEdge, _zeroRoll, _zeroPitch;
  bool _wasLevel = false;

  /// What the screen last showed, rounded to what the eye can see. A new
  /// reading only redraws the screen when this changes, so a phone lying
  /// still costs almost nothing.
  Object? _shownKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  void _listen() {
    if (_sub != null || _error != null) return;
    // 30 readings a second is smooth enough for a level and half the work
    // of the 60 a second the screen could take.
    _sub = accelerometerEventStream(samplingPeriod: _samplePeriod).listen(
      _onSample,
      onError: (_) {
        setState(() => _error = 'No motion sensor on this device.');
      },
      cancelOnError: true,
    );
  }

  // The sensor runs only while the app is on screen. Otherwise every reading
  // would redraw the screen in the background and drain the battery.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _listen();
    } else {
      _sub?.cancel();
      _sub = null;
    }
  }

  static const _samplePeriod = Duration(milliseconds: 33);

  void _onSample(AccelerometerEvent e) {
    // Low-pass filter so the reading doesn't jitter (about a 0.1 s lag).
    const k = 0.28;
    final first = !_hasData;
    if (first) {
      _x = e.x;
      _y = e.y;
      _z = e.z;
      _hasData = true;
    } else {
      _x += (e.x - _x) * k;
      _y += (e.y - _y) * k;
      _z += (e.z - _z) * k;
    }
    final key = _displayKey(Tilt(_x, _y, _z));
    if (first || key != _shownKey) {
      _shownKey = key;
      setState(() {});
    }
  }

  /// Everything the screen draws, at 0.1° resolution.
  Object _displayKey(Tilt t) {
    int q(double deg) => (deg * 10).round();
    return t.isFlat
        ? (true, q(t.rollFlat), q(t.pitchFlat), q(t.fromFlat))
        : (false, q(t.rotation), 0, 0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  void _toggleZero(Tilt t) {
    setState(() {
      if (_zeroEdge != null || _zeroRoll != null) {
        _zeroEdge = _zeroRoll = _zeroPitch = null;
      } else if (t.isFlat) {
        _zeroRoll = t.rollFlat;
        _zeroPitch = t.pitchFlat;
      } else {
        _zeroEdge = t.edgeAngle;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(child: Text(_error!));
    }
    if (!_hasData) {
      return const Center(child: Text('Waiting for motion sensor…'));
    }
    final t = Tilt(_x, _y, _z);
    final flat = t.isFlat;

    final double shown;
    final double roll, pitch;
    if (flat) {
      roll = t.rollFlat - (_zeroRoll ?? 0);
      pitch = t.pitchFlat - (_zeroPitch ?? 0);
      shown = math.sqrt(roll * roll + pitch * pitch);
    } else {
      roll = pitch = 0;
      shown = t.edgeAngle - (_zeroEdge ?? 0);
    }
    final level = shown.abs() < 0.5;
    if (level && !_wasLevel) HapticFeedback.mediumImpact();
    _wasLevel = level;

    final zeroed = _zeroEdge != null || _zeroRoll != null;
    final bg = level ? Palette.level : Palette.bg;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _toggleZero(Tilt(_x, _y, _z));
        _shownKey = null;
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        color: bg,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: flat
                      ? CustomPaint(painter: _BubblePainter(roll, pitch, level))
                      : CustomPaint(
                          painter: _HorizonPainter(t.rotation, level),
                        ),
                ),
              ),
              Center(
                child: Transform.rotate(
                  // Keep the number upright however the phone is held.
                  angle: flat ? 0 : _nearestRightAngle(t.rotation),
                  child: AngleReadout(
                    shown.abs(),
                    decimals: 0,
                    size: 120,
                    showDegree: false,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 12,
                child: Center(
                  child: GlassPill(
                    flat
                        ? '${t.fromFlat.toStringAsFixed(1)}° from flat'
                        : '${shown.toStringAsFixed(1)}° exact',
                    blur: false,
                    icon: zeroed
                        ? Icons.push_pin_rounded
                        : flat
                        ? Icons.layers_rounded
                        : Icons.straighten_rounded,
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: 20,
                child: Text(
                  zeroed
                      ? 'Measuring from your reference · tap to clear'
                      : flat
                      ? 'Lay on a surface · tap to set reference'
                      : 'Hold an edge against a surface · tap to set reference',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: level ? Palette.onAccent : Palette.textDim,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _nearestRightAngle(double rotationDeg) =>
      (rotationDeg / 90).roundToDouble() * 90 * math.pi / 180;
}

/// Two half-planes split by a line that stays level with the ground.
class _HorizonPainter extends CustomPainter {
  _HorizonPainter(this.rotationDeg, this.level);
  final double rotationDeg;
  final bool level;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotationDeg * math.pi / 180);
    final r = size.longestSide * 2;
    canvas.drawRect(
      Rect.fromLTRB(-r, 0, r, r),
      Paint()..color = level ? const Color(0x33000000) : Palette.surfaceHigh,
    );
    canvas.drawLine(
      Offset(-r, 0),
      Offset(r, 0),
      Paint()
        ..color = level ? Colors.white : Palette.accent
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HorizonPainter old) =>
      old.rotationDeg != rotationDeg || old.level != level;
}

/// A bubble that drifts toward the high side, with a fixed target ring.
class _BubblePainter extends CustomPainter {
  _BubblePainter(this.rollDeg, this.pitchDeg, this.level);
  final double rollDeg, pitchDeg;
  final bool level;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final radius = size.shortestSide * 0.18;
    final travel = size.shortestSide * 0.4;
    // Full travel at 20° of tilt; the bubble floats to the high side.
    final dx = (rollDeg / 20).clamp(-1.0, 1.0) * travel;
    final dy = (-pitchDeg / 20).clamp(-1.0, 1.0) * travel;

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = level ? Colors.white : Palette.accent;
    canvas.drawCircle(c, radius, ring);
    canvas.drawLine(
      c - Offset(travel, 0),
      c + Offset(travel, 0),
      Paint()
        ..color = Palette.stroke
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      c - Offset(0, travel),
      c + Offset(0, travel),
      Paint()
        ..color = Palette.stroke
        ..strokeWidth = 1,
    );

    canvas.drawCircle(
      c + Offset(dx, dy),
      radius,
      Paint()
        ..color = (level ? Colors.white : Palette.accent).withValues(
          alpha: 0.35,
        ),
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.rollDeg != rollDeg || old.pitchDeg != pitchDeg || old.level != level;
}
