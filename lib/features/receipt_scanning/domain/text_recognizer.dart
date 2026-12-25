import 'recognized_text.dart';

/// Reads the text off a photo. Implemented over Google ML Kit in `data/`; tests
/// supply a fake so nothing here needs a camera or a phone.
abstract interface class ReceiptTextRecognizer {
  /// Whether this platform can read text at all. False in the browser, where
  /// Google ML Kit does not exist: the app then offers manual entry instead of
  /// pretending to read.
  bool get isAvailable;

  /// Recognises the text in the image file at [imagePath]. Throws
  /// [TextRecognitionException] if recognition itself fails; returning empty
  /// text is not a failure, it just means nothing was found.
  Future<RecognizedText> recognize(String imagePath);

  Future<void> dispose();
}

class TextRecognitionException implements Exception {
  const TextRecognitionException(this.message);

  final String message;

  @override
  String toString() => 'TextRecognitionException: $message';
}
