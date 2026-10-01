/// استثناءات مخصصة برسائل عربية واضحة للعرض في الواجهة.
abstract class AppException implements Exception {
  final String message;
  const AppException(this.message);

  @override
  String toString() => message;
}

/// أخطاء المسح الضوئي (OCR).
class OcrException extends AppException {
  const OcrException(super.message);

  static const noImage = OcrException('لم يتم اختيار أي صورة.');
  static const emptyText =
      OcrException('لم يتم العثور على نص في الصورة. جرّب صورة أوضح.');
  static const noNumbers =
      OcrException('تم قراءة النص لكن لم يتم العثور على قيم بصرية.');
  static const unsupported =
      OcrException('المسح الضوئي غير مدعوم على هذا الجهاز (ويندوز/ويب).');
  static const cancelled = OcrException('تم إلغاء اختيار الصورة.');
}

/// أخطاء قاعدة البيانات.
class DataStoreException extends AppException {
  const DataStoreException(super.message);
}

/// أخطاء الاستيراد/التصدير (Excel).
class ExcelException extends AppException {
  const ExcelException(super.message);

  static const noData = ExcelException('لا توجد بيانات للتصدير.');
  static const invalidFile = ExcelException('ملف Excel غير صالح أو تالف.');
  static const invalidColumns =
      ExcelException('أعمدة الملف غير مطابقة للصيغة المطلوبة.');
  static const cancelled = ExcelException('تم إلغاء اختيار الملف.');
}
