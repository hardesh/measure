import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'angle_math.dart';
import 'theme.dart';

/// Camera protractor: tap three points (first arm, corner, second arm) on the
/// live camera image to read the angle between them. Points can be dragged,
/// and the image can be frozen to line things up steadily.
class ProtractorPage extends StatefulWidget {
  const ProtractorPage({super.key});

  @override
  State<ProtractorPage> createState() => _ProtractorPageState();
}

class _ProtractorPageState extends State<ProtractorPage>
    with WidgetsBindingObserver {
  CameraController? _camera;
  String? _cameraError;
  bool _frozen = false;

  /// Points in tap order: arm end A, vertex B, arm end C.
  final List<Offset> _pts = [];
  int? _dragging;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openCamera();
  }

  bool _opening = false;

  bool get _onScreen =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> _openCamera() async {
    if (_opening || _camera != null) return;
    _opening = true;
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _cameraError = 'No camera found.');
        return;
      }
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final ctrl = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await ctrl.initialize();
      // Left the screen while the camera was starting: don't keep it open.
      if (!mounted || !_onScreen) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _camera = ctrl;
        _cameraError = null;
        _frozen = false;
      });
    } on CameraException catch (e) {
      setState(
        () => _cameraError = e.code == 'CameraAccessDenied'
            ? 'Camera access is off. Turn it on in Settings to use the protractor.'
            : 'Camera unavailable (${e.code}).',
      );
    } finally {
      _opening = false;
    }
  }

  // The camera is open only while the app is on screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _openCamera();
    } else {
      final cam = _camera;
      if (cam != null) {
        _camera = null;
        _frozen = false;
        cam.dispose();
        setState(() {});
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _toggleFreeze() async {
    final cam = _camera;
    if (cam == null) return;
    if (_frozen) {
      await cam.resumePreview();
    } else {
      await cam.pausePreview();
    }
    setState(() => _frozen = !_frozen);
  }

  int? _hit(Offset p) {
    for (var i = 0; i < _pts.length; i++) {
      if ((_pts[i] - p).distance < 36) return i;
    }
    return null;
  }

  void _onTapUp(TapUpDetails d) {
    if (_hit(d.localPosition) != null) return;
    setState(() {
      if (_pts.length == 3) _pts.clear();
      _pts.add(d.localPosition);
    });
  }

  String get _hint => switch (_pts.length) {
    0 => 'Tap the end of the first line',
    1 => 'Tap the corner',
    2 => 'Tap the end of the second line',
    _ => 'Drag the points to adjust · tap elsewhere to start over',
  };

  @override
  Widget build(BuildContext context) {
    final angle = _pts.length == 3
        ? angleAt2D(_pts[0], _pts[1], _pts[2])
        : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        _preview(),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: _onTapUp,
          onPanStart: (d) => _dragging = _hit(d.localPosition),
          onPanUpdate: (d) {
            final i = _dragging;
            if (i != null) setState(() => _pts[i] = d.localPosition);
          },
          onPanEnd: (_) => _dragging = null,
          child: CustomPaint(painter: _ProtractorPainter(_pts, angle)),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                const SizedBox(height: 12),
                GlassPill(_hint, icon: Icons.touch_app_rounded),
                const Spacer(),
                if (angle != null)
                  AngleReadout(
                    angle,
                    caption: 'REFLEX  ${(360 - angle).toStringAsFixed(1)}°',
                  ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GlassIconButton(
                      icon: _frozen
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      label: _frozen ? 'Live' : 'Freeze',
                      onPressed: _camera == null ? null : _toggleFreeze,
                    ),
                    const SizedBox(width: 32),
                    GlassIconButton(
                      icon: Icons.refresh_rounded,
                      label: 'Reset',
                      onPressed: _pts.isEmpty
                          ? null
                          : () => setState(_pts.clear),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _preview() {
    final cam = _camera;
    if (cam == null || !cam.value.isInitialized) {
      return ColoredBox(
        color: Palette.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              _cameraError ?? 'Starting camera…',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Palette.textDim),
            ),
          ),
        ),
      );
    }
    // Fill the screen (crop rather than letterbox). previewSize is reported
    // in landscape, so swap it for a portrait layout.
    final size = cam.value.previewSize!;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(cam),
        ),
      ),
    );
  }
}

class _ProtractorPainter extends CustomPainter {
  _ProtractorPainter(this.pts, this.angle);
  final List<Offset> pts;
  final double? angle;

  static const _yellow = Palette.accent;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = _yellow
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final shadow = Paint()
      ..color = Colors.black45
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i + 1 < pts.length; i++) {
      canvas.drawLine(pts[i], pts[i + 1], shadow);
      canvas.drawLine(pts[i], pts[i + 1], line);
    }

    if (pts.length == 3 && angle != null) {
      final b = pts[1];
      final a1 = math.atan2(pts[0].dy - b.dy, pts[0].dx - b.dx);
      final a2 = math.atan2(pts[2].dy - b.dy, pts[2].dx - b.dx);
      var sweep = a2 - a1;
      while (sweep > math.pi) {
        sweep -= 2 * math.pi;
      }
      while (sweep < -math.pi) {
        sweep += 2 * math.pi;
      }
      final r = math.min(
        60.0,
        0.4 * math.min((pts[0] - b).distance, (pts[2] - b).distance),
      );
      final rect = Rect.fromCircle(center: b, radius: r);
      canvas.drawArc(
        rect,
        a1,
        sweep,
        true,
        Paint()..color = _yellow.withValues(alpha: 0.25),
      );
      canvas.drawArc(
        rect,
        a1,
        sweep,
        false,
        Paint()
          ..color = _yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    for (var i = 0; i < pts.length; i++) {
      canvas.drawCircle(pts[i], 12, Paint()..color = Colors.black38);
      canvas.drawCircle(
        pts[i],
        i == 1 ? 9 : 7,
        Paint()..color = i == 1 ? Colors.white : _yellow,
      );
    }
  }

  @override
  bool shouldRepaint(_ProtractorPainter old) => true;
}
