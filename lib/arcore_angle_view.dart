import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3, Vector4;

import 'angle_math.dart';
import 'ar_angle_page.dart';

/// Android AR angle view. The native ARCore view (ArCoreView.kt) shows the
/// camera and reports, every frame, the world point under the crosshair plus
/// the camera matrices. Points, lines and the angle are drawn here in Flutter
/// by projecting the 3D points onto the screen.
class ArCoreAngleView extends StatefulWidget {
  const ArCoreAngleView({super.key});

  @override
  State<ArCoreAngleView> createState() => _ArCoreAngleViewState();
}

class _ArCoreAngleViewState extends State<ArCoreAngleView>
    with WidgetsBindingObserver {
  static const _viewType = 'measure_app/arcore_view';

  MethodChannel? _channel;
  String? _error;
  bool _running = false;

  bool _tracking = false;
  String? _trackingReason;
  Vector3? _aim;
  Matrix4? _viewProj;

  final List<Vector3> _pts = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  // Stop ARCore (camera, tracking, rendering) whenever the app isn't on
  // screen, including behind the lock screen, and restart it on return.
  // The camera permission dialog also makes the app briefly inactive; the
  // native side copes with being started again when it closes.
  bool _paused = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_paused) {
        _paused = false;
        _channel?.invokeMethod('resume');
      }
    } else if (!_paused) {
      _paused = true;
      _channel?.invokeMethod('pause');
    }
  }

  void _onCreated(int id) {
    final ch = MethodChannel('measure_app/arcore_$id');
    ch.setMethodCallHandler(_onNative);
    _channel = ch;
  }

  Future<void> _onNative(MethodCall call) async {
    if (!mounted) return;
    final args = Map<String, Object?>.from(call.arguments as Map);
    switch (call.method) {
      case 'status':
        setState(() {
          _running = args['state'] == 'running';
          _error = args['state'] == 'error' ? args['message'] as String? : null;
        });
      case 'frame':
        final tracking = args['tracking'] as bool;
        Vector3? aim;
        Matrix4? viewProj;
        if (tracking) {
          final a = args['aim'] as List?;
          if (a != null) {
            aim = Vector3(
              (a[0] as num).toDouble(),
              (a[1] as num).toDouble(),
              (a[2] as num).toDouble(),
            );
          }
          // Both arrive column-major, which is what Matrix4.fromList expects.
          final view = Matrix4.fromList(_doubles(args['view']));
          final proj = Matrix4.fromList(_doubles(args['proj']));
          viewProj = proj * view;
        }
        setState(() {
          _running = true;
          _tracking = tracking;
          _trackingReason = args['reason'] as String?;
          _aim = aim;
          if (viewProj != null) _viewProj = viewProj;
        });
    }
  }

  static List<double> _doubles(Object? list) =>
      (list as List).map((e) => (e as num).toDouble()).toList();

  void _add() {
    final p = _aim;
    if (p == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_pts.length == 3) _pts.clear();
      _pts.add(p);
    });
  }

  String? get _status {
    if (!_running) return 'Starting AR…';
    if (_tracking) return null;
    return switch (_trackingReason) {
      'INSUFFICIENT_LIGHT' => 'Too dark. Turn on more light',
      'EXCESSIVE_MOTION' => 'Moving too fast. Slow down',
      'INSUFFICIENT_FEATURES' => 'Point at something with more detail',
      'CAMERA_UNAVAILABLE' => 'Camera unavailable',
      _ => 'Move your phone slowly to start',
    };
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) return ArMessage(error);

    return Stack(
      fit: StackFit.expand,
      children: [
        // GLSurfaceView needs hybrid composition to show up and stay in sync.
        PlatformViewLink(
          viewType: _viewType,
          surfaceFactory: (context, controller) => AndroidViewSurface(
            controller: controller as AndroidViewController,
            gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
            hitTestBehavior: PlatformViewHitTestBehavior.transparent,
          ),
          onCreatePlatformView: (params) {
            return PlatformViewsService.initExpensiveAndroidView(
                id: params.id,
                viewType: _viewType,
                layoutDirection: TextDirection.ltr,
                creationParamsCodec: const StandardMessageCodec(),
                onFocus: () => params.onFocusChanged(true),
              )
              ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
              ..addOnPlatformViewCreatedListener(_onCreated)
              ..create();
          },
        ),
        IgnorePointer(
          child: CustomPaint(
            painter: _OverlayPainter(
              pts: List.of(_pts),
              aim: _aim,
              viewProj: _viewProj,
            ),
          ),
        ),
        ArControls(
          pointCount: _pts.length,
          canAdd: _tracking && _aim != null,
          angle: arAngle(_pts, _aim),
          lengths: arLengths(_pts, _aim),
          onAdd: _add,
          onUndo: () => setState(_pts.removeLast),
          onClear: () => setState(_pts.clear),
          status: _status,
        ),
      ],
    );
  }
}

/// Draws the placed points, the lines between them, a rubber-band line to the
/// crosshair while placing, and the angle arc at the corner.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.pts,
    required this.aim,
    required this.viewProj,
  });

  final List<Vector3> pts;
  final Vector3? aim;
  final Matrix4? viewProj;

  /// World point → screen position, or null if it's behind the camera.
  Offset? _project(Vector3 p, Size size) {
    final m = viewProj;
    if (m == null) return null;
    final clip = m.transform(Vector4(p.x, p.y, p.z, 1));
    if (clip.w <= 0.01) return null;
    final x = clip.x / clip.w, y = clip.y / clip.w;
    return Offset((x + 1) / 2 * size.width, (1 - y) / 2 * size.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final screen = [for (final p in pts) _project(p, size)];
    final line = Paint()
      ..color = arYellow
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final shadow = Paint()
      ..color = Colors.black38
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;

    // Length chips, drawn last so they sit on top of lines and points.
    final labels = <(Offset, String, bool)>[];

    void seg(Offset? a, Offset? b, double metres, {bool live = false}) {
      if (a == null || b == null) return;
      labels.add(((a + b) / 2, formatLength(metres), live));
      canvas.drawLine(a, b, shadow);
      canvas.drawLine(
        a,
        b,
        live
            ? (Paint.from(line)..color = arYellow.withValues(alpha: 0.6))
            : line,
      );
    }

    for (var i = 0; i + 1 < screen.length; i++) {
      seg(screen[i], screen[i + 1], pts[i].distanceTo(pts[i + 1]));
    }
    // While placing, connect the last point to the crosshair.
    if (pts.isNotEmpty && pts.length < 3 && aim != null) {
      seg(
        screen.last,
        size.center(Offset.zero),
        pts.last.distanceTo(aim!),
        live: true,
      );
    }

    // Arc at the corner, drawn on screen between the two projected arms.
    if (screen.length >= 2 && screen[1] != null) {
      final b = screen[1]!;
      final a = screen[0];
      final c = screen.length == 3
          ? screen[2]
          : (aim != null ? size.center(Offset.zero) : null);
      if (a != null && c != null) {
        final a1 = math.atan2(a.dy - b.dy, a.dx - b.dx);
        final a2 = math.atan2(c.dy - b.dy, c.dx - b.dx);
        var sweep = a2 - a1;
        while (sweep > math.pi) {
          sweep -= 2 * math.pi;
        }
        while (sweep < -math.pi) {
          sweep += 2 * math.pi;
        }
        final r = math.min(
          50.0,
          0.4 * math.min((a - b).distance, (c - b).distance),
        );
        if (r > 4) {
          final rect = Rect.fromCircle(center: b, radius: r);
          canvas.drawArc(
            rect,
            a1,
            sweep,
            true,
            Paint()..color = arYellow.withValues(alpha: 0.25),
          );
        }
      }
      if (pts.length == 3) {
        final deg = angleAt3D(pts[0], pts[1], pts[2]);
        final tp = TextPainter(
          text: TextSpan(
            text: '${deg.toStringAsFixed(1)}°',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(blurRadius: 6)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, b + Offset(-tp.width / 2, -tp.height - 18));
      }
    }

    for (var i = 0; i < screen.length; i++) {
      final s = screen[i];
      if (s == null) continue;
      canvas.drawCircle(s, 11, Paint()..color = Colors.black38);
      canvas.drawCircle(
        s,
        i == 1 ? 8 : 6,
        Paint()..color = i == 1 ? Colors.white : arYellow,
      );
    }

    for (final (at, text, live) in labels) {
      _chip(canvas, at, text, live);
    }
  }

  void _chip(Canvas canvas, Offset at, String text, bool live) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: live ? Colors.white70 : Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: tp.width + 20, height: tp.height + 10),
      const Radius.circular(999),
    );
    canvas.drawRRect(box, Paint()..color = const Color(0xCC141418));
    canvas.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = live ? Colors.white24 : arYellow.withValues(alpha: 0.6),
    );
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_OverlayPainter old) => true;
}
