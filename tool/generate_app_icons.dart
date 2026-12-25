// Generates Divvy's Android launcher icons from the brand mark, drawn in code.
//
// Run from the project root (it needs Flutter's drawing engine, so it runs as
// a test):
//
//     flutter test tool/generate_app_icons.dart
//
// It OVERWRITES android/app/src/main/res/mipmap-*/ic_launcher.png, so run it
// only when the icon is meant to change. The mark is the same two overlapping
// circles as the BrandMark widget: one solid, one outlined.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const int _ink = 0xFF0B0B0B;
const int _paper = 0xFFF5F5F3;

void _paint(ui.Canvas canvas, double s) {
  // A full-bleed square: the launcher applies its own mask.
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, s, s),
    ui.Paint()..color = const ui.Color(_ink),
  );

  final width = s * 0.58; // total width of the mark
  final d = width * 0.72; // circle diameter, as in BrandMark
  final gap = width * 0.06;
  final left = (s - width) / 2;
  final top = (s - d) / 2;
  final r = d / 2;
  final cy = top + r;

  final light = ui.Paint()..color = const ui.Color(_paper);
  final dark = ui.Paint()..color = const ui.Color(_ink);

  canvas.drawCircle(ui.Offset(left + r, cy), r, light);
  // A dark gap around the right circle cuts a crescent out of the left one.
  final cx = left + width - r;
  canvas.drawCircle(ui.Offset(cx, cy), r + gap, dark);
  canvas.drawCircle(ui.Offset(cx, cy), r, light);
}

Future<void> _write(String path, int pixels) async {
  final recorder = ui.PictureRecorder();
  _paint(ui.Canvas(recorder), pixels.toDouble());
  final image = await recorder.endRecording().toImage(pixels, pixels);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final Uint8List png = bytes!.buffer.asUint8List();
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png);
}

void main() {
  test('generate app icons', () async {
    const sizes = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final e in sizes.entries) {
      await _write(
        'android/app/src/main/res/mipmap-${e.key}/ic_launcher.png',
        e.value,
      );
    }
    expect(sizes, hasLength(5));
  });
}
