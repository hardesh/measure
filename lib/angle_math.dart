import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:vector_math/vector_math_64.dart' show Vector3;

double radToDeg(double r) => r * 180 / math.pi;

/// Angle in degrees (0–180) at [vertex] between the arms to [a] and [c].
double angleAt2D(Offset a, Offset vertex, Offset c) {
  final u = a - vertex;
  final v = c - vertex;
  if (u.distance == 0 || v.distance == 0) return 0;
  final cos = (u.dx * v.dx + u.dy * v.dy) / (u.distance * v.distance);
  return radToDeg(math.acos(cos.clamp(-1.0, 1.0)));
}

/// Angle in degrees (0–180) at [vertex] between the arms to [a] and [c], in 3D.
double angleAt3D(Vector3 a, Vector3 vertex, Vector3 c) {
  final u = a - vertex;
  final v = c - vertex;
  if (u.length == 0 || v.length == 0) return 0;
  return radToDeg(u.angleTo(v));
}

/// Readings derived from a gravity vector in device coordinates
/// (Android convention: phone upright in portrait gives y ≈ +g).
class Tilt {
  Tilt(this.x, this.y, this.z);

  final double x, y, z;

  double get _g => math.sqrt(x * x + y * y + z * z);

  /// How far the screen is tilted away from lying flat, 0–90°.
  double get fromFlat {
    final g = _g;
    if (g == 0) return 0;
    return radToDeg(math.acos((z.abs() / g).clamp(0.0, 1.0)));
  }

  /// True when the phone is lying more or less flat (screen up or down).
  bool get isFlat => fromFlat < 45;

  /// Rotation of the phone in the screen plane, -180–180°. 0 = upright portrait.
  double get rotation => radToDeg(math.atan2(x, y));

  /// Rotation measured from the nearest edge being level (horizontal or
  /// vertical), -45–45°. This is what you read when you hold a phone edge
  /// against a surface.
  double get edgeAngle {
    final r = rotation;
    return r - 90 * (r / 90).roundToDouble();
  }

  /// Tilt along the phone's left/right axis and top/bottom axis when flat,
  /// in degrees. Used to place the bubble.
  double get rollFlat => radToDeg(math.atan2(x, z.abs()));
  double get pitchFlat => radToDeg(math.atan2(y, z.abs()));
}

/// A distance in metres as people read it: centimetres under a metre,
/// metres above.
String formatLength(double metres) {
  if (metres < 1) return '${(metres * 100).toStringAsFixed(1)} cm';
  return '${metres.toStringAsFixed(2)} m';
}
