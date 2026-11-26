import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/optics/optical_calculations.dart';
import '../models/eye_exam_model.dart';

/// خطوط الطباعة: Cairo أساسي + NotoSansArabic لاسم المريض فقط.
typedef _Fonts = ({pw.Font cairo, pw.Font noto});

/// موضع التقرير على ورقة A5 الكاملة (148مم × 210مم).
/// التقرير نفسه بحجم نصف A5، والموضع يحدد إن كان في الأعلى أو الأسفل
/// مع ترك النصف الآخر فارغاً.
enum PrintPosition {
  top,
  bottom;

  String get label => this == top ? 'علوي' : 'سفلي';
}
/// خدمة توليد تقرير فحص بصريات على ورقة A5 (148مم × 210مم).
/// التقرير نفسه بحجم نصف A5، ويُطبع في القسم العلوي أو السفلي حسب الاختيار.
///
/// التخطيط (شبكة 2×2):
///  - سطر واحد: اسم المريض + العمر + التاريخ (بدون تكرار في الجداول)
///  - رقم الفحص/الإيصال و ID المريض للأرشفة فقط ولا يُطبعان.
///  - أعلى يسار: Refraction Result | أعلى يمين: Keratometry Result
///  - أسفل يسار: Best Correction | أسفل يمين: Auto lens meter
///  - خط فاصل رفيع أسفل المحتوى.
class ReceiptPdfService {
  static const _black = PdfColors.black;
  static const _headerGrey = PdfColors.grey300;
  static const _firstColGrey = PdfColors.grey200;
  static const _centerBlue = PdfColors.blue;

  /// سماكة موحدة لكل خطوط الجداول والفاصل السفلي — رفيعة وسط (0.6).
  static const double _bw = 0.6;

  /// قياس نصف A5: العرض 148مم والارتفاع 105مم (نصف ارتفاع A5).
  /// محفوظ للتوافق — الطباعة الفعلية تتم على ورقة A5 كاملة ([a5Full]).
  static PdfPageFormat get halfA5 =>
      PdfPageFormat(148 * PdfPageFormat.mm, 105 * PdfPageFormat.mm);

  /// ورقة A5 كاملة: العرض 148مم والارتفاع 210مم.
  static PdfPageFormat get a5Full =>
      PdfPageFormat(148 * PdfPageFormat.mm, 210 * PdfPageFormat.mm);

  static Future<_Fonts> _loadFonts() async {
    final cairo = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo.ttf'));
    final noto = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'),
    );
    return (cairo: cairo, noto: noto);
  }

  static pw.TextStyle _style(
    _Fonts fonts, {
    required double fontSize,
    bool bold = false,
  }) {
    return pw.TextStyle(
      font: fonts.cairo,
      fontSize: fontSize,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
  }

  /// قراءة خلية مع توحيد الرموز المقصودة (– / ×) لتُطبع كما هي.
  static String _v(Map<String, String> m, String k) {
    var t = (m[k] ?? '').trim();
    if (t.isEmpty) return '';
    t = t.replaceAll('–', '-').replaceAll('—', '-').replaceAll('−', '-');
    if (RegExp(r'^[-]+$').hasMatch(t)) return '-';
    if (t == 'x' || t == 'X' || t == '✕' || t == '×') return '×';
    return t;
  }

  /// المعاينة / الطباعة — تُستدعى من الواجهة. صفحة A5 كاملة
  /// والتقرير في القسم العلوي أو السفلي حسب [position].
  static Future<void> printReceiptPage(
    EyeExamModel exam, {
    PrintPosition position = PrintPosition.top,
  }) async {
    final bytes = await buildPdfBytes(exam, position: position);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
    );
  }

  /// بايتات الـ PDF (قابلة للاختبار بدون طباعة فعلية).
  static Future<Uint8List> buildPdfBytes(
    EyeExamModel exam, {
    PrintPosition position = PrintPosition.top,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: a5Full,
        margin: const pw.EdgeInsets.all(10),
        build: (pw.Context context) => _buildA5Page(exam, fonts, position),
      ),
    );

    return pdf.save();
  }

  /// طباعة جماعية: ملف واحد ونافذة طباعة واحدة لكل المرضى المحددين.
  /// كل عنصر في [pages] صفحة A5 لمريض واحد (فحص أو فحصان، الأقدم أولاً).
  static Future<void> printBatch(List<List<EyeExamModel>> pages) async {
    final bytes = await buildBatchPdfBytes(pages);
    await Printing.layoutPdf(
      name: 'تقارير المرضى',
      onLayout: (PdfPageFormat format) async => bytes,
    );
  }

  /// صفحة A5 لكل مريض: الفحص الأول (الأقدم) في النصف العلوي، والثاني
  /// (الأحدث) إن وُجد في النصف السفلي. القوائم الفارغة تُتخطّى.
  static Future<Uint8List> buildBatchPdfBytes(
    List<List<EyeExamModel>> pages,
  ) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document();
    for (final exams in pages) {
      if (exams.isEmpty) continue;
      if (exams.length > 2) {
        throw ArgumentError('الصفحة تتسع لفحصين فقط (أُعطي ${exams.length})');
      }
      pdf.addPage(
        pw.Page(
          pageFormat: a5Full,
          margin: const pw.EdgeInsets.all(10),
          build: (pw.Context context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildHalfA5Report(exams.first, fonts),
              pw.Spacer(),
              if (exams.length == 2) _buildHalfA5Report(exams.last, fonts),
            ],
          ),
        ),
      );
    }
    return pdf.save();
  }

  /// صفحة A5 كاملة: التقرير (نصف A5) في الأعلى أو الأسفل،
  /// والنصف الآخر فارغ.
  static pw.Widget _buildA5Page(
    EyeExamModel data,
    _Fonts fonts,
    PrintPosition position,
  ) {
    final report = _buildHalfA5Report(data, fonts);
    if (position == PrintPosition.top) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          report,
          pw.Spacer(),
        ],
      );
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Spacer(),
        report,
      ],
    );
  }

  /// التقرير الكامل على نصف A5.
  /// ملاحظة 1: ممنوع استخدام pw.Expanded عمودياً هنا — الارتفاع المتاح
  /// لصفحة الـ PDF محدود لكنه يُمرَّر أحياناً غير محدود لعمود الصفحة،
  /// فيرمي "Flex children have non-zero flex but incoming height
  /// constraints are unbounded". لذلك التوسّع أفقي فقط داخل pw.Row.
  /// ملاحظة 2: صفوف AVG أضيفت لجدول Keratometry (8 صفوف بدل 6) دون
  /// تصغير ارتفاعات الخلايا — ارتفاع التقرير يبقى ضمن نصف A5 (~277pt)،
  /// والـ Spacer في الصفحة يمتص الفرق ويدفع التقرير لأعلى/أسفل حسب الاختيار.
  static pw.Widget _buildHalfA5Report(EyeExamModel data, _Fonts fonts) {
    return pw.Directionality(
      textDirection: pw.TextDirection.ltr,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // ── اسم المركز في الأعلى فقط ──
          _centerName(fonts),
          pw.SizedBox(height: 3),

          // ── الترويسة: سطر واحد (اسم + عمر + ID + تاريخ) ──
          _patientHeader(data, fonts),
          pw.SizedBox(height: 3),

          // ── الصف العلوي: Refraction (يسار) + Keratometry (يمين) ──
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: _refractionTable(data, fonts)),
              pw.SizedBox(width: 5),
              pw.Expanded(child: _keratomTable(data, fonts)),
            ],
          ),
          pw.SizedBox(height: 3),

          // ── الصف السفلي: Best (يسار) + Auto lens (يمين) ──
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: _bestCorrectionTable(data, fonts)),
              pw.SizedBox(width: 5),
              pw.Expanded(child: _autoLensTable(data, fonts)),
            ],
          ),

          // ── فاصل سفلي رفيع ──
          pw.SizedBox(height: 2),
          pw.Divider(thickness: _bw, color: _black),
        ],
      ),
    );
  }

  // ══════════ اسم المركز (أعلى التقرير فقط) ══════════
  static pw.Widget _centerName(_Fonts fonts) {
    return pw.Text(
      'EYE CARE CENTER',
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        font: fonts.cairo,
        fontSize: 13,
        fontWeight: pw.FontWeight.bold,
        color: _centerBlue,
      ),
    );
  }

  // ══════════ الترويسة: سطر واحد (اسم + عمر + تاريخ) ══════════
  // ملاحظة: رقم الفحص/الإيصال و ID المريض لا يُطبعان.
  static pw.Widget _patientHeader(EyeExamModel d, _Fonts fonts) {
    final nameStyle = pw.TextStyle(font: fonts.noto, fontSize: 7.5);
    final infoStyle = _style(fonts, fontSize: 7);
    return pw.Directionality(
      textDirection: pw.TextDirection.rtl,
      child: pw.Row(
        children: [
          // يمين الصفحة (أول عنصر في RTL): اسم المريض
          pw.Expanded(
            flex: 4,
            // سطر واحد دائماً: الاسم الطويل يُصغَّر بدل أن يلتف لسطر ثانٍ
            // (الالتفاف يزيد ارتفاع التقرير ويضيّق صفحة الفحصين).
            child: pw.FittedBox(
              fit: pw.BoxFit.scaleDown,
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'اسم المريض : ${d.patientName}',
                style: nameStyle,
                maxLines: 1,
              ),
            ),
          ),
          // الوسط تماماً: العمر موسّط
          pw.Expanded(
            flex: 2,
            child: pw.Text(
              'العمر : ${d.age}',
              style: infoStyle,
              textAlign: pw.TextAlign.center,
            ),
          ),
          // يسار الصفحة: التاريخ
          pw.Expanded(
            flex: 3,
            child: pw.Text(
              'DATE : ${d.date}',
              style: infoStyle,
              textAlign: pw.TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════ Table 1: Refraction Result (أعلى يسار) — بخلايا مدمجة ══════════
  // Before مدمجة بارتفاع صفين + After مدمجة بارتفاع صفين (بدل الخلايا الفارغة).
  static pw.Widget _refractionTable(EyeExamModel d, _Fonts fonts) {
    final data = [
      ['OD', _v(d.refractionBeforeOD, 'SPH'), _v(d.refractionBeforeOD, 'CYL'),
        _v(d.refractionBeforeOD, 'Axis')],
      ['OS', _v(d.refractionBeforeOS, 'SPH'), _v(d.refractionBeforeOS, 'CYL'),
        _v(d.refractionBeforeOS, 'Axis')],
      ['OD', _v(d.refractionAfterOD, 'SPH'), _v(d.refractionAfterOD, 'CYL'),
        _v(d.refractionAfterOD, 'Axis')],
      ['OS', _v(d.refractionAfterOS, 'SPH'), _v(d.refractionAfterOS, 'CYL'),
        _v(d.refractionAfterOS, 'Axis')],
    ];
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _tableTitle('Refraction Result', fonts),
        pw.SizedBox(height: 2),
        pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _black, width: _bw),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // عمود العناوين المدمج: فراغ الترويسة + Before×2 + After×2
              pw.Expanded(
                flex: 1,
                child: pw.Column(
                  children: [
                    _mCell('', fonts, header: true, height: _headH),
                    _mCell('Before', fonts,
                        firstCol: true, height: _bodyH * 2),
                    _mCell('After', fonts,
                        firstCol: true,
                        height: _bodyH * 2,
                        bottom: false),
                  ],
                ),
              ),
              // جدول البيانات بدون عمود العناوين
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  children: [
                    pw.Row(
                      children: [
                        for (var i = 0;
                            i < _refrHeaders.length;
                            i++)
                          pw.Expanded(
                            child: _mCell(_refrHeaders[i], fonts,
                                header: true,
                                height: _headH,
                                right: i < _refrHeaders.length - 1),
                          ),
                      ],
                    ),
                    for (var r = 0; r < data.length; r++)
                      pw.Row(
                        children: [
                          for (var i = 0; i < data[r].length; i++)
                            pw.Expanded(
                              child: _mCell(data[r][i], fonts,
                                  firstCol: i == 0,
                                  height: _bodyH,
                                  right: i < data[r].length - 1,
                                  bottom: r < data.length - 1),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const _refrHeaders = ['OD/OS', 'SPH', 'CyL', 'Axis'];

  // ══════════ Table 2: Keratometry Result (أعلى يمين) — بخلايا مدمجة ══════════
  // OD مدمجة ×4 صفوف + OS مدمجة ×4 صفوف (R1/R2/AVG/CyL).
  static pw.Widget _keratomTable(EyeExamModel d, _Fonts fonts) {
    final data = [
      ['R1', _v(d.keratoOD, 'R1'), _v(d.keratoOD, 'R1Ax')],
      ['R2', _v(d.keratoOD, 'R2'), _v(d.keratoOD, 'R2Ax')],
      ['AVG', _keratoAvgStr(d.keratoOD), ''],
      ['CyL', _v(d.keratoOD, 'CYL'), _v(d.keratoOD, 'CYLAx')],
      ['R1', _v(d.keratoOS, 'R1'), _v(d.keratoOS, 'R1Ax')],
      ['R2', _v(d.keratoOS, 'R2'), _v(d.keratoOS, 'R2Ax')],
      ['AVG', _keratoAvgStr(d.keratoOS), ''],
      ['CyL', _v(d.keratoOS, 'CYL'), _v(d.keratoOS, 'CYLAx')],
    ];
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _tableTitle('Keratometry Result', fonts),
        pw.SizedBox(height: 2),
        pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _black, width: _bw),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // عمود العين المدمج: ترويسة + OD×4 + OS×4
              pw.Expanded(
                flex: 1,
                child: pw.Column(
                  children: [
                    _mCell('OD/OS', fonts, header: true, height: _headH),
                    _mCell('OD', fonts,
                        firstCol: true, height: _bodyH * 4),
                    _mCell('OS', fonts,
                        firstCol: true,
                        height: _bodyH * 4,
                        bottom: false),
                  ],
                ),
              ),
              pw.Expanded(
                flex: 3,
                child: pw.Column(
                  children: [
                    pw.Row(
                      children: [
                        for (var i = 0;
                            i < _kerHeaders.length;
                            i++)
                          pw.Expanded(
                            child: _mCell(_kerHeaders[i], fonts,
                                header: true,
                                height: _headH,
                                right: i < _kerHeaders.length - 1),
                          ),
                      ],
                    ),
                    for (var r = 0; r < data.length; r++)
                      pw.Row(
                        children: [
                          for (var i = 0; i < data[r].length; i++)
                            pw.Expanded(
                              child: _mCell(data[r][i], fonts,
                                  firstCol: i == 0,
                                  height: _bodyH,
                                  right: i < data[r].length - 1,
                                  bottom: r < data.length - 1),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const _kerHeaders = ['Param', 'Value', 'Ax'];

  /// نص AVG للطباعة: (R1+R2)÷2 بمنزلتين عشريتين، وفارغ إذا تعذّر الحساب
  /// (يترك الخلية فارغة بدل طباعة – حتى لا يُقرأ كقيمة صريحة).
  static String _keratoAvgStr(Map<String, String> m) {
    final avg = OpticalCalculations.keratoAvg(
      r1: m['R1'] ?? '',
      r2: m['R2'] ?? '',
    );
    return avg == null ? '' : avg.toStringAsFixed(2);
  }

  // ══════════ Table 3: Best Correction (أسفل يسار) ══════════
  // عمود واحد مدمج "VA => BcVA": خانتا إدخال، خلية طباعة واحدة.
  // ملاحظة: نستخدم => ASCII لأن خط Cairo لا يحوي glyph السهم ⇒.
  static String _vaBcva(Map<String, String> m) {
    final va = _v(m, 'VA');
    final bcva = _v(m, 'BcVA').isNotEmpty ? _v(m, 'BcVA') : _v(m, 'CVA');
    if (va.isEmpty && bcva.isEmpty) return '';
    if (va.isEmpty) return bcva;
    if (bcva.isEmpty) return va;
    // بدون مسافات حول => لتوفير عرض العمود الضيق (إصلاح قص "10=>10").
    return '$va=>$bcva';
  }

  static pw.Widget _bestCorrectionTable(EyeExamModel d, _Fonts fonts) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _tableTitle('Best Correction', fonts),
        pw.SizedBox(height: 2),
        _simpleGrid(
          fonts,
          headers: const ['OD/OS', 'VA=>BcVA', 'SPH', 'CyL', 'Axis'],
          // عمود VA=>BcVA بعرض مضاعف حتى لا تُقص القيم الطويلة (10=>10).
          flexes: const [1, 2, 1, 1, 1],
          rows: [
            [
              'OD',
              _vaBcva(d.bestCorrOD),
              _v(d.bestCorrOD, 'SPH'),
              _v(d.bestCorrOD, 'CYL'),
              _v(d.bestCorrOD, 'Axis'),
            ],
            [
              'OS',
              _vaBcva(d.bestCorrOS),
              _v(d.bestCorrOS, 'SPH'),
              _v(d.bestCorrOS, 'CYL'),
              _v(d.bestCorrOS, 'Axis'),
            ],
          ],
        ),
      ],
    );
  }

  // ══════════ Table 4: Auto lens meter (أسفل يمين) ══════════
  static pw.Widget _autoLensTable(EyeExamModel d, _Fonts fonts) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _tableTitle('Auto lens meter', fonts),
        pw.SizedBox(height: 2),
        _simpleGrid(
          fonts,
          headers: const ['OD/OS', 'SPH', 'CyL', 'Axis', 'ADD'],
          rows: [
            [
              'OD',
              _v(d.autoLensOD, 'SPH'),
              _v(d.autoLensOD, 'CYL'),
              _v(d.autoLensOD, 'Axis'),
              _v(d.autoLensOD, 'ADD'),
            ],
            [
              'OS',
              _v(d.autoLensOS, 'SPH'),
              _v(d.autoLensOS, 'CYL'),
              _v(d.autoLensOS, 'Axis'),
              _v(d.autoLensOS, 'ADD'),
            ],
          ],
        ),
      ],
    );
  }

  // ── عناصر مشتركة ──

  /// ارتفاعات ثابتة لشبكة الخلايا المدمجة حتى تتطابق الأعمدة بدقة.
  static const double _headH = 14.0;
  static const double _bodyH = 12.0;

  /// خلية شبكية بحدود داخلية (يمين/أسفل) — الحافة الخارجية يرسمها
  /// الـ Container الأب عبر Border.all لتفادي التضاعف.
  /// تصغير تلقائي لخط خلايا الجسم حسب طول النص حتى لا يُقص
  /// (مثل "10/10=>10/10"). الترويسة تبقى 7 دائماً.
  static double _autoBodySize(String text) {
    final len = text.length;
    if (len >= 12) return 5.0;
    if (len >= 10) return 5.5;
    if (len >= 8) return 6.0;
    return 6.5;
  }

  static pw.Widget _mCell(
    String text,
    _Fonts fonts, {
    bool header = false,
    bool firstCol = false,
    required double height,
    bool right = true,
    bool bottom = true,
    double? fontSize,
  }) {
    PdfColor? bg;
    if (header) {
      bg = _headerGrey;
    } else if (firstCol) {
      bg = _firstColGrey;
    }
    final bold = header || firstCol;
    return pw.Container(
      height: height,
      alignment: pw.Alignment.center,
      // بدون حشو عمودي: التوسيط العمودي يتم عبر alignment.center فقط،
      // لأن الحشو العلوي مع خط Cairo كان يرفع النص بصرياً عن الوسط.
      padding: const pw.EdgeInsets.symmetric(horizontal: 2),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border(
          right: right
              ? const pw.BorderSide(color: _black, width: _bw)
              : pw.BorderSide.none,
          bottom: bottom
              ? const pw.BorderSide(color: _black, width: _bw)
              : pw.BorderSide.none,
        ),
      ),
      child: pw.Center(
        child: pw.Text(
          text,
          textAlign: pw.TextAlign.center,
          style: _style(
            fonts,
            fontSize: fontSize ?? (header ? 7 : _autoBodySize(text)),
            bold: bold,
          ),
        ),
      ),
    );
  }

  static pw.Widget _tableTitle(String text, _Fonts fonts) {
    return pw.Text(
      text,
      textAlign: pw.TextAlign.center,
      style: _style(fonts, fontSize: 9, bold: true),
    );
  }

  /// شبكة بسيطة بنفس نظام _mCell الموحد (حدود 0.6، توسيط كامل).
  /// تُستخدم للجداول بلا دمج (Best + Auto) حتى تتطابق كل خطوط التقرير.
  /// ملاحظة: لا نستخدم pw.Table هنا عمداً — حتى لا يختلف سمك خطوطه
  /// عن شبكة الجدولين المدمجين فيظهر بعضها أغمق.
  static pw.Widget _simpleGrid(
    _Fonts fonts, {
    required List<String> headers,
    required List<List<String>> rows,
    List<int>? flexes,
  }) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _black, width: _bw),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              for (var i = 0; i < headers.length; i++)
                pw.Expanded(
                  flex: flexes != null && i < flexes.length ? flexes[i] : 1,
                  child: _mCell(headers[i], fonts,
                      header: true,
                      height: _headH,
                      right: i < headers.length - 1),
                ),
            ],
          ),
          for (var r = 0; r < rows.length; r++)
            pw.Row(
              children: [
                for (var i = 0; i < rows[r].length; i++)
                  pw.Expanded(
                    flex: flexes != null && i < flexes.length ? flexes[i] : 1,
                    child: _mCell(rows[r][i], fonts,
                        firstCol: i == 0,
                        height: _bodyH,
                        right: i < rows[r].length - 1,
                        bottom: r < rows.length - 1),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
