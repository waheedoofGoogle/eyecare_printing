import '../../core/errors/app_exception.dart';

/// قيم عين واحدة مستخرجة من OCR.
class OcrEyeValues {
  final String sph;
  final String cyl;
  final String axis;

  const OcrEyeValues({this.sph = '', this.cyl = '', this.axis = ''});

  bool get isEmpty => sph.isEmpty && cyl.isEmpty && axis.isEmpty;
  int get filledCount =>
      (sph.isNotEmpty ? 1 : 0) +
      (cyl.isNotEmpty ? 1 : 0) +
      (axis.isNotEmpty ? 1 : 0);
}

/// نتيجة تحليل نص OCR إلى قيم العينين.
class OcrParseResult {
  final OcrEyeValues od;
  final OcrEyeValues os;

  const OcrParseResult({required this.od, required this.os});

  int get filledCount => od.filledCount + os.filledCount;
  bool get isEmpty => od.isEmpty && os.isEmpty;
}

/// محلل نصوص OCR — دالة خالصة (Pure) بدون أي اعتماد على المنصة.
/// يتعامل مع: شاشات الأجهزة (R/L, OD/OS) والتقارير المطبوعة (S/C/A)
/// والأرقام العربية المشرقية (٠-٩).
class OcrValueParser {
  const OcrValueParser._();

  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

  /// تحويل الأرقام العربية المشرقية إلى لاتينية + توحيد الشرطات.
  static String normalize(String input) {
    final sb = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      final idx = _arabicDigits.indexOf(ch);
      if (idx >= 0) {
        sb.write(idx);
      } else if (ch == '٫' || ch == '،') {
        sb.write(ch == '٫' ? '.' : ' ');
      } else if (ch == '−' || ch == '–' || ch == '—') {
        sb.write('-');
      } else {
        sb.write(ch);
      }
    }
    return sb.toString();
  }

  static final _decimalReg = RegExp(r'[+-]?\d+\.\d+');
  static final _intReg = RegExp(r'\b\d{1,3}\b');
  static final _sphLabelReg =
      RegExp(r'S(?:PH)?\s*([+-]?\d+(?:\.\d+)?)', caseSensitive: false);
  static final _cylLabelReg =
      RegExp(r'C(?:YL)?\s*([+-]?\d+(?:\.\d+)?)', caseSensitive: false);
  static final _axisLabelReg =
      RegExp(r'(?:AX|Axs|Axis|A)\s*(\d{1,3})', caseSensitive: false);

  static bool _isOdLine(String line) {
    final u = line.toUpperCase();
    if (RegExp(r'\bOD\b').hasMatch(u) ||
        RegExp(r'\bR\b').hasMatch(u) ||
        u.contains('RIGHT') ||
        line.contains('اليمنى') ||
        line.contains('يمين')) {
      // استبعاد سطور OS التي قد تحوي R
      if (RegExp(r'\bOS\b').hasMatch(u)) return false;
      return true;
    }
    return false;
  }

  static bool _isOsLine(String line) {
    final u = line.toUpperCase();
    return RegExp(r'\bOS\b').hasMatch(u) ||
        RegExp(r'\bL\b').hasMatch(u) ||
        u.contains('LEFT') ||
        line.contains('اليسرى') ||
        line.contains('يسار');
  }

  /// استخراج قيم سطر واحد: أولوية للتسميات (S/C/A) ثم للترتيب الموضعي.
  static OcrEyeValues _parseLine(String line) {
    var sph = '';
    var cyl = '';
    var axis = '';

    final sMatch = _sphLabelReg.firstMatch(line);
    final cMatch = _cylLabelReg.firstMatch(line);
    final aMatch = _axisLabelReg.firstMatch(line);
    if (sMatch != null) sph = sMatch.group(1)!.trim();
    if (cMatch != null) cyl = cMatch.group(1)!.trim();
    if (aMatch != null) axis = aMatch.group(1)!.trim();

    if (sph.isNotEmpty || cyl.isNotEmpty || axis.isNotEmpty) {
      return OcrEyeValues(sph: sph, cyl: cyl, axis: axis);
    }

    // ترتيب موضعي: أول عشري SPH، ثاني عشري CYL، أول صحيح 0-180 هو Axis
    final decimals =
        _decimalReg.allMatches(line).map((m) => m.group(0)!).toList();
    if (decimals.isNotEmpty) sph = decimals[0];
    if (decimals.length > 1) cyl = decimals[1];

    // إزالة الأعداد العشرية قبل البحث عن الصحيح حتى لا نلتقط أجزاءها
    final withoutDecimals = line.replaceAll(_decimalReg, ' ');
    for (final m in _intReg.allMatches(withoutDecimals)) {
      final v = int.tryParse(m.group(0)!);
      if (v != null && v >= 0 && v <= 180) {
        // تجاهل أرقام KAVG الكبيرة (>180 مستبعد أصلاً)
        axis = v.toString();
        break;
      }
    }
    return OcrEyeValues(sph: sph, cyl: cyl, axis: axis);
  }

  /// الدالة الرئيسية: تحليل النص الكامل.
  /// ترمي [OcrException.noNumbers] إذا لم تجد أي قيمة.
  static OcrParseResult parse(String rawText) {
    final text = normalize(rawText);
    if (text.trim().isEmpty) throw OcrException.emptyText;

    OcrEyeValues od = const OcrEyeValues();
    OcrEyeValues os = const OcrEyeValues();

    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    for (final line in lines) {
      final isOd = _isOdLine(line);
      final isOs = _isOsLine(line);
      if (!isOd && !isOs) continue;
      final vals = _parseLine(line);
      if (vals.isEmpty) continue;
      if (isOd && od.isEmpty) {
        od = vals;
      } else if (isOs && os.isEmpty) {
        os = vals;
      } else if (isOd) {
        od = _merge(od, vals);
      } else {
        os = _merge(os, vals);
      }
    }

    // احتياطي: نص بدون تسميات عيون — أول 3 أرقام OD والتالية OS
    if (od.isEmpty && os.isEmpty) {
      final fallback = _parseUnlabeled(text);
      od = fallback.od;
      os = fallback.os;
    }

    final result = OcrParseResult(od: od, os: os);
    if (result.isEmpty) throw OcrException.noNumbers;
    return result;
  }

  static OcrEyeValues _merge(OcrEyeValues base, OcrEyeValues extra) {
    return OcrEyeValues(
      sph: base.sph.isNotEmpty ? base.sph : extra.sph,
      cyl: base.cyl.isNotEmpty ? base.cyl : extra.cyl,
      axis: base.axis.isNotEmpty ? base.axis : extra.axis,
    );
  }

  /// تحليل احتياطي لنص بلا تسميات OD/OS.
  static OcrParseResult _parseUnlabeled(String text) {
    final decimals =
        _decimalReg.allMatches(text).map((m) => m.group(0)!).toList();
    final withoutDecimals = text.replaceAll(_decimalReg, ' ');
    final axes = <String>[];
    for (final m in _intReg.allMatches(withoutDecimals)) {
      final v = int.tryParse(m.group(0)!);
      if (v != null && v >= 0 && v <= 180) axes.add(v.toString());
    }
    OcrEyeValues build(int di, int ai) {
      return OcrEyeValues(
        sph: decimals.length > di ? decimals[di] : '',
        cyl: decimals.length > di + 1 ? decimals[di + 1] : '',
        axis: axes.length > ai ? axes[ai] : '',
      );
    }

    if (decimals.length >= 4 || (decimals.length >= 2 && axes.length >= 2)) {
      return OcrParseResult(od: build(0, 0), os: build(2, 1));
    }
    if (decimals.isNotEmpty || axes.isNotEmpty) {
      return OcrParseResult(od: build(0, 0), os: const OcrEyeValues());
    }
    return const OcrParseResult(
        od: OcrEyeValues(), os: OcrEyeValues());
  }
}
