import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/eye_exam_model.dart';

/// خطوط الطباعة: Cairo أساسي (كما كان) + NotoSansArabic لاسم المريض فقط.
typedef _Fonts = ({pw.Font cairo, pw.Font noto});

/// خدمة توليد صفحة A4 تحوي 3 إيصالات متطابقة مع فواصل قص منقطة.
class ReceiptPdfService {
  static const _blue = PdfColors.blue900;
  static const _headerGrey = PdfColors.grey200;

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

  static String _v(Map<String, String> m, String k) => (m[k] ?? '').trim();

  /// المعاينة / الطباعة — تُستدعى من الواجهة.
  static Future<void> printReceiptPage(EyeExamModel exam) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        build: (pw.Context context) {
          return pw.Column(
            children: [
              pw.Expanded(child: _buildSingleReceipt(exam, fonts)),
              _dashedDivider(fonts),
              pw.Expanded(child: _buildSingleReceipt(exam, fonts)),
              _dashedDivider(fonts),
              pw.Expanded(child: _buildSingleReceipt(exam, fonts)),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
    );
  }

  /// فاصل قص منقط مع مقص.
  static pw.Widget _dashedDivider(_Fonts fonts) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        children: [
          pw.Text('✂', style: _style(fonts, fontSize: 8)),
          pw.SizedBox(width: 4),
          pw.Expanded(child: _dashedLine()),
        ],
      ),
    );
  }

  static pw.Widget _dashedLine() {
    // خط منقط مرسوم يدوياً — متوافق مع كل إصدارات حزمة pdf.
    return pw.LayoutBuilder(
      builder: (context, constraints) {
        const dashWidth = 5.0;
        const gapWidth = 3.0;
        final total = constraints?.maxWidth ?? 500.0;
        final count = (total / (dashWidth + gapWidth)).floor();
        return pw.Row(
          children: List.generate(count, (_) {
            return pw.Container(
              width: dashWidth,
              height: 0.8,
              margin: const pw.EdgeInsets.only(right: gapWidth),
              color: PdfColors.grey600,
            );
          }),
        );
      },
    );
  }

  /// الإيصال الواحد — مطابق للنموذج المرفق (RTL).
  static pw.Widget _buildSingleReceipt(EyeExamModel data, _Fonts fonts) {
    final base = _style(fonts, fontSize: 8);
    final titleStyle = _style(fonts, fontSize: 8.5, bold: true);
    // اسم المريض فقط بخط NotoSansArabic.
    final nameStyle = pw.TextStyle(font: fonts.noto, fontSize: 8);

    return pw.Directionality(
      textDirection: pw.TextDirection.rtl,
      child: pw.Container(
        padding: const pw.EdgeInsets.all(4),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // ── سطر أسماء الأقسام ──
            pw.Row(
              children: [
                pw.Expanded(
                  flex: 5,
                  child: pw.Text(
                    'Auto Refraction',
                    textAlign: pw.TextAlign.center,
                    style: titleStyle,
                  ),
                ),
                pw.SizedBox(width: 8),
                pw.Expanded(
                  flex: 4,
                  child: pw.Text(
                    'Auto Lens Meter',
                    textAlign: pw.TextAlign.center,
                    style: titleStyle,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 2),

            // ── سطر المريض ──
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    'اسم المريض : ${data.patientName}',
                    style: nameStyle,
                  ),
                ),
                pw.Text('العمر : ${data.age}', style: base),
              ],
            ),
            pw.SizedBox(height: 3),

            // ── الجدولان جنباً إلى جنب ──
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(flex: 5, child: _refractionBox(data, fonts)),
                pw.SizedBox(width: 6),
                pw.Expanded(flex: 4, child: _lensMeterBox(data, fonts)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ══════════ صندوق Auto Refraction ══════════
  static pw.Widget _refractionBox(EyeExamModel d, _Fonts fonts) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _blue, width: 1),
        borderRadius: pw.BorderRadius.circular(5),
      ),
      padding: const pw.EdgeInsets.all(3),
      child: pw.Column(
        children: [
          _idDateRow(d, fonts),
          pw.SizedBox(height: 2),
          _styledTable(
            fonts: fonts,
            headers: const ['', '', 'SPH', 'CYL', 'Axis', 'KAVG'],
            rows: [
              [
                'Before',
                'OD',
                _v(d.refractionBeforeOD, 'SPH'),
                _v(d.refractionBeforeOD, 'CYL'),
                _v(d.refractionBeforeOD, 'Axis'),
                _v(d.refractionBeforeOD, 'KAVG'),
              ],
              [
                '',
                'OS',
                _v(d.refractionBeforeOS, 'SPH'),
                _v(d.refractionBeforeOS, 'CYL'),
                _v(d.refractionBeforeOS, 'Axis'),
                _v(d.refractionBeforeOS, 'KAVG'),
              ],
              [
                'After',
                'OD',
                _v(d.refractionAfterOD, 'SPH'),
                _v(d.refractionAfterOD, 'CYL'),
                _v(d.refractionAfterOD, 'Axis'),
                _v(d.refractionAfterOD, 'KAVG'),
              ],
              [
                '',
                'OS',
                _v(d.refractionAfterOS, 'SPH'),
                _v(d.refractionAfterOS, 'CYL'),
                _v(d.refractionAfterOS, 'Axis'),
                _v(d.refractionAfterOS, 'KAVG'),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ══════════ صندوق Auto Lens Meter ══════════
  static pw.Widget _lensMeterBox(EyeExamModel d, _Fonts fonts) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _blue, width: 1),
        borderRadius: pw.BorderRadius.circular(5),
      ),
      padding: const pw.EdgeInsets.all(3),
      child: pw.Column(
        children: [
          _idDateRow(d, fonts),
          pw.SizedBox(height: 2),
          _styledTable(
            fonts: fonts,
            headers: const ['', 'SPH', 'CYL', 'Axis'],
            rows: [
              [
                'OD',
                _v(d.lensMeterTopOD, 'SPH'),
                _v(d.lensMeterTopOD, 'CYL'),
                _v(d.lensMeterTopOD, 'Axis'),
              ],
              [
                'OS',
                _v(d.lensMeterTopOS, 'SPH'),
                _v(d.lensMeterTopOS, 'CYL'),
                _v(d.lensMeterTopOS, 'Axis'),
              ],
            ],
          ),
          pw.SizedBox(height: 3),
          _styledTable(
            fonts: fonts,
            headers: const ['', 'CVA', 'SPH', 'CYL', 'Axis'],
            rows: [
              [
                'OD',
                _v(d.lensMeterBottomOD, 'CVA'),
                _v(d.lensMeterBottomOD, 'SPH'),
                _v(d.lensMeterBottomOD, 'CYL'),
                _v(d.lensMeterBottomOD, 'Axis'),
              ],
              [
                'OS',
                _v(d.lensMeterBottomOS, 'CVA'),
                _v(d.lensMeterBottomOS, 'SPH'),
                _v(d.lensMeterBottomOS, 'CYL'),
                _v(d.lensMeterBottomOS, 'Axis'),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _idDateRow(EyeExamModel d, _Fonts fonts) {
    final s = _style(fonts, fontSize: 7);
    return pw.Row(
      children: [
        pw.Expanded(child: pw.Text('ID : ${d.id}', style: s)),
        pw.Expanded(
          child: pw.Text(
            'DATE : ${d.date}',
            textAlign: pw.TextAlign.right,
            style: s,
          ),
        ),
      ],
    );
  }

  /// جدول بحدود زرقاء، ترويسة رمادية، ونصوص موسّطة بدقة.
  static pw.Widget _styledTable({
    required _Fonts fonts,
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    pw.Widget cell(String text, {bool header = false}) {
      return pw.Container(
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5, horizontal: 2),
        color: header ? _headerGrey : null,
        child: pw.Text(
          text,
          textAlign: pw.TextAlign.center,
          style: _style(fonts, fontSize: 7, bold: header),
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: _blue, width: 0.6),
      columnWidths: {
        for (var i = 0; i < headers.length; i++) i: const pw.FlexColumnWidth(),
      },
      children: [
        pw.TableRow(children: [for (final h in headers) cell(h, header: true)]),
        for (final row in rows)
          pw.TableRow(children: [for (final c in row) cell(c)]),
      ],
    );
  }
}
