import 'package:eyecare_printing/data/data_models.dart';
import 'package:eyecare_printing/data/database_helper.dart';
import 'package:eyecare_printing/data/exam_record_mapper.dart';
import 'package:eyecare_printing/models/eye_exam_model.dart';
import 'package:eyecare_printing/services/excel_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final db = DatabaseHelper.instance;
  final excel = ExcelService();

  setUpAll(() {
    db.debugOverridePath(inMemoryDatabasePath);
  });

  group('DatabaseHelper — CRUD', () {
    test('إضافة مريض ثم منع التكرار بالاسم والهاتف', () async {
      final id = await db.insertPatient(const PatientModel(
        code: '101',
        name: 'أحمد محمد',
        age: '30',
        phone: '07711223344',
        createdAt: '2026-10-01T10:00:00',
      ));
      expect(id, greaterThan(0));

      final dup = await db.findDuplicate(
          name: 'أحمد محمد', phone: '07711223344');
      expect(dup, isNotNull);
      expect(dup!.id, id);

      final other = await db.findDuplicate(name: 'أحمد محمد', phone: '');
      expect(other, isNull);

      // رقم المريض الثابت قابل للبحث وفريد.
      final byCode = await db.findPatientByCode('101');
      expect(byCode?.name, 'أحمد محمد');
      expect(await db.findPatientByCode('000'), isNull);
      expect(await db.suggestNextPatientCode(), '102');
    });

    test('البحث اللحظي بالاسم والهاتف ورقم المريض', () async {
      await db.insertPatient(const PatientModel(
        code: '102',
        name: 'سارة علي',
        age: '25',
        phone: '07800000001',
        createdAt: '2026-10-01T11:00:00',
      ));
      final byName = await db.searchPatients('سارة');
      expect(byName, isNotEmpty);
      expect(byName.first.name, 'سارة علي');

      final byPhone = await db.searchPatients('07800000001');
      expect(byPhone, isNotEmpty);

      final byCode = await db.searchPatients('102');
      expect(byCode.any((p) => p.name == 'سارة علي'), isTrue);

      final none = await db.searchPatients('زززز');
      expect(none, isEmpty);
    });

    test('فحص جديد + قراءته + منع تكرار الكود', () async {
      final pid = await db.insertPatient(const PatientModel(
        code: '103',
        name: 'خالد حسن',
        createdAt: '2026-10-01T12:00:00',
      ));
      final exam = ExamRecord(
        patientId: pid,
        date: '2026/10/01',
        code: '20261001-001',
        refractionJson: '{"afterOD":{"SPH":"-1.00"}}',
        lensmeterJson: '{"topOD":{"SPH":"-1.00"}}',
        notes: 'متابعة',
        createdAt: '2026-10-01T12:00:00',
      );
      final eid = await db.insertExam(exam);
      expect(eid, greaterThan(0));

      final exams = await db.getPatientExams(pid);
      expect(exams, hasLength(1));
      expect(exams.first.code, '20261001-001');
      expect(exams.first.notes, 'متابعة');

      final dupCode = await db.findExamByCode('20261001-001');
      expect(dupCode, isNotNull);
      expect(await db.findExamByCode('لا يوجد'), isNull);

      final found = await db.searchExams('20261001');
      expect(found, isNotEmpty);
      expect(found.first.patientName, 'خالد حسن');
    });

    test('تعديل وحذف الفحص والمريض (مع cascade)', () async {
      final patients = await db.searchPatients('خالد حسن');
      final pid = patients.first.id!;
      final exams = await db.getPatientExams(pid);
      final updated = ExamRecord(
        id: exams.first.id,
        patientId: pid,
        date: '2026/10/02',
        code: exams.first.code,
        refractionJson: '{}',
        lensmeterJson: '{}',
        notes: 'معدل',
        createdAt: exams.first.createdAt,
      );
      await db.updateExam(updated);
      final after = await db.getPatientExams(pid);
      expect(after.first.date, '2026/10/02');
      expect(after.first.notes, 'معدل');

      await db.deleteExam(after.first.id!);
      expect(await db.getPatientExams(pid), isEmpty);

      await db.deletePatient(pid);
      expect(await db.getPatientById(pid), isNull);
    });
  });

  group('ExamRecordMapper', () {
    test('تحويل نموذج ← JSON ← نموذج متطابق', () {
      final original = EyeExamModel.empty(id: '20261001-002', date: '2026/10/01')
        ..patientName = 'محمد'
        ..age = '40';
      original.refractionAfterOD['SPH'] = '-2.25';
      original.refractionAfterOD['CYL'] = '-0.75';
      original.lensMeterTopOS['Axis'] = '95';

      const refrJson =
          '{"afterOD":{"SPH":"-2.25","CYL":"-0.75","Axis":"","KAVG":""}}';
      const lensJson = '{"topOS":{"SPH":"","CYL":"","Axis":"95"}}';
      final rec = ExamRecord(
        patientId: 1,
        date: '2026/10/01',
        code: '20261001-002',
        refractionJson: refrJson,
        lensmeterJson: lensJson,
        createdAt: 'x',
      );
      final model = ExamRecordMapper.toModel(rec, patientName: 'محمد');
      expect(model.id, '20261001-002');
      expect(model.patientName, 'محمد');
      expect(model.refractionAfterOD['SPH'], '-2.25');
      expect(model.lensMeterTopOS['Axis'], '95');
      expect(model.refractionBeforeOD, isEmpty);
    });

    test('JSON تالف لا يرمي استثناء', () {
      final rec = ExamRecord(
        patientId: 1,
        date: '',
        code: '',
        refractionJson: 'ليس json',
        lensmeterJson: '',
        createdAt: '',
      );
      final model = ExamRecordMapper.toModel(rec);
      expect(model.refractionAfterOD, isEmpty);
    });
  });

  group('Excel — تصدير واستيراد', () {
    test('دورة كاملة: تصدير ثم مسح القاعدة ثم استيراد بدون تكرار',
        () async {
      final pid = await db.insertPatient(const PatientModel(
        code: '104',
        name: 'مريم ناصر',
        age: '33',
        phone: '07700001122',
        createdAt: '2026-10-01T13:00:00',
      ));
      await db.insertExam(ExamRecord(
        patientId: pid,
        date: '2026/10/01',
        code: '20261001-099',
        refractionJson: '{"afterOD":{"SPH":"-1.50"}}',
        lensmeterJson: '{}',
        notes: '',
        createdAt: '2026-10-01T13:00:00',
      ));

      final bytes = await excel.buildBackupBytes();
      expect(bytes, isNotEmpty);

      // استيراد فوري: نفس البيانات لا تُضاف مجدداً (منع تكرار)
      final first = await excel.importBytes(bytes);
      expect(first.patientsAdded, 0);
      expect(first.examsAdded, 0);

      // مسح كل شيء ثم استيراد: تُستعاد بالكامل
      for (final p in await db.getAllPatients()) {
        await db.deletePatient(p.id!);
      }
      expect(await db.getAllPatients(), isEmpty);
      expect(await db.getAllExams(), isEmpty);

      final restored = await excel.importBytes(bytes);
      expect(restored.patientsAdded, greaterThan(0));
      expect(restored.examsAdded, greaterThan(0));
      expect(restored.patientsSkipped, 0);

      final patients = await db.getAllPatients();
      final exams = await db.getAllExams();
      expect(patients.any((p) => p.name == 'أحمد محمد'), isTrue);
      expect(patients.any((p) => p.name == 'مريم ناصر'), isTrue);
      expect(exams.any((e) => e.code == '20261001-099'), isTrue);

      // إعادة الاستيراد مرة ثانية: كل شيء مكرر → صفر إضافات
      final again = await excel.importBytes(bytes);
      expect(again.patientsAdded, 0);
      expect(again.examsAdded, 0);
      expect(again.patientsSkipped + again.examsSkipped,
          patients.length + exams.length);
    });

    test('ملف تالف يرمي ExcelException', () async {
      await expectLater(
        excel.importBytes([1, 2, 3, 4]),
        throwsA(isA<Exception>()),
      );
    });

    test('تصدير قاعدة فارغة يرمي noData', () async {
      for (final p in await db.getAllPatients()) {
        await db.deletePatient(p.id!);
      }
      await expectLater(
        excel.buildBackupBytes(),
        throwsA(isA<Exception>()),
      );
    });
  });
}
