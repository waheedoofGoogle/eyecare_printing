import 'dart:io';

import 'package:eyecare_printing/data/data_models.dart';
import 'package:eyecare_printing/data/database_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// تحقق من ترحيل v1 → v2: مرضى قدامى بلا عمود code
/// يُملأ كودهم من الرقم الداخلي، وتبقى فحوصاتهم وأكوادها سليمة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('v1 patients backfilled with id as code, exams untouched',
      () async {
    final path =
        '${Directory.systemTemp.path}/eyecare_mig_${DateTime.now().millisecondsSinceEpoch}.db';
    sqfliteFfiInit();

    // 1) قاعدة قديمة v1: جدول مرضى بلا code + فحص بكود إيصال.
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, v) async {
          await db.execute('''
            CREATE TABLE patients (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              age TEXT NOT NULL DEFAULT '',
              phone TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE exams (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              patient_id INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
              date TEXT NOT NULL DEFAULT '',
              code TEXT NOT NULL DEFAULT '',
              refraction_data_json TEXT NOT NULL DEFAULT '{}',
              lensmeter_data_json TEXT NOT NULL DEFAULT '{}',
              notes TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL
            )
          ''');
        },
      ),
    );
    final pid = await old.insert('patients', {
      'name': 'مريض قديم',
      'age': '40',
      'phone': '0700',
      'created_at': 'old',
    });
    await old.insert('exams', {
      'patient_id': pid,
      'date': '2026/01/01',
      'code': 'E-100',
      'refraction_data_json': '{}',
      'lensmeter_data_json': '{}',
      'notes': '',
      'created_at': 'old',
    });
    await old.close();

    // 2) فتح عبر المساعد → ترحيل v2.
    DatabaseHelper.instance.debugOverridePath(path);
    final db = DatabaseHelper.instance;
    final patients = await db.searchPatients('');
    expect(patients.length, 1);
    expect(patients.first.code, '$pid');

    // 3) رقم المريض قابل للبحث، وكود الفحص القديم سليم.
    final byCode = await db.findPatientByCode('$pid');
    expect(byCode?.name, 'مريض قديم');
    final exam = await db.findExamByCode('E-100');
    expect(exam?.patientId, pid);

    // 4) اقتراح الرقم التالي + منع تكرار كود المريض.
    expect(await db.suggestNextPatientCode(), '${pid + 1}');
    final newId = await db.insertPatient(const PatientModel(
      code: '999',
      name: 'مريض جديد',
      createdAt: 'now',
    ));
    expect(newId, greaterThan(0));
    expect(
      () => db.insertPatient(const PatientModel(
        code: '999',
        name: 'مكرر',
        createdAt: 'now',
      )),
      throwsA(anything),
    );

    await db.close();
    await File(path).delete();
  }, timeout: const Timeout(Duration(seconds: 60)));
}
