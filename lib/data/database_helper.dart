import 'dart:io';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/errors/app_exception.dart';
import 'data_models.dart';

/// مساعد قاعدة البيانات المحلية (SQLite).
///
/// جدولان:
///  1) patients (id, code, name, age, phone, created_at)
///     - code: رقم المريض اليدوي الثابت (ID FOR SICK) — إجباري وفريد.
///  2) exams (id, patient_id, date, code, refraction_data_json,
///     lensmeter_data_json, notes, created_at)
///     - code: رقم الفحص/الإيصال اليدوي — إجباري وفريد.
///
/// يعمل على أندرويد/iOS عبر sqflite وعلى ويندوز/لينكس عبر ffi.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const _dbName = 'eyecare.db';
  static const _dbVersion = 2;

  Database? _db;
  String? _pathOverride;

  /// حقن مسار قاعدة بيانات مختلف للاختبارات (مثل ':memory:').
  @visibleForTesting
  void debugOverridePath(String path) {
    _pathOverride = path;
    _db = null;
  }

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) return existing;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    try {
      final override = _pathOverride;
      if (override != null) {
        sqfliteFfiInit();
        return await databaseFactoryFfi.openDatabase(
          override,
          options: OpenDatabaseOptions(
            version: _dbVersion,
            onConfigure: _onConfigure,
            onCreate: _onCreate,
            onUpgrade: _onUpgrade,
          ),
        );
      }
      if (Platform.isWindows || Platform.isLinux) {
        sqfliteFfiInit();
        final factory = databaseFactoryFfi;
        final dir = await factory.getDatabasesPath();
        final path = p.join(dir, _dbName);
        return await factory.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: _dbVersion,
            onConfigure: _onConfigure,
            onCreate: _onCreate,
            onUpgrade: _onUpgrade,
          ),
        );
      }
      final dir = await getDatabasesPath();
      final path = p.join(dir, _dbName);
      return await openDatabase(
        path,
        version: _dbVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    } catch (e) {
      throw DataStoreException('تعذّر فتح قاعدة البيانات: $e');
    }
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE patients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT NOT NULL DEFAULT '',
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
    await db.execute(
        'CREATE INDEX idx_patients_name ON patients(name)');
    await db.execute(
        'CREATE INDEX idx_patients_phone ON patients(phone)');
    await db.execute(
        'CREATE UNIQUE INDEX idx_patients_code ON patients(code)');
    await db.execute('CREATE INDEX idx_exams_code ON exams(code)');
    await db.execute('CREATE INDEX idx_exams_patient ON exams(patient_id)');
  }

  /// ترحيل v1 → v2: إضافة رقم المريض الثابت (code).
  /// القدامى يُملأ كودهم من الرقم الداخلي (id) — لا يُكسر أي ربط
  /// لأن الفحوصات مرتبطة بـ patient_id الرقمي وليس بالكود.
  Future<void> _onUpgrade(Database db, int oldV, int newV) async {
    if (oldV < 2) {
      final cols = await db.rawQuery('PRAGMA table_info(patients)');
      final hasCode = cols.any((c) => c['name'] == 'code');
      if (!hasCode) {
        await db.execute(
            "ALTER TABLE patients ADD COLUMN code TEXT NOT NULL DEFAULT ''");
        await db.execute(
            "UPDATE patients SET code = CAST(id AS TEXT) WHERE code = ''");
      }
      await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_patients_code ON patients(code)');
    }
  }

  // ── Patients CRUD ──

  Future<int> insertPatient(PatientModel patient) async {
    try {
      final db = await database;
      return await db.insert('patients', patient.toMap());
    } catch (e) {
      throw DataStoreException('تعذّر حفظ المريض: $e');
    }
  }

  /// بحث لحظي بالاسم أو الهاتف أو رقم المريض (code) أو المعرف الداخلي.
  Future<List<PatientModel>> searchPatients(String query) async {
    try {
      final db = await database;
      final q = query.trim();
      if (q.isEmpty) {
        // بدون limit: عرض كل المرضى (الأحدث أولاً).
        final rows = await db.query('patients', orderBy: 'id DESC');
        return rows.map(PatientModel.fromMap).toList();
      }
      final like = '%$q%';
      final rows = await db.query(
        'patients',
        where:
            'name LIKE ? OR phone LIKE ? OR code LIKE ? OR CAST(id AS TEXT) LIKE ?',
        whereArgs: [like, like, like, like],
        orderBy: 'id DESC',
      );
      return rows.map(PatientModel.fromMap).toList();
    } catch (e) {
      throw DataStoreException('تعذّر البحث: $e');
    }
  }

  /// بحث عن مريض برقمه الثابت (ID FOR SICK).
  Future<PatientModel?> findPatientByCode(String code) async {
    try {
      if (code.trim().isEmpty) return null;
      final db = await database;
      final rows = await db.query('patients',
          where: 'code = ?', whereArgs: [code.trim()], limit: 1);
      if (rows.isEmpty) return null;
      return PatientModel.fromMap(rows.first);
    } catch (e) {
      throw DataStoreException('تعذّر التحقق من رقم المريض: $e');
    }
  }

  /// اقتراح الرقم التالي لمرض جديد: أكبر كود رقمي + 1.
  Future<String> suggestNextPatientCode() async {
    try {
      final db = await database;
      final rows = await db.rawQuery(
          'SELECT MAX(CAST(code AS INTEGER)) AS m FROM patients');
      final m = rows.first['m'];
      final next = (m is int ? m : int.tryParse('$m') ?? 0) + 1;
      return '$next';
    } catch (_) {
      return '';
    }
  }

  /// بحث عن مريض بنفس الاسم والهاتف (لمنع التكرار عند الحفظ).
  Future<PatientModel?> findDuplicate(
      {required String name, required String phone}) async {
    try {
      final db = await database;
      final rows = await db.query(
        'patients',
        where: 'name = ? AND phone = ?',
        whereArgs: [name.trim(), phone.trim()],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return PatientModel.fromMap(rows.first);
    } catch (e) {
      throw DataStoreException('تعذّر التحقق من التكرار: $e');
    }
  }

  Future<PatientModel?> getPatientById(int id) async {
    try {
      final db = await database;
      final rows =
          await db.query('patients', where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return null;
      return PatientModel.fromMap(rows.first);
    } catch (e) {
      throw DataStoreException('تعذّر قراءة المريض: $e');
    }
  }

  Future<int> updatePatient(PatientModel patient) async {
    try {
      final db = await database;
      return await db.update('patients', patient.toMap(),
          where: 'id = ?', whereArgs: [patient.id]);
    } catch (e) {
      throw DataStoreException('تعذّر تعديل المريض: $e');
    }
  }

  Future<int> deletePatient(int id) async {
    try {
      final db = await database;
      return await db.delete('patients', where: 'id = ?', whereArgs: [id]);
    } catch (e) {
      throw DataStoreException('تعذّر حذف المريض: $e');
    }
  }

  // ── Exams CRUD ──

  Future<int> insertExam(ExamRecord exam) async {
    try {
      final db = await database;
      return await db.insert('exams', exam.toMap());
    } catch (e) {
      throw DataStoreException('تعذّر حفظ الفحص: $e');
    }
  }

  Future<List<ExamRecord>> getPatientExams(int patientId) async {
    try {
      final db = await database;
      final rows = await db.query('exams',
          where: 'patient_id = ?',
          whereArgs: [patientId],
          orderBy: 'id DESC');
      return rows.map(ExamRecord.fromMap).toList();
    } catch (e) {
      throw DataStoreException('تعذّر قراءة الفحوصات: $e');
    }
  }

  /// كل الفحوصات مع اسم المريض — للبحث برقم الإيصال/التاريخ.
  Future<List<ExamRecord>> searchExams(String query) async {
    try {
      final db = await database;
      const base = '''
        SELECT e.*, pt.name AS patient_name, pt.phone AS patient_phone
        FROM exams e JOIN patients pt ON pt.id = e.patient_id
      ''';
      final q = query.trim();
      if (q.isEmpty) {
        final rows =
            await db.rawQuery('$base ORDER BY e.id DESC LIMIT 100');
        return rows.map(ExamRecord.fromMap).toList();
      }
      final like = '%$q%';
      final rows = await db.rawQuery(
        '$base WHERE e.code LIKE ? OR e.date LIKE ? OR pt.name LIKE ? '
        'ORDER BY e.id DESC LIMIT 100',
        [like, like, like],
      );
      return rows.map(ExamRecord.fromMap).toList();
    } catch (e) {
      throw DataStoreException('تعذّر البحث في الفحوصات: $e');
    }
  }

  Future<ExamRecord?> findExamByCode(String code) async {
    try {
      if (code.trim().isEmpty) return null;
      final db = await database;
      final rows = await db.query('exams',
          where: 'code = ?', whereArgs: [code.trim()], limit: 1);
      if (rows.isEmpty) return null;
      return ExamRecord.fromMap(rows.first);
    } catch (e) {
      throw DataStoreException('تعذّر التحقق من رقم الإيصال: $e');
    }
  }

  Future<int> updateExam(ExamRecord exam) async {
    try {
      final db = await database;
      return await db.update('exams', exam.toMap(),
          where: 'id = ?', whereArgs: [exam.id]);
    } catch (e) {
      throw DataStoreException('تعذّر تعديل الفحص: $e');
    }
  }

  Future<int> deleteExam(int id) async {
    try {
      final db = await database;
      return await db.delete('exams', where: 'id = ?', whereArgs: [id]);
    } catch (e) {
      throw DataStoreException('تعذّر حذف الفحص: $e');
    }
  }

  // ── للتصدير ──

  Future<List<PatientModel>> getAllPatients() async {
    try {
      final db = await database;
      final rows = await db.query('patients', orderBy: 'id ASC');
      return rows.map(PatientModel.fromMap).toList();
    } catch (e) {
      throw DataStoreException('تعذّر قراءة المرضى: $e');
    }
  }

  Future<List<ExamRecord>> getAllExams() async {
    try {
      final db = await database;
      final rows = await db.query('exams', orderBy: 'id ASC');
      return rows.map(ExamRecord.fromMap).toList();
    } catch (e) {
      throw DataStoreException('تعذّر قراءة الفحوصات: $e');
    }
  }

  // ── الإحصائيات ──

  /// إحصائيات شاملة بالاعتماد على created_at (ISO محلي: yyyy-MM-ddTHH:mm...).
  Future<ClinicStats> getStats() async {
    try {
      final db = await database;
      String day(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      final now = DateTime.now();
      final today = day(now);
      final weekStart = day(now.subtract(const Duration(days: 6)));
      final monthPrefix = today.substring(0, 7);

      final p = (await db.rawQuery('''
        SELECT
          COUNT(*) AS total,
          SUM(CASE WHEN substr(created_at,1,10) = ? THEN 1 ELSE 0 END) AS today,
          SUM(CASE WHEN substr(created_at,1,7) = ? THEN 1 ELSE 0 END) AS month,
          SUM(CASE WHEN NOT EXISTS (SELECT 1 FROM exams e WHERE e.patient_id = patients.id)
              THEN 1 ELSE 0 END) AS no_exams
        FROM patients
      ''', [today, monthPrefix])).first;

      final e = (await db.rawQuery('''
        SELECT
          COUNT(*) AS total,
          SUM(CASE WHEN substr(created_at,1,10) = ? THEN 1 ELSE 0 END) AS today,
          SUM(CASE WHEN substr(created_at,1,10) >= ? THEN 1 ELSE 0 END) AS week,
          SUM(CASE WHEN substr(created_at,1,7) = ? THEN 1 ELSE 0 END) AS month
        FROM exams
      ''', [today, weekStart, monthPrefix])).first;

      // الأعمار نصية؛ نعتمد فقط على القيم الرقمية الصالحة.
      final ages = (await db.query('patients', columns: ['age']))
          .map((r) => int.tryParse(((r['age'] ?? '') as String).trim()))
          .toList();
      final groups = List<int>.filled(5, 0);
      var ageSum = 0, ageCount = 0;
      for (final a in ages) {
        if (a == null || a < 0 || a > 120) {
          groups[4]++;
          continue;
        }
        ageSum += a;
        ageCount++;
        groups[a < 18 ? 0 : a <= 40 ? 1 : a <= 60 ? 2 : 3]++;
      }

      final dailyRows = await db.rawQuery('''
        SELECT substr(created_at,1,10) AS d, COUNT(*) AS c
        FROM exams WHERE substr(created_at,1,10) >= ?
        GROUP BY d
      ''', [weekStart]);
      final daily = {
        for (final r in dailyRows) r['d'] as String: (r['c'] as int?) ?? 0,
      };
      final last7 = [
        for (var i = 6; i >= 0; i--)
          daily[day(now.subtract(Duration(days: i)))] ?? 0,
      ];

      return ClinicStats(
        totalPatients: (p['total'] as int?) ?? 0,
        newPatientsToday: (p['today'] as int?) ?? 0,
        newPatientsMonth: (p['month'] as int?) ?? 0,
        patientsWithoutExams: (p['no_exams'] as int?) ?? 0,
        totalExams: (e['total'] as int?) ?? 0,
        examsToday: (e['today'] as int?) ?? 0,
        examsWeek: (e['week'] as int?) ?? 0,
        examsMonth: (e['month'] as int?) ?? 0,
        avgAge: ageCount == 0 ? null : ageSum / ageCount,
        ageGroups: groups,
        examsLast7Days: last7,
      );
    } catch (e) {
      throw DataStoreException('تعذّر حساب الإحصائيات: $e');
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
