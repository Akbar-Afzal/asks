// ASKS — OCR (paper Step 7, Requirement 3 "OCR Entry"): photo of a
// receipt or Khata page -> text. Google ML Kit, runs on the phone.
// ML Kit reads Latin letters only (English / Roman Urdu, digits); it
// cannot read Urdu script, and handwriting works only when neat.

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class OcrService {
  final _picker = ImagePicker();
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  /// Null when the shopkeeper closed the camera / gallery.
  Future<String?> pickAndRead({required bool fromCamera}) async {
    final photo = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2000, // enough for text, faster on low-cost phones
      imageQuality: 90,
    );
    if (photo == null) return null;
    final result =
        await _recognizer.processImage(InputImage.fromFilePath(photo.path));
    // One line per text line, so each receipt row stays its own item.
    return [
      for (final block in result.blocks)
        for (final line in block.lines) line.text,
    ].join('\n');
  }

  Future<void> dispose() => _recognizer.close();
}
