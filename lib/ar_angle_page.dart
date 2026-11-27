import 'dart:async';
import 'dart:io' show Platform;

import 'package:arkit_plugin/arkit_plugin.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;

import 'angle_math.dart';
import 'arcore_angle_view.dart';
import 'theme.dart';

const arYellow = Palette.accent;

/// AR angle: aim the crosshair at real-world points and add three of them
/// (first arm, corner, second arm). The angle is measured in 3D, so it is
/// correct even when you're not looking at the corner head-on.
///
/// Uses ARKit on iPhone/iPad and ARCore on Android.
class ArAnglePage extends StatelessWidget {
  const ArAnglePage({super.key});

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return const ArMessage('AR angle measuring needs a phone.');
    }
    if (Platform.isAndroid) return const ArCoreAngleView();
    if (!Platform.isIOS) {
      return const ArMessage('AR angle measuring needs a phone.');
    }
    return FutureBuilder<bool>(
      future: ARKitPlugin.checkConfiguration(
        ARKitConfiguration.worldTracking,
      ).catchError((_) => false),
      builder: (context, snap) {
        if (!snap.hasData) return const ArMessage('Starting AR…');
        if (!snap.data!) {
          return const ArMessage(
            'This device doesn\'t support AR world tracking.\n'
            'The iOS Simulator can\'t run AR either. Use a real iPhone.',
          );
        }
        return const _ArKitAngleView();
      },
    );
  }
}

/// The angle to show for the points placed so far: the final angle once there
/// are three, or a live preview to the crosshair while placing the third.
double? arAngle(List<Vector3> pts, Vector3? aim) {
  if (pts.length == 3) return angleAt3D(pts[0], pts[1], pts[2]);
  if (pts.length == 2 && aim != null) return angleAt3D(pts[0], pts[1], aim);
  return null;
}

/// Lengths of the placed lines, plus the live line to the crosshair while
/// placing. Each entry is (metres, isLive).
List<(double, bool)> arLengths(List<Vector3> pts, Vector3? aim) => [
  for (var i = 0; i + 1 < pts.length; i++)
    (pts[i].distanceTo(pts[i + 1]), false),
  if (pts.isNotEmpty && pts.length < 3 && aim != null)
    (pts.last.distanceTo(aim), true),
];

/// Crosshair, hint, angle readout and buttons shared by the ARKit and ARCore
/// views.
class ArControls extends StatelessWidget {
  const ArControls({
    super.key,
    required this.pointCount,
    required this.canAdd,
    required this.angle,
    this.lengths = const [],
    required this.onAdd,
    required this.onUndo,
    required this.onClear,
    this.status,
  });

  final int pointCount;
  final bool canAdd;
  final double? angle;

  /// From [arLengths].
  final List<(double, bool)> lengths;
  final VoidCallback onAdd, onUndo, onClear;

  /// Overrides the step hint, e.g. while tracking is being established.
  final String? status;

  @override
  Widget build(BuildContext context) {
    final hint =
        status ??
        (!canAdd
            ? 'Move your phone slowly to find a surface'
            : switch (pointCount) {
                0 => 'Aim at the end of the first line, then tap +',
                1 => 'Aim at the corner, then tap +',
                2 => 'Aim at the end of the second line, then tap +',
                _ => 'Tap + to start a new angle',
              });
    final a = angle;

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: Center(child: _Reticle(active: canAdd)),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                const SizedBox(height: 12),
                GlassPill(hint, icon: Icons.center_focus_strong_rounded),
                const Spacer(),
                if (a != null) AngleReadout(a, dim: pointCount < 3),
                if (lengths.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  GlassPill(
                    lengths.map((l) => formatLength(l.$1)).join('   ·   '),
                    icon: Icons.straighten_rounded,
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    GlassIconButton(
                      icon: Icons.undo_rounded,
                      label: 'Undo',
                      onPressed: pointCount == 0 ? null : onUndo,
                    ),
                    ShutterButton(onPressed: canAdd ? onAdd : null),
                    GlassIconButton(
                      icon: Icons.refresh_rounded,
                      label: 'Reset',
                      onPressed: pointCount == 0 ? null : onClear,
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
}

/// Centre crosshair: a ring with a dot that turns accent-coloured when there
/// is a surface to place a point on.
class _Reticle extends StatelessWidget {
  const _Reticle({required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? arYellow : Colors.white54;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: active ? 44 : 56,
      height: active ? 44 : 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
      ),
      child: Center(
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
      ),
    );
  }
}

class ArMessage extends StatelessWidget {
  const ArMessage(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Palette.textDim, fontSize: 16),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// iPhone / iPad: ARKit draws the points and lines in the 3D scene.

class _ArKitAngleView extends StatefulWidget {
  const _ArKitAngleView();

  @override
  State<_ArKitAngleView> createState() => _ArKitAngleViewState();
}

class _ArKitAngleViewState extends State<_ArKitAngleView>
    with WidgetsBindingObserver {
  ARKitController? _ar;
  Timer? _aimTimer;

  final List<Vector3> _pts = [];

  /// Scene nodes added for each point, so undo can remove exactly those.
  final List<List<String>> _nodesPerPoint = [];

  /// Where the crosshair currently lands in the world, if anywhere.
  Vector3? _aim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  // iOS pauses the AR camera itself in the background; this stops our own
  // polling too.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_ar != null) _startAiming();
    } else {
      _aimTimer?.cancel();
      _aimTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _aimTimer?.cancel();
    _ar?.dispose();
    super.dispose();
  }

  void _onCreated(ARKitController c) {
    _ar = c;
    c.addCoachingOverlay(CoachingOverlayGoal.anyPlane);
    _startAiming();
  }

  /// Probe what's under the crosshair a few times a second, so the button
  /// and the live angle preview know whether there's a surface to snap to.
  void _startAiming() {
    _aimTimer?.cancel();
    _aimTimer = Timer.periodic(const Duration(milliseconds: 150), (_) async {
      final p = await _hitCenter();
      if (mounted) setState(() => _aim = p);
    });
  }

  Future<Vector3?> _hitCenter() async {
    final c = _ar;
    if (c == null) return null;
    final List<ARKitTestResult> hits;
    try {
      hits = await c.performHitTest(x: 0.5, y: 0.5);
    } catch (_) {
      return null;
    }
    if (hits.isEmpty) return null;
    // Prefer real detected planes, then estimated planes, then raw feature
    // points.
    const order = [
      ARKitHitTestResultType.existingPlaneUsingExtent,
      ARKitHitTestResultType.existingPlaneUsingGeometry,
      ARKitHitTestResultType.estimatedVerticalPlane,
      ARKitHitTestResultType.estimatedHorizontalPlane,
      ARKitHitTestResultType.existingPlane,
      ARKitHitTestResultType.featurePoint,
    ];
    int rank(ARKitHitTestResultType t) {
      final i = order.indexOf(t);
      return i < 0 ? order.length : i;
    }

    hits.sort((a, b) => rank(a.type).compareTo(rank(b.type)));
    final t = hits.first.worldTransform.getColumn(3);
    return Vector3(t.x, t.y, t.z);
  }

  ARKitMaterial _flat(Color c) => ARKitMaterial(
    lightingModelName: ARKitLightingModel.constant,
    diffuse: ARKitMaterialProperty.color(c),
  );

  Future<void> _addPoint() async {
    final c = _ar;
    final p = _aim ?? await _hitCenter();
    if (c == null || p == null) return;
    if (_pts.length == 3) _clear();

    final isVertex = _pts.length == 1;
    final nodes = <String>[];
    _nodesPerPoint.add(nodes);
    void addNode(ARKitNode n) {
      c.add(n);
      nodes.add(n.name);
    }

    addNode(
      ARKitNode(
        geometry: ARKitSphere(
          radius: isVertex ? 0.008 : 0.006,
          materials: [_flat(isVertex ? Colors.white : arYellow)],
        ),
        position: p,
      ),
    );
    if (_pts.isNotEmpty) {
      final from = _pts.last;
      addNode(
        ARKitNode(
          geometry: ARKitLine(
            fromVector: from,
            toVector: p,
            materials: [_flat(arYellow)],
          ),
        ),
      );
      // Length label floating just above the middle of the line.
      addNode(
        ARKitNode(
          geometry: ARKitText(
            text: formatLength(from.distanceTo(p)),
            extrusionDepth: 1,
            materials: [_flat(Colors.white)],
          ),
          position: (from + p) / 2 + Vector3(0, 0.01, 0),
          scale: Vector3.all(0.0015),
        ),
      );
    }
    setState(() => _pts.add(p));

    if (_pts.length == 3) {
      final deg = angleAt3D(_pts[0], _pts[1], _pts[2]);
      addNode(
        ARKitNode(
          geometry: ARKitText(
            text: '${deg.toStringAsFixed(1)}°',
            extrusionDepth: 1,
            materials: [_flat(Colors.white)],
          ),
          position: _pts[1] + Vector3(0, 0.02, 0),
          scale: Vector3.all(0.002),
        ),
      );
    }
  }

  void _clear() {
    for (final n in _nodesPerPoint.expand((g) => g)) {
      _ar?.remove(n);
    }
    _nodesPerPoint.clear();
    setState(_pts.clear);
  }

  void _undo() {
    if (_pts.isEmpty) return;
    for (final n in _nodesPerPoint.removeLast()) {
      _ar?.remove(n);
    }
    setState(_pts.removeLast);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ARKitSceneView(
          onARKitViewCreated: _onCreated,
          planeDetection: ARPlaneDetection.horizontalAndVertical,
        ),
        ArControls(
          pointCount: _pts.length,
          canAdd: _aim != null,
          angle: arAngle(_pts, _aim),
          lengths: arLengths(_pts, _aim),
          onAdd: _addPoint,
          onUndo: _undo,
          onClear: _clear,
        ),
      ],
    );
  }
}
