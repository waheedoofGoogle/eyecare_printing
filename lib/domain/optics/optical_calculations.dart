/// الحسابات البصرية التكافؤية — دوال خالصة (Pure) قابلة للاختبار.
///
/// SE = SPH + (CYL / 2)
///
/// Cylinder Transposition (تحويل الأسطوانة):
///   newSPH  = SPH + CYL
///   newCYL  = -CYL
///   newAxis = Axis < 90 ? Axis + 90 : Axis - 90
class OpticalCalculations {
  const OpticalCalculations._();

  /// تحويل نص إلى رقم بأمان (يدعم + و − وفراغات).
  static double? tryParse(String? raw) {
    if (raw == null) return null;
    final t = raw.trim().replaceAll('−', '-').replaceAll('–', '-');
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  /// المكافئ الكروي SE. يرجع null إذا تعذّر الحساب.
  static double? sphericalEquivalent({required String sph, required String cyl}) {
    final s = tryParse(sph);
    final c = tryParse(cyl);
    if (s == null || c == null) return null;
    return s + (c / 2.0);
  }

  /// متوسط الكيراتومتر AVG = (R1 + R2) ÷ 2.
  /// يدعم قراءة الأرقام رغم وحدات مثل D أو mm. يرجع null إذا تعذّر الحساب.
  static double? keratoAvg({required String r1, required String r2}) {
    final a = _leadingNumber(r1);
    final b = _leadingNumber(r2);
    if (a == null || b == null) return null;
    return (a + b) / 2.0;
  }

  /// استخراج أول رقم من بداية النص (يتجاهل الوحدات والمسافات).
  static double? _leadingNumber(String raw) {
    final t = raw.trim().replaceAll('−', '-').replaceAll('–', '-');
    if (t.isEmpty) return null;
    final m = RegExp(r'^[-+]?\d*\.?\d+').firstMatch(t);
    if (m == null) return null;
    return double.tryParse(m.group(0)!);
  }

  /// تنسيق AVG للعرض (منزلتان عشريتان، بلا إشارة).
  static String formatAvg(double? avg) =>
      avg == null ? '—' : avg.toStringAsFixed(2);

  /// تنسيق رقم بصري: + للـ SPH/CYL الموجبة، منزلتان عشريتان.
  static String formatDiopter(double v) {
    if (v == 0) return '0.00';
    final s = v.toStringAsFixed(2);
    return v > 0 ? '+$s' : s;
  }

  /// تنسيق SE للعرض (دائماً بإشارة).
  static String formatSe(double? se) {
    if (se == null) return '—';
    final s = se.toStringAsFixed(2);
    return se >= 0 ? '+$s' : s;
  }

  /// نتيجة تحويل الأسطوانة.
  static TransposeResult transpose({
    required String sph,
    required String cyl,
    required String axis,
  }) {
    final s = tryParse(sph);
    final c = tryParse(cyl);
    final a = tryParse(axis);
    if (s == null || c == null || a == null) {
      throw ArgumentError('قيم غير صالحة للتحويل: SPH=$sph CYL=$cyl Axis=$axis');
    }
    final newSph = s + c;
    final newCyl = -c;
    var newAxis = a < 90 ? a + 90 : a - 90;
    // تطبيع 0..180 (180 بدل 0 حسب العرف البصري)
    newAxis = newAxis % 180;
    if (newAxis == 0) newAxis = 180;
    return TransposeResult(
      sph: formatDiopter((newSph * 100).round() / 100),
      cyl: formatDiopter((newCyl * 100).round() / 100),
      axis: newAxis.toStringAsFixed(0),
    );
  }
}

/// ناتج تحويل الأسطوانة — نصوص جاهزة للعرض/الإدخال.
class TransposeResult {
  final String sph;
  final String cyl;
  final String axis;

  const TransposeResult({
    required this.sph,
    required this.cyl,
    required this.axis,
  });
}
