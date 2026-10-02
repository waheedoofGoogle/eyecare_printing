import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../core/errors/app_exception.dart';
import '../domain/ocr/ocr_value_parser.dart';

/// نتيجة مسح ضوئي واحدة: النص الخام + القيم المستخرجة.
class OcrScanResult {
  final String rawText;
  final OcrParseResult values;

  const OcrScanResult({required this.rawText, required this.values});
}

/// خدمة القراءة الضوئية: التقاط صورة → استخراج نص ML Kit → تحليل القيم.
///
/// تعمل على أندرويد/iOS فقط. على ويندوز/ويب ترمي [OcrException.unsupported].
class OcrService {
  OcrService({ImagePicker? picker, TextRecognizer? recognizer})
      : _picker = picker ?? ImagePicker(),
        _injectedRecognizer = recognizer;

  final ImagePicker _picker;
  final TextRecognizer? _injectedRecognizer;
  TextRecognizer? _lazyRecognizer;

  /// إنشاء المُتعرِّف فقط عند الحاجة (ML Kit غير متاح على ويندوز/ويب).
  TextRecognizer get _recognizer =>
      _injectedRecognizer ??
      (_lazyRecognizer ??=
          TextRecognizer(script: TextRecognitionScript.latin));

  static bool get _supported => !Platform.isWindows && !Platform.isLinux;

  /// هل يدعم المنصة الحالي المسح الضوئي (أندرويد/iOS فقط)؟
  static bool get isPlatformSupported => _supported;

  /// التقاط صورة (كاميرا أو معرض) وتحليلها كاملة.
  Future<OcrScanResult> scan({
    required ImageSource source,
    int imageQuality = 85,
  }) async {
    if (!_supported) throw OcrException.unsupported;
    final XFile? file = await _pickImage(source, imageQuality);
    if (file == null) throw OcrException.cancelled;
    final text = await recognize(File(file.path));
    final values = OcrValueParser.parse(text);
    return OcrScanResult(rawText: text, values: values);
  }

  Future<XFile?> _pickImage(ImageSource source, int quality) async {
    try {
      return await _picker.pickImage(source: source, imageQuality: quality);
    } catch (e) {
      throw OcrException('تعذّر الوصول إلى الصور: $e');
    }
  }

  /// استخراج النص الخام من ملف صورة.
  Future<String> recognize(File image) async {
    if (!_supported) throw OcrException.unsupported;
    try {
      final input = InputImage.fromFile(image);
      final result = await _recognizer.processImage(input);
      final text = result.text.trim();
      if (text.isEmpty) throw OcrException.emptyText;
      return text;
    } on AppException {
      rethrow;
    } catch (e) {
      throw OcrException('فشل التعرف على النص: $e');
    }
  }

  Future<void> dispose() async {
    try {
      await _lazyRecognizer?.close();
      _lazyRecognizer = null;
    } catch (_) {}
  }
}
