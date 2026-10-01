import 'package:eyecare_printing/domain/ocr/ocr_value_parser.dart';
import 'package:eyecare_printing/domain/optics/optical_calculations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OpticalCalculations.sphericalEquivalent', () {
    test('SE = SPH + CYL/2', () {
      expect(
        OpticalCalculations.sphericalEquivalent(sph: '-1.00', cyl: '-0.50'),
        closeTo(-1.25, 1e-9),
      );
      expect(
        OpticalCalculations.sphericalEquivalent(sph: '+2.00', cyl: '-1.00'),
        closeTo(1.5, 1e-9),
      );
    });

    test('null عند قيم فارغة', () {
      expect(
        OpticalCalculations.sphericalEquivalent(sph: '', cyl: '-0.50'),
        isNull,
      );
    });
  });

  group('OpticalCalculations.transpose', () {
    test('تحويل أسطوانة سالبة إلى موجبة', () {
      final r = OpticalCalculations.transpose(
          sph: '-1.00', cyl: '-0.50', axis: '180');
      expect(r.sph, '-1.50');
      expect(r.cyl, '+0.50');
      expect(r.axis, '90');
    });

    test('Axis أقل من 90 يضاف له 90', () {
      final r = OpticalCalculations.transpose(
          sph: '+1.00', cyl: '+0.75', axis: '45');
      expect(r.sph, '+1.75');
      expect(r.cyl, '-0.75');
      expect(r.axis, '135');
    });

    test('قيم غير صالحة ترمي خطأ', () {
      expect(
        () => OpticalCalculations.transpose(sph: '', cyl: 'x', axis: ''),
        throwsArgumentError,
      );
    });
  });

  group('OcrValueParser', () {
    test('تحليل سطور OD/OS مع تسميات S/C/A', () {
      const text = 'OD S -1.00 C -0.50 A 180\nOS S -2.00 C -0.75 A 10';
      final r = OcrValueParser.parse(text);
      expect(r.od.sph, '-1.00');
      expect(r.od.cyl, '-0.50');
      expect(r.od.axis, '180');
      expect(r.os.sph, '-2.00');
      expect(r.os.axis, '10');
    });

    test('تحليل موضعي R/L بدون تسميات', () {
      const text = 'R -1.25 -0.50 180\nL +2.00 -1.00 90';
      final r = OcrValueParser.parse(text);
      expect(r.od.sph, '-1.25');
      expect(r.od.axis, '180');
      expect(r.os.sph, '+2.00');
      expect(r.os.axis, '90');
    });

    test('الأرقام العربية المشرقية', () {
      const text = 'OD S -١.٠٠ C -٠.٥٠ A ١٨٠';
      final r = OcrValueParser.parse(text);
      expect(r.od.sph, '-1.00');
      expect(r.od.axis, '180');
    });

    test('نص فارغ يرمي emptyText', () {
      expect(() => OcrValueParser.parse('   '), throwsA(isA<Exception>()));
    });

    test('نص بلا أرقام يرمي noNumbers', () {
      expect(() => OcrValueParser.parse('hello world'), throwsA(isA<Exception>()));
    });
  });
}
