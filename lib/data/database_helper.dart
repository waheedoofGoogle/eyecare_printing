import 'dart:io';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/errors/app_exception.dart';
import 'data_models.dart';

/// مساعد قاعدة البيانات المحلية (SQLite).
///
/// جدولان:
///  1) patients (id, name, age, phone, created_at)
///  2) exams (id, patient_id, date, code, refraction_data_json,
///     lensmeter_data_json, notes, created_at)
///
/// يعمل على أندرويد/iOS عبر sqflite وعلى ويندوز/لينكس عبر ffi.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const _dbName = 'eyecare.db';
  static const _dbVersion = 1;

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
    await db.execute('CREATE INDEX idx_exams_code ON exams(code)');
    await db.execute('CREATE INDEX idx_exams_patient ON exams(patient_id)');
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

  /// بحث لحظي بالاسم أو الهاتف أو المعرف.
  Future<List<PatientModel>> searchPatients(String query) async {
    try {
      final db = await database;
      final q = query.trim();
      if (q.isEmpty) {
        final rows = await db.query('patients',
            orderBy: 'id DESC', limit: 100);
        return rows.map(PatientModel.fromMap).toList();
      }
      final like = '%$q%';
      final rows = await db.query(
        'patients',
        where: 'name LIKE ? OR phone LIKE ? OR CAST(id AS TEXT) LIKE ?',
        whereArgs: [like, like, like],
        orderBy: 'id DESC',
        limit: 100,
      );
      return rows.map(PatientModel.fromMap).toList();
    } catch (e) {
      throw DataStoreException('تعذّر البحث: $e');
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

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
