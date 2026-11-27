// Renders the app icon PNGs into assets/icon/. Run with:
//   flutter test tool/render_icon_test.dart
// then: dart run flutter_launcher_icons
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:measure_app/theme.dart';

const _size = 1024.0;

/// Draws the angle glyph: a white base arm, an accent arm at 50°, the swept
/// arc with protractor ticks, and the corner dot. [scale] shrinks it around
/// the centre (Android adaptive icons crop the outer third).
void _glyph(Canvas canvas, {double scale = 1}) {
  canvas.save();
  canvas.translate(_size / 2, _size / 2);
  canvas.scale(scale);
  canvas.translate(-_size / 2, -_size / 2);
  // Centre the glyph's bounding box in the square.
  canvas.translate(-18, -14);

  const vertex = Offset(300, 700);
  const sweepDeg = 50.0;
  final sweep = sweepDeg * math.pi / 180;
  const armLen = 480.0;
  final tip = vertex + Offset(math.cos(sweep), -math.sin(sweep)) * armLen;

  // Filled wedge.
  canvas.drawArc(
    Rect.fromCircle(center: vertex, radius: 230),
    0,
    -sweep,
    true,
    Paint()..color = Palette.accent.withValues(alpha: 0.22),
  );
  // Protractor ticks.
  final tick = Paint()
    ..color = Palette.accent.withValues(alpha: 0.7)
    ..strokeWidth = 10
    ..strokeCap = StrokeCap.round;
  for (var d = 10; d < sweepDeg; d += 10) {
    final a = -d * math.pi / 180;
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(vertex + dir * 268, vertex + dir * 300, tick);
  }
  // Arc edge.
  canvas.drawArc(
    Rect.fromCircle(center: vertex, radius: 230),
    0,
    -sweep,
    false,
    Paint()
      ..color = Palette.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14,
  );
  // Arms.
  final arm = Paint()
    ..strokeWidth = 46
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(vertex, vertex + const Offset(armLen, 0), arm..color = Colors.white);
  canvas.drawLine(vertex, tip, arm..color = Palette.accent);
  // Corner.
  canvas.drawCircle(vertex, 44, Paint()..color = Colors.white);
  canvas.drawCircle(vertex, 18, Paint()..color = Palette.bg);
  canvas.restore();
}

void _background(Canvas canvas) {
  const rect = Rect.fromLTWH(0, 0, _size, _size);
  canvas.drawRect(
    rect,
    Paint()
      ..shader = ui.Gradient.radial(
        const Offset(_size * 0.35, _size * 0.3),
        _size * 0.9,
        [const Color(0xFF26262E), Palette.bg],
      ),
  );
}

Future<void> _write(String path, void Function(Canvas) paint) async {
  final rec = ui.PictureRecorder();
  paint(Canvas(rec));
  final img = await rec.endRecording().toImage(_size.toInt(), _size.toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  testWidgets('render icon', (tester) async {
    await tester.runAsync(() async {
      await _write('assets/icon/icon.png', (c) {
        _background(c);
        _glyph(c, scale: 1.0);
      });
      // Adaptive icon foreground: transparent, glyph inside the safe zone.
      await _write('assets/icon/foreground.png', (c) => _glyph(c, scale: 0.7));
    });
  });
}
