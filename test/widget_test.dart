import 'package:flutter_test/flutter_test.dart';
import 'package:measure_app/angle_math.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;

void main() {
  group('angleAt2D', () {
    test('right angle', () {
      expect(
        angleAt2D(const Offset(10, 0), Offset.zero, const Offset(0, 10)),
        closeTo(90, 1e-9),
      );
    });
    test('45 degrees', () {
      expect(
        angleAt2D(const Offset(10, 0), Offset.zero, const Offset(5, 5)),
        closeTo(45, 1e-9),
      );
    });
    test('straight line', () {
      expect(
        angleAt2D(const Offset(-3, 0), Offset.zero, const Offset(7, 0)),
        closeTo(180, 1e-9),
      );
    });
    test('vertex not at origin and arms of different length', () {
      expect(
        angleAt2D(
          const Offset(110, 100),
          const Offset(100, 100),
          const Offset(100, 50),
        ),
        closeTo(90, 1e-9),
      );
    });
    test('degenerate arm gives 0', () {
      expect(angleAt2D(Offset.zero, Offset.zero, const Offset(1, 1)), 0);
    });
  });

  group('angleAt3D', () {
    test('corner of a cube', () {
      expect(
        angleAt3D(Vector3(1, 0, 0), Vector3.zero(), Vector3(0, 0, 1)),
        closeTo(90, 1e-9),
      );
    });
    test('60 degrees in a tilted plane', () {
      final b = Vector3(1, 2, 3);
      expect(
        angleAt3D(b + Vector3(1, 0, 0), b, b + Vector3(0.5, 0.866025403784, 0)),
        closeTo(60, 1e-6),
      );
    });
  });

  group('Tilt', () {
    test('lying flat reads 0 and is flat', () {
      final t = Tilt(0, 0, 9.81);
      expect(t.isFlat, isTrue);
      expect(t.fromFlat, closeTo(0, 1e-9));
      expect(t.rollFlat, closeTo(0, 1e-9));
      expect(t.pitchFlat, closeTo(0, 1e-9));
    });
    test('upright portrait reads 0 on the edge', () {
      final t = Tilt(0, 9.81, 0);
      expect(t.isFlat, isFalse);
      expect(t.edgeAngle, closeTo(0, 1e-9));
    });
    test('rotated 10 degrees', () {
      final t = Tilt(-9.81 * 0.17364817766, 9.81 * 0.98480775301, 0);
      expect(t.edgeAngle, closeTo(-10, 1e-6));
    });
    test('landscape snaps to the nearest edge', () {
      // Lying on its side, rotated 3 degrees off.
      final t = Tilt(9.81 * 0.99862953475, 9.81 * 0.05233595624, 0);
      expect(t.rotation, closeTo(87, 1e-6));
      expect(t.edgeAngle, closeTo(-3, 1e-6));
    });
    test('tilted 30 degrees from flat', () {
      final t = Tilt(9.81 * 0.5, 0, 9.81 * 0.86602540378);
      expect(t.fromFlat, closeTo(30, 1e-6));
      expect(t.rollFlat, closeTo(30, 1e-6));
    });
  });

  group('formatLength', () {
    test('centimetres under a metre', () {
      expect(formatLength(0.243), '24.3 cm');
      expect(formatLength(0.005), '0.5 cm');
    });
    test('metres from one metre up', () {
      expect(formatLength(1), '1.00 m');
      expect(formatLength(2.345), '2.35 m');
    });
  });
}
