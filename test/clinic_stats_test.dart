import 'package:eyecare_printing/data/data_models.dart';
import 'package:eyecare_printing/data/database_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final db = DatabaseHelper.instance;

  setUpAll(() => db.debugOverridePath(inMemoryDatabasePath));

  test('getStats: العدّ والتوزيع وآخر 7 أيام', () async {
    final now = DateTime.now();
    final today = now.toIso8601String();
    final old = DateTime(2020, 1, 1).toIso8601String();

    final a = await db.insertPatient(PatientModel(
        code: 'S1', name: 'أ', age: '10', phone: '', createdAt: today));
    await db.insertPatient(PatientModel(
        code: 'S2', name: 'ب', age: '50', phone: '', createdAt: old));
    await db.insertPatient(PatientModel(
        code: 'S3', name: 'ج', age: '', phone: '', createdAt: old));

    ExamRecord exam(String created) => ExamRecord(
          patientId: a,
          date: '',
          code: created,
          refractionJson: '{}',
          lensmeterJson: '{}',
          notes: '',
          createdAt: created,
        );
    await db.insertExam(exam(today));
    await db.insertExam(exam(now.subtract(const Duration(days: 2)).toIso8601String()));
    await db.insertExam(exam(old));

    final s = await db.getStats();
    expect(s.totalPatients, 3);
    expect(s.totalExams, 3);
    expect(s.newPatientsToday, 1);
    expect(s.patientsWithoutExams, 2);
    expect(s.examsToday, 1);
    expect(s.examsWeek, 2);
    expect(s.avgAge, 30);
    expect(s.ageGroups, [1, 0, 1, 0, 1]);
    expect(s.examsLast7Days.last, 1);
    expect(s.examsLast7Days[4], 1);
    expect(s.examsLast7Days.reduce((x, y) => x + y), 2);
  });
}
