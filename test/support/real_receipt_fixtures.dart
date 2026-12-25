import 'dart:convert';
import 'dart:io';

import 'package:divvy/features/receipt_scanning/domain/recognized_text.dart';

/// A real receipt as Google ML Kit returned it on an Android emulator: every
/// line's text and its four corners, from `test/fixtures/receipts/<name>.json`.
RecognizedText loadRecognized(String name) {
  final json = jsonDecode(
    File('test/fixtures/receipts/$name.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return RecognizedText(
    rawText: json['rawText'] as String,
    lines: [
      for (final l in json['lines'] as List<dynamic>)
        OcrLine((l as Map<String, dynamic>)['t'] as String, [
          for (final p in l['c'] as List<dynamic>)
            OcrPoint(
              ((p as List<dynamic>)[0] as num).toDouble(),
              (p[1] as num).toDouble(),
            ),
        ], confidence: (l['f'] as num?)?.toDouble()),
    ],
  );
}
