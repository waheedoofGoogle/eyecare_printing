import 'dart:io';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/errors/app_exception.dart';
import '../data/data_models.dart';
import '../data/database_helper.dart';

/// نتيجة استيراد ملف Excel.
class ExcelImportResult {
  final int patientsAdded;
  final int patientsSkipped;
  final int examsAdded;
  final int examsSkipped;

  const ExcelImportResult({
    this.patientsAdded = 0,
    this.patientsSkipped = 0,
    this.examsAdded = 0,
    this.examsSkipped = 0,
  });

  int get totalAdded => patientsAdded + examsAdded;
}

/// خدمة النسخ الاحتياطي: تصدير SQLite → Excel والعكس.
///
/// الورقة 1 (Patients): ID | PatientCode | Name | Age | Phone | CreatedAt
/// الورقة 2 (Exams): ID | PatientID | Date | Code | RefractionJSON |
///   LensmeterJSON | Notes | CreatedAt
class ExcelService {
  ExcelService({DatabaseHelper? db}) : _db = db ?? DatabaseHelper.instance;

  final DatabaseHelper _db;

  static const patientsHeaders = [
    'ID',
    'PatientCode',
    'Name',
    'Age',
    'Phone',
    'CreatedAt',
  ];
  static const examsHeaders = [
    'ID',
    'PatientID',
    'Date',
    'Code',
    'RefractionJSON',
    'LensmeterJSON',
    'Notes',
    'CreatedAt',
  ];

  // ── تصدير ──

  /// توليد بايتات ملف النسخة الاحتياطية (.xlsx) — قابل للاختبار بدون مشاركة.
  Future<List<int>> buildBackupBytes() async {
    final patients = await _db.getAllPatients();
    final exams = await _db.getAllExams();
    if (patients.isEmpty && exams.isEmpty) throw ExcelException.noData;

    final excel = Excel.createExcel();
    try {
      _fillPatientsSheet(excel, patients);
      _fillExamsSheet(excel, exams);
      if (excel.tables.containsKey('Sheet1')) {
        excel.delete('Sheet1');
      }
    } catch (e) {
      throw ExcelException('تعذّر إنشاء ملف Excel: $e');
    }

    final bytes = excel.save();
    if (bytes == null || bytes.isEmpty) {
      throw const ExcelException('تعذّر حفظ ملف Excel.');
    }
    return bytes;
  }

  /// تصدير كل البيانات إلى ملف .xlsx ومشاركته. يرجع مسار الملف.
  Future<String> exportAndShare() async {
    final patients = await _db.getAllPatients();
    final exams = await _db.getAllExams();
    final bytes = await buildBackupBytes();

    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final path = p.join(dir.path, 'eyecare_backup_$stamp.xlsx');
    try {
      await File(path).writeAsBytes(bytes, flush: true);
    } catch (e) {
      throw ExcelException('تعذّر كتابة الملف: $e');
    }

    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile(path, name: p.basename(path))],
        text: 'نسخة احتياطية — بيانات فحص النظر '
            '(${patients.length} مريض، ${exams.length} فحص)',
      ));
    } catch (e) {
      throw ExcelException('تعذّر مشاركة الملف: $e');
    }
    return path;
  }

  void _fillPatientsSheet(Excel excel, List<PatientModel> patients) {
    final sheet = excel['Patients'];
    _appendHeader(sheet, patientsHeaders);
    for (final pt in patients) {
      sheet.appendRow([
        IntCellValue(pt.id ?? 0),
        TextCellValue(pt.code),
        TextCellValue(pt.name),
        TextCellValue(pt.age),
        TextCellValue(pt.phone),
        TextCellValue(pt.createdAt),
      ]);
    }
  }

  void _fillExamsSheet(Excel excel, List<ExamRecord> exams) {
    final sheet = excel['Exams'];
    _appendHeader(sheet, examsHeaders);
    for (final ex in exams) {
      sheet.appendRow([
        IntCellValue(ex.id ?? 0),
        IntCellValue(ex.patientId),
        TextCellValue(ex.date),
        TextCellValue(ex.code),
        TextCellValue(ex.refractionJson),
        TextCellValue(ex.lensmeterJson),
        TextCellValue(ex.notes),
        TextCellValue(ex.createdAt),
      ]);
    }
  }

  void _appendHeader(Sheet sheet, List<String> headers) {
    sheet.appendRow([for (final h in headers) TextCellValue(h)]);
    for (var i = 0; i < headers.length; i++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0),
      );
      cell.cellStyle = CellStyle(
        bold: true,
        horizontalAlign: HorizontalAlign.Center,
        backgroundColorHex: ExcelColor.fromHexString('#0B5CAD'),
        fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      );
    }
  }

  // ── استيراد ──

  /// اختيار ملف .xlsx واستعادته إلى قاعدة البيانات بدون تكرار.
  Future<ExcelImportResult> pickAndImport() async {
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
    } catch (e) {
      throw ExcelException('تعذّر فتح منتقي الملفات: $e');
    }
    if (files.isEmpty) throw ExcelException.cancelled;

    final file = files.first;
    List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (e) {
      throw ExcelException('تعذّر قراءة الملف: $e');
    }
    if (bytes.isEmpty) throw ExcelException.invalidFile;
    return importBytes(bytes);
  }

  /// استيراد من بايتات ملف Excel (قابلة للاختبار).
  Future<ExcelImportResult> importBytes(List<int> bytes) async {
    late Excel excel;
    try {
      excel = Excel.decodeBytes(bytes);
    } catch (_) {
      throw ExcelException.invalidFile;
    }

    var pAdded = 0, pSkipped = 0, eAdded = 0, eSkipped = 0;
    // خريطة: معرف المريض القديم في الملف → معرفه الجديد في القاعدة
    final idRemap = <int, int>{};

    final patientsSheet = _findSheet(excel, ['name']);
    if (patientsSheet != null) {
      final rows = patientsSheet.rows;
      _assertHeader(rows, ['name'], 'المرضى');
      // توافق قديم: ملفات النسخ قبل v2 بلا عمود PatientCode
      // (ID | Name | Age | Phone | CreatedAt).
      final headerCells =
          rows.first.map((c) => _cellText(c).toLowerCase()).toList();
      final codeIdx = headerCells.indexOf('patientcode');
      final hasCodeCol = codeIdx >= 0;
      // إزاحة الأعمدة حسب وجود عمود الكود.
      int nameIdx() => hasCodeCol ? 2 : 1;
      for (var i = 1; i < rows.length; i++) {
        final c = rows[i];
        if (_rowEmpty(c)) continue;
        final oldId = int.tryParse(_cell(c, 0)) ?? 0;
        final code = hasCodeCol
            ? _cell(c, codeIdx).trim()
            : '';
        final name = _cell(c, nameIdx()).trim();
        final age = _cell(c, nameIdx() + 1).trim();
        final phone = _cell(c, nameIdx() + 2).trim();
        final createdAt = _cell(c, nameIdx() + 3).trim().isNotEmpty
            ? _cell(c, nameIdx() + 3).trim()
            : DateTime.now().toIso8601String();
        if (name.isEmpty) {
          pSkipped++;
          continue;
        }
        // منع تكرار رقم المريض الثابت.
        if (code.isNotEmpty) {
          final codeDup = await _db.findPatientByCode(code);
          if (codeDup != null) {
            if (oldId != 0) idRemap[oldId] = codeDup.id!;
            pSkipped++;
            continue;
          }
        }
        final dup =
            await _db.findDuplicate(name: name, phone: phone);
        if (dup != null) {
          if (oldId != 0) idRemap[oldId] = dup.id!;
          pSkipped++;
          continue;
        }
        final effectiveCode =
            code.isNotEmpty ? code : (oldId != 0 ? '$oldId' : '');
        final newId = await _db.insertPatient(PatientModel(
          code: effectiveCode,
          name: name,
          age: age,
          phone: phone,
          createdAt: createdAt,
        ));
        if (oldId != 0) idRemap[oldId] = newId;
        pAdded++;
      }
    }

    final examsSheet = _findSheet(excel, ['refraction']);
    if (examsSheet != null) {
      final rows = examsSheet.rows;
      _assertHeader(rows, ['refraction'], 'الفحوصات');
      for (var i = 1; i < rows.length; i++) {
        final c = rows[i];
        if (_rowEmpty(c)) continue;
        final oldPatientId = int.tryParse(_cell(c, 1)) ?? 0;
        final patientId = idRemap[oldPatientId] ?? oldPatientId;
        if (patientId == 0) {
          eSkipped++;
          continue;
        }
        final date = _cell(c, 2).trim();
        final code = _cell(c, 3).trim();
        final refr = _cell(c, 4).trim().isNotEmpty
            ? _cell(c, 4).trim()
            : '{}';
        final lens = _cell(c, 5).trim().isNotEmpty
            ? _cell(c, 5).trim()
            : '{}';
        final notes = _cell(c, 6).trim();
        final createdAt = _cell(c, 7).trim().isNotEmpty
            ? _cell(c, 7).trim()
            : DateTime.now().toIso8601String();

        // منع تكرار الإيصال بنفس الكود
        if (code.isNotEmpty) {
          final exists = await _db.findExamByCode(code);
          if (exists != null) {
            eSkipped++;
            continue;
          }
        }
        try {
          await _db.insertExam(ExamRecord(
            patientId: patientId,
            date: date,
            code: code,
            refractionJson: refr,
            lensmeterJson: lens,
            notes: notes,
            createdAt: createdAt,
          ));
          eAdded++;
        } catch (_) {
          // مريض محذوف (FK) أو صف تالف → تخطٍّ آمن
          eSkipped++;
        }
      }
    }

    if (patientsSheet == null && examsSheet == null) {
      throw ExcelException.invalidColumns;
    }
    return ExcelImportResult(
      patientsAdded: pAdded,
      patientsSkipped: pSkipped,
      examsAdded: eAdded,
      examsSkipped: eSkipped,
    );
  }

  Sheet? _findSheet(Excel excel, List<String> keywords) {
    for (final name in excel.tables.keys) {
      final sheet = excel.tables[name];
      if (sheet == null || sheet.rows.isEmpty) continue;
      final header =
          sheet.rows.first.map((c) => _cellText(c).toLowerCase()).join(' ');
      if (keywords.every(header.contains)) return sheet;
    }
    return null;
  }

  void _assertHeader(
      List<List<Data?>> rows, List<String> keywords, String sheetName) {
    if (rows.isEmpty) throw ExcelException.invalidColumns;
    final header =
        rows.first.map((c) => _cellText(c).toLowerCase()).join(' ');
    if (!keywords.every(header.contains)) {
      throw ExcelException(
          'أعمدة ورقة $sheetName غير مطابقة للصيغة المطلوبة.');
    }
  }

  bool _rowEmpty(List<Data?> row) =>
      row.every((c) => _cellText(c).trim().isEmpty);

  String _cell(List<Data?> row, int i) =>
      i < row.length ? _cellText(row[i]) : '';

  String _cellText(Data? cell) {
    final v = cell?.value;
    if (v == null) return '';
    return v.toString();
  }
}
