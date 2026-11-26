import 'package:eyecare_printing/models/eye_exam_model.dart';
import 'package:eyecare_printing/services/receipt_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// نموذج ممتلئ بكل الحقول + اسم طويل جداً — أسوأ حالة لارتفاع التقرير.
EyeExamModel fullForTest(String date) {
  final m = EyeExamModel.empty(id: 'R-$date', date: date);
  m.patientName =
      'عبد الرحمن محمد عبد الله إبراهيم الحسيني البغدادي الموسوي الطويل جداً';
  m.age = '45';
  void fill(Map<String, String> x) {
    for (final k in x.keys.toList()) {
      x[k] = '-12.75';
    }
  }

  for (final x in [
    m.refractionBeforeOD, m.refractionBeforeOS,
    m.refractionAfterOD, m.refractionAfterOS,
    m.keratoOD, m.keratoOS, m.bestCorrOD, m.bestCorrOS,
    m.autoLensOD, m.autoLensOS,
  ]) {
    fill(x);
  }
  return m;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('صفحة A5 لكل مريض، والفحصان الممتلئان يتسعان في صفحة واحدة',
      () async {
    final bytes = await ReceiptPdfService.buildBatchPdfBytes([
      [fullForTest('2026-01-01'), fullForTest('2026-06-01')],
      [fullForTest('2026-03-03')],
      [], // مريض بلا فحوصات يُتخطّى
    ]);
    final pdf = String.fromCharCodes(bytes);
    final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(pdf).length;
    expect(pages, 2);
  });

  test('أكثر من فحصين في الصفحة مرفوض', () async {
    expect(
      () => ReceiptPdfService.buildBatchPdfBytes([
        [fullForTest('a'), fullForTest('b'), fullForTest('c')],
      ]),
      throwsArgumentError,
    );
  });
}
