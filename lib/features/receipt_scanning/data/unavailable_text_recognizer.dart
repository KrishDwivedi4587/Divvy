import '../domain/recognized_text.dart';
import '../domain/text_recognizer.dart';

/// The recogniser for platforms where Google ML Kit does not exist (the
/// browser). It reads nothing and says so: it never returns made-up text, so a
/// receipt is entered by hand rather than "recognised" wrongly.
class UnavailableTextRecognizer implements ReceiptTextRecognizer {
  const UnavailableTextRecognizer();

  @override
  bool get isAvailable => false;

  @override
  Future<RecognizedText> recognize(String imagePath) {
    throw const TextRecognitionException(
      'Reading receipts is not available on this platform.',
    );
  }

  @override
  Future<void> dispose() async {}
}
