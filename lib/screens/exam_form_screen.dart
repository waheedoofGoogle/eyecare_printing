import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../data/data_models.dart';
import '../data/database_helper.dart';
import '../domain/ocr/ocr_value_parser.dart';
import '../domain/optics/optical_calculations.dart';
import '../models/eye_exam_model.dart';
import '../services/ocr_service.dart';
import '../services/receipt_pdf_service.dart';
import '../theme/app_theme.dart';
import '../widgets/quick_optics_field.dart';

class ExamFormScreen extends StatefulWidget {
  /// فتح فحص محفوظ لإعادة طباعته أو تعديله.
  final EyeExamModel? initialExam;
  final int? patientId;
  final int? examId;

  /// تعبئة مسبقة لفحص جديد لمريض موجود (من شاشة السجل).
  /// ينقل الاسم/العمر/الهاتف/رقم المريض، وتبقى خانات الفحص فارغة ورقم الفحص يدوي فارغ.
  final PatientModel? prefillPatient;

  const ExamFormScreen({
    super.key,
    this.initialExam,
    this.patientId,
    this.examId,
    this.prefillPatient,
  });

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _patientCodeCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final Map<String, TextEditingController> _c = {};
  final Map<String, FocusNode> _f = {};
  final List<String> _order = [];

  final OcrService _ocr = OcrService();
  bool _printing = false;
  bool _saving = false;
  String? _scanningSection;
  int? _patientId;
  int? _examId;
  DateTime _date = DateTime.now();
  PrintPosition _printPosition = PrintPosition.top;

  /// لقطة الحالة النظيفة (آخر حفظ / فتح / إيصال جديد) لمقارنة التعديلات.
  Map<String, String> _initialSnapshot = {};
  /// طُبع بعد آخر تعديل؟ الطباعة تُغني عن تنبيه الحفظ حتى التعديل التالي.
  bool _wasPrinted = false;

  /// هل الشاشة مفتوحة من داخل ملف مريض؟ (فحص جديد أو تعديل)
  /// في هذه الحالة بيانات المريض مقفلة والفحص ينتمي له،
  /// وحقل رقم الفحص يعني رقم الإيصال/الزيارة فقط وليس رقم المريض.
  bool get _lockedToPatient =>
      widget.prefillPatient != null || widget.patientId != null;

  @override
  void initState() {
    super.initState();
    _registerAll();
    _patientId = widget.patientId ?? widget.prefillPatient?.id;
    _examId = widget.examId;
    if (widget.initialExam != null) {
      _loadInitial(widget.initialExam!);
    } else if (widget.prefillPatient != null) {
      _loadPrefill(widget.prefillPatient!);
      _ensureUniqueExamCode();
    } else {
      _initManualValues();
      _ensureUniqueExamCode();
    }
    // عند الفتح برقم مريض داخلي فقط (تعديل فحص): اجلب رقم المريض الثابت.
    if (_patientCodeCtrl.text.isEmpty && _patientId != null) {
      _loadPatientCode();
    }
    _nameCtrl.addListener(_refresh);
    _ageCtrl.addListener(_refresh);
    _phoneCtrl.addListener(_refresh);
    _patientCodeCtrl.addListener(_refresh);
    _idCtrl.addListener(_refresh);
    _dateCtrl.addListener(_refresh);
    _notesCtrl.addListener(_refresh);
    for (final ctrl in _c.values) {
      ctrl.addListener(_refresh);
    }
    _syncSnapshot();
  }

  Future<void> _loadPatientCode() async {
    final pid = _patientId;
    if (pid == null) return;
    try {
      final p = await DatabaseHelper.instance.getPatientById(pid);
      if (!mounted || p == null) return;
      setState(() => _patientCodeCtrl.text = p.code);
      // تعبئة آلية للأصل — ليست تعديلاً من المستخدم.
      _syncKey('patientCode', p.code);
    } catch (_) {}
  }

  void _loadPrefill(PatientModel p) {
    _nameCtrl.text = p.name;
    _ageCtrl.text = p.age;
    _phoneCtrl.text = p.phone;
    _patientCodeCtrl.text = p.code;
    _initManualValues(keepPatientCode: true);
  }

  void _loadInitial(EyeExamModel e) {
    _nameCtrl.text = e.patientName;
    _ageCtrl.text = e.age;
    _phoneCtrl.text = e.phone;
    _patientCodeCtrl.text = e.patientCode;
    _idCtrl.text = e.id;
    _dateCtrl.text = e.date;
    _notesCtrl.text = e.notes;
    void put(String key, Map<String, String> m) {
      for (final entry in m.entries) {
        final ctrl = _c['${key}_${entry.key}'];
        if (ctrl != null) ctrl.text = entry.value;
      }
    }

    put('before_OD', e.refractionBeforeOD);
    put('before_OS', e.refractionBeforeOS);
    put('after_OD', e.refractionAfterOD);
    put('after_OS', e.refractionAfterOS);
    put('kerato_OD', e.keratoOD);
    put('kerato_OS', e.keratoOS);
    put('best_OD', e.bestCorrOD);
    put('best_OS', e.bestCorrOS);
    put('lens_OD', e.autoLensOD);
    put('lens_OS', e.autoLensOS);
    // توافق قديم: إن كان الأرشيف يحوي top/bottom فقط، اعرضها في الجداول الجديدة.
    if ((_c['best_OD_BcVA']?.text ?? '').isEmpty) {
      _c['best_OD_BcVA']!.text = e.lensMeterBottomOD['CVA'] ?? '';
      _c['best_OS_BcVA']!.text = e.lensMeterBottomOS['CVA'] ?? '';
    }
    if ((_c['best_OD_VA']?.text ?? '').isEmpty) {
      _c['best_OD_VA']!.text =
          e.bestCorrOD['VA'] ?? e.lensMeterBottomOD['VA'] ?? '';
      _c['best_OS_VA']!.text =
          e.bestCorrOS['VA'] ?? e.lensMeterBottomOS['VA'] ?? '';
    }
    final d = DateTime.tryParse(e.date);
    if (d != null) _date = d;
  }

  void _refresh() {
    // أي تعديل بعد الطباعة يعيد تفعيل تنبيه الحفظ عند الخروج.
    if (_wasPrinted) _wasPrinted = false;
    if (mounted) setState(() {});
  }

  // ── تتبع التعديلات غير المحفوظة ──

  /// الحالة الحالية لكل الحقول النصية (بيانات + فحص).
  Map<String, String> _currentState() {
    final m = <String, String>{
      'name': _nameCtrl.text,
      'age': _ageCtrl.text,
      'phone': _phoneCtrl.text,
      'patientCode': _patientCodeCtrl.text,
      'examId': _idCtrl.text,
      'date': _dateCtrl.text,
      'notes': _notesCtrl.text,
    };
    for (final e in _c.entries) {
      m['c_${e.key}'] = e.value.text;
    }
    return m;
  }

  /// حفظ اللقطة المرجعية كاملة (فتح / حفظ ناجح / إيصال جديد).
  void _syncSnapshot() {
    _initialSnapshot = _currentState();
    _wasPrinted = false;
  }

  /// مزامنة مفتاح واحد فقط (للتعبئة الآلية اللاحقة للفتح: رقم المريض/الفحص).
  void _syncKey(String key, String value) {
    _initialSnapshot[key] = value;
  }

  /// هل توجد تعديلات منذ آخر لقطة؟
  bool get _isDirty {
    final cur = _currentState();
    if (cur.length != _initialSnapshot.length) return true;
    for (final e in cur.entries) {
      if (_initialSnapshot[e.key] != e.value) return true;
    }
    return false;
  }

  /// هل يجب تأكيد الحفظ عند الخروج؟ (تعديلات + لم تُطبع بعد آخر تعديل)
  bool get _shouldConfirmExit => _isDirty && !_wasPrinted;

  /// اعتراض زر الرجوع (نظام / AppBar) عند وجود تعديلات غير محفوظة.
  Future<void> _onPopInvoked(bool didPop, Object? result) async {
    if (didPop) return;
    if (!_shouldConfirmExit || _saving || _printing) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حفظ التعديلات؟'),
        content: const Text(
          'توجد تعديلات غير محفوظة. هل تريد الحفظ قبل الخروج؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('خروج بدون حفظ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'discard') {
      Navigator.of(context).pop();
    } else if (choice == 'save') {
      final ok = await _saveToArchive(popOnLocked: false);
      if (ok && mounted) {
        Navigator.of(context).pop(_lockedToPatient ? true : null);
      }
    }
    // إغلاق الديالوج خارج أزراره = البقاء في الشاشة (لا شيء).
  }

  void _reg(String key) {
    _c[key] = TextEditingController();
    _f[key] = FocusNode();
    _order.add(key);
  }

  void _registerAll() {
    // Refraction Result: Before / After × OD/OS × SPH,CYL,Axis
    for (final sec in ['before', 'after']) {
      for (final eye in ['OD', 'OS']) {
        for (final k in ['SPH', 'CYL', 'Axis']) {
          _reg('${sec}_${eye}_$k');
        }
      }
    }
    // Keratometer: OD/OS × R1,R1Ax,R2,R2Ax,CYL,CYLAx
    for (final eye in ['OD', 'OS']) {
      for (final k in ['R1', 'R1Ax', 'R2', 'R2Ax', 'CYL', 'CYLAx']) {
        _reg('kerato_${eye}_$k');
      }
    }
    // Best Correction: OD/OS × VA,BcVA,SPH,CYL,Axis
    // يُدخل VA و BcVA في خانتين منفصلتين لكن يُعرضان في عمود واحد.
    for (final eye in ['OD', 'OS']) {
      for (final k in ['VA', 'BcVA', 'SPH', 'CYL', 'Axis']) {
        _reg('best_${eye}_$k');
      }
    }
    // Auto lens meter: OD/OS × SPH,CYL,Axis,ADD
    for (final eye in ['OD', 'OS']) {
      for (final k in ['SPH', 'CYL', 'Axis', 'ADD']) {
        _reg('lens_${eye}_$k');
      }
    }
  }

  /// القيم الابتدائية للفحص الجديد: التاريخ + رقم فحص عشوائي قابل للتعديل.
  /// رقم المريض (ID FOR SICK) إجباري أيضاً ويُحفظ في بيانات المريض.
  void _initManualValues({bool keepPatientCode = false}) {
    _date = DateTime.now();
    _dateCtrl.text = DateFormat('yyyy/MM/dd').format(_date);
    _idCtrl.text = _randomExamCode();
    if (!keepPatientCode) _patientCodeCtrl.clear();
  }

  /// رقم فحص عشوائي من 6 أرقام — قابل للتعديل يدوياً.
  String _randomExamCode() {
    final r = math.Random();
    return (100000 + r.nextInt(900000)).toString();
  }

  /// يتأكد أن الرقم العشوائي غير مستخدم مسبقاً، ويعيد التوليد عند التكرار.
  Future<void> _ensureUniqueExamCode() async {
    if (_examId != null) {
      _syncKey('examId', _idCtrl.text);
      return; // تعديل فحص موجود: لا تغيّر رقمه.
    }
    for (var i = 0; i < 5; i++) {
      final code = _idCtrl.text.trim();
      if (code.isEmpty) {
        _idCtrl.text = _randomExamCode();
        continue;
      }
      try {
        final exists =
            await DatabaseHelper.instance.findExamByCode(code);
        if (exists == null) break;
        _idCtrl.text = _randomExamCode();
      } catch (_) {
        break;
      }
    }
    // الرقم النهائي (عشوائي/مضمون الفرادة) جزء من الحالة النظيفة.
    _syncKey('examId', _idCtrl.text);
    if (mounted) setState(() {});
  }

  /// زر النرد: توليد رقم عشوائي جديد للحقل (يبقى قابلاً للتعديل اليدوي).
  Future<void> _regenerateExamCode() async {
    setState(() => _idCtrl.text = _randomExamCode());
    await _ensureUniqueExamCode();
  }

  Future<void> _newReceipt() async {
    final hasData =
        _nameCtrl.text.trim().isNotEmpty ||
        _patientCodeCtrl.text.trim().isNotEmpty ||
        _idCtrl.text.trim().isNotEmpty ||
        _c.values.any((e) => e.text.trim().isNotEmpty);
    if (hasData) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('فحص جديد؟'),
          content: const Text('سيتم مسح بيانات الفحص الحالي.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('جديد'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() {
      // في وضع المريض المقفل: نحتفظ ببيانات المريض وارتباطه،
      // نمسح فقط خانات الفحص ورقم الفحص والتاريخ والملاحظات.
      final keepPatient = _lockedToPatient;
      if (!keepPatient) {
        _nameCtrl.clear();
        _ageCtrl.clear();
        _phoneCtrl.clear();
        _patientCodeCtrl.clear();
      }
      _notesCtrl.clear();
      _idCtrl.text = _randomExamCode();
      for (final ctrl in _c.values) {
        ctrl.clear();
      }
      // فكّ الارتباط بسجل الفحص السابق فقط؛ ارتباط المريض يبقى إن كان مقفلاً.
      _examId = null;
      if (!keepPatient) _patientId = null;
      _date = DateTime.now();
      _dateCtrl.text = DateFormat('yyyy/MM/dd').format(_date);
    });
    // الحالة الممسوحة هي المرجع الجديد — لا تنبيه عند الخروج بعدها.
    _syncSnapshot();
    _ensureUniqueExamCode();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('فحص جديد — تم توليد رقم فحص عشوائي (قابل للتعديل)'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked != null) {
      setState(() {
        _date = picked;
        _dateCtrl.text = DateFormat('yyyy/MM/dd').format(picked);
      });
    }
  }

  void _quickFill() {
    setState(() {
      for (final eye in ['OD', 'OS']) {
        for (final k in ['SPH', 'CYL', 'Axis']) {
          _c['best_${eye}_$k']!.text = _c['after_${eye}_$k']!.text;
          _c['lens_${eye}_$k']!.text = _c['after_${eye}_$k']!.text;
        }
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم نسخ قيم After إلى Best و Lens Meter — وفّرت ~20 ثانية',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _clearKeys(List<String> keys) {
    setState(() {
      for (final k in keys) {
        _c[k]?.clear();
      }
    });
  }

  void _swapEyes(List<String> odKeys, List<String> osKeys) {
    setState(() {
      for (var i = 0; i < odKeys.length; i++) {
        final tmp = _c[odKeys[i]]!.text;
        _c[odKeys[i]]!.text = _c[osKeys[i]]!.text;
        _c[osKeys[i]]!.text = tmp;
      }
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('تم تبديل OD ⇄ OS')));
  }

  // ── المسح الضوئي (OCR) ──

  /// عرض اختيار المصدر ثم المسح وتوزيع القيم على قسم محدد.
  Future<void> _scanSection(String prefix, String sectionTitle) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'مسح $sectionTitle — مصدر الصورة',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('التقاط صورة بالكاميرا'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('اختيار من المعرض'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _scanningSection = prefix);
    try {
      final result = await _ocr.scan(source: source);
      if (!mounted) return;
      final applied = _applyOcr(prefix, result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم مسح $sectionTitle: OD ${result.values.od.filledCount} قيمة '
            '• OS ${result.values.os.filledCount} قيمة ($applied حقل)',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('خطأ غير متوقع في المسح: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _scanningSection = null);
    }
  }

  /// توزيع قيم OD/OS المستخرجة على خانات القسم. يرجع عدد الخانات الممتلئة.
  int _applyOcr(String prefix, OcrScanResult result) {
    var applied = 0;
    setState(() {
      void fill(String eye, OcrEyeValues vals) {
        void put(String field, String value) {
          if (value.isEmpty) return;
          final ctrl = _c['${prefix}_${eye}_$field'];
          if (ctrl == null) return;
          ctrl.text = value;
          applied++;
        }

        if (prefix == 'kerato') {
          // جهاز القرنية لا يعطي SPH؛ نملأ الأسطوانة ومحورها فقط.
          put('CYL', vals.cyl);
          put('CYLAx', vals.axis);
        } else {
          put('SPH', vals.sph);
          put('CYL', vals.cyl);
          put('Axis', vals.axis);
        }
      }

      fill('OD', result.values.od);
      fill('OS', result.values.os);
    });
    return applied;
  }

  // ── الحفظ في الأرشفة (SQLite) ──

  /// زر الحفظ: يحفظ ويخرج تلقائياً في الوضع المقفل من ملف مريض.
  /// يرجع `true` عند النجاح و `false` عند الفشل (تحقق/تكرار/استثناء).
  Future<bool> _saveToArchive({bool popOnLocked = true}) async {
    final ok = await _persistExam();
    // عند الفتح من ملف مريض: ارجع لتُحدَّث قائمة الفحوصات.
    if (ok && _lockedToPatient && popOnLocked && mounted) {
      Navigator.of(context).pop(true);
    }
    return ok;
  }

  /// منطق الحفظ الفعلي في الأرشفة بدون خروج — مشترك بين زر الحفظ
  /// والطباعة (الطباعة تحفظ أولاً تلقائياً) وديالوج الخروج.
  Future<bool> _persistExam() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل اسم المريض قبل الحفظ'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
    final code = _idCtrl.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل رقم الفحص يدوياً — الحقل إجباري'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFFB00020),
        ),
      );
      return false;
    }
    final patientCode = _patientCodeCtrl.text.trim();
    if (patientCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل ID FOR SICK (رقم المريض) — الحقل إجباري'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFFB00020),
        ),
      );
      return false;
    }
    setState(() => _saving = true);
    try {
      final db = DatabaseHelper.instance;
      // منع تكرار رقم الفحص اليدوي (code الفحص وليس رقم المريض).
      final existing = await db.findExamByCode(code);
      if (existing != null && existing.id != _examId) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'رقم الفحص "$code" مستخدم مسبقاً — أدخل رقماً مختلفاً',
              ),
              backgroundColor: Colors.red.shade700,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return false;
      }
      // منع تكرار رقم المريض الثابت (ID FOR SICK) لمريض آخر.
      final codeOwner = await db.findPatientByCode(patientCode);
      final phone = _phoneCtrl.text.trim();
      final now = DateTime.now().toIso8601String();

      // 1) مريض: موجود مسبقاً أم جديد؟
      var pid = _patientId;
      if (pid == null) {
        final dup = await db.findDuplicate(name: name, phone: phone);
        if (dup != null) {
          if (dup.code.isNotEmpty && dup.code != patientCode) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'هذا المريض مسجل برقم ${dup.code} — استخدم رقمه نفسه',
                  ),
                  backgroundColor: Colors.red.shade700,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
            return false;
          }
          pid = dup.id!;
          // ترقية سجل قديم بلا رقم: احفظ الرقم الجديد فيه.
          if (dup.code.isEmpty) {
            await db.updatePatient(
              PatientModel(
                id: dup.id,
                code: patientCode,
                name: name,
                age: _ageCtrl.text.trim(),
                phone: phone,
                createdAt: dup.createdAt,
              ),
            );
          }
        } else {
          if (codeOwner != null) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'رقم المريض "$patientCode" مستخدم للمريض "${codeOwner.name}" — أدخل رقماً مختلفاً',
                  ),
                  backgroundColor: Colors.red.shade700,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
            return false;
          }
          pid = await db.insertPatient(
            PatientModel(
              code: patientCode,
              name: name,
              age: _ageCtrl.text.trim(),
              phone: phone,
              createdAt: now,
            ),
          );
        }
      } else {
        if (codeOwner != null && codeOwner.id != pid) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                    'رقم المريض "$patientCode" مستخدم للمريض "${codeOwner.name}" — أدخل رقماً مختلفاً',
                  ),
                  backgroundColor: Colors.red.shade700,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
            return false;
          }
        await db.updatePatient(
          PatientModel(
            id: pid,
            code: patientCode,
            name: name,
            age: _ageCtrl.text.trim(),
            phone: phone,
            createdAt: now,
          ),
        );
      }

      // 2) فحص: جديد أو تعديل
      final exam = _collect();
      final refr = {
        'beforeOD': exam.refractionBeforeOD,
        'beforeOS': exam.refractionBeforeOS,
        'afterOD': exam.refractionAfterOD,
        'afterOS': exam.refractionAfterOS,
        'keratoOD': exam.keratoOD,
        'keratoOS': exam.keratoOS,
        'bestOD': exam.bestCorrOD,
        'bestOS': exam.bestCorrOS,
      };
      final lens = {
        'autoOD': exam.autoLensOD,
        'autoOS': exam.autoLensOS,
        // مرايا توافقية للسجلات القديمة (top/bottom)
        'topOD': exam.lensMeterTopOD,
        'topOS': exam.lensMeterTopOS,
        'bottomOD': exam.lensMeterBottomOD,
        'bottomOS': exam.lensMeterBottomOS,
      };
      final record = ExamRecord(
        id: _examId,
        patientId: pid,
        date: exam.date,
        code: exam.id,
        refractionJson: jsonEncode(refr),
        lensmeterJson: jsonEncode(lens),
        notes: _notesCtrl.text.trim(),
        createdAt: now,
      );
      if (_examId == null) {
        _examId = await db.insertExam(record);
      } else {
        await db.updateExam(record);
      }
      _patientId = pid;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم حفظ فحص $code للمريض $name (ID $patientCode)'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      // المحفوظ هو المرجع النظيف الجديد — لا تنبيه عند الخروج بعده.
      _syncSnapshot();
      return true;
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
      return false;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ في الحفظ: $e')));
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  EyeExamModel _collect() {
    // توحيد الرموز المقصودة: كل صيغ الشخطة → `-`، وكل صيغ × → `×`
    // (للرؤية فقط). الفارغ يبقى فارغاً والأرقام لا تُمس.
    String g(String k) {
      var t = _c[k]?.text.trim() ?? '';
      if (t.isEmpty) return '';
      t = t.replaceAll('–', '-').replaceAll('—', '-').replaceAll('−', '-');
      if (RegExp(r'^[-]+$').hasMatch(t)) return '-';
      if (k.startsWith('best_') &&
          (t == 'x' || t == 'X' || t == '✕' || t == '×')) {
        return '×';
      }
      return t;
    }
    Map<String, String> refrOf(String sec, String eye) => {
      'SPH': g('${sec}_${eye}_SPH'),
      'CYL': g('${sec}_${eye}_CYL'),
      'Axis': g('${sec}_${eye}_Axis'),
    };
    final bestOD = {
      'VA': g('best_OD_VA'),
      'BcVA': g('best_OD_BcVA'),
      'SPH': g('best_OD_SPH'),
      'CYL': g('best_OD_CYL'),
      'Axis': g('best_OD_Axis'),
    };
    final bestOS = {
      'VA': g('best_OS_VA'),
      'BcVA': g('best_OS_BcVA'),
      'SPH': g('best_OS_SPH'),
      'CYL': g('best_OS_CYL'),
      'Axis': g('best_OS_Axis'),
    };
    final autoOD = {
      'SPH': g('lens_OD_SPH'),
      'CYL': g('lens_OD_CYL'),
      'Axis': g('lens_OD_Axis'),
      'ADD': g('lens_OD_ADD'),
    };
    final autoOS = {
      'SPH': g('lens_OS_SPH'),
      'CYL': g('lens_OS_CYL'),
      'Axis': g('lens_OS_Axis'),
      'ADD': g('lens_OS_ADD'),
    };
    return EyeExamModel(
      patientName: _nameCtrl.text.trim(),
      age: _ageCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      patientCode: _patientCodeCtrl.text.trim(),
      id: _idCtrl.text.trim(),
      date: _dateCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      refractionBeforeOD: refrOf('before', 'OD'),
      refractionBeforeOS: refrOf('before', 'OS'),
      refractionAfterOD: refrOf('after', 'OD'),
      refractionAfterOS: refrOf('after', 'OS'),
      keratoOD: {
        'R1': g('kerato_OD_R1'),
        'R1Ax': g('kerato_OD_R1Ax'),
        'R2': g('kerato_OD_R2'),
        'R2Ax': g('kerato_OD_R2Ax'),
        'CYL': g('kerato_OD_CYL'),
        'CYLAx': g('kerato_OD_CYLAx'),
      },
      keratoOS: {
        'R1': g('kerato_OS_R1'),
        'R1Ax': g('kerato_OS_R1Ax'),
        'R2': g('kerato_OS_R2'),
        'R2Ax': g('kerato_OS_R2Ax'),
        'CYL': g('kerato_OS_CYL'),
        'CYLAx': g('kerato_OS_CYLAx'),
      },
      bestCorrOD: bestOD,
      bestCorrOS: bestOS,
      autoLensOD: autoOD,
      autoLensOS: autoOS,
      // مرايا توافقية للأرشيف القديم
      lensMeterTopOD: {
        'SPH': autoOD['SPH']!,
        'CYL': autoOD['CYL']!,
        'Axis': autoOD['Axis']!,
      },
      lensMeterTopOS: {
        'SPH': autoOS['SPH']!,
        'CYL': autoOS['CYL']!,
        'Axis': autoOS['Axis']!,
      },
      lensMeterBottomOD: {
        'VA': bestOD['VA']!,
        'CVA': bestOD['BcVA']!,
        'SPH': bestOD['SPH']!,
        'CYL': bestOD['CYL']!,
        'Axis': bestOD['Axis']!,
      },
      lensMeterBottomOS: {
        'VA': bestOS['VA']!,
        'CVA': bestOS['BcVA']!,
        'SPH': bestOS['SPH']!,
        'CYL': bestOS['CYL']!,
        'Axis': bestOS['Axis']!,
      },
    );
  }

  /// الطباعة تحفظ الفحص في الأرشفة أولاً تلقائياً (نفس تحققات زر
  /// الحفظ) ثم تطبع — فلا تضيع التعديلات بعد الطباعة.
  Future<void> _print() async {
    setState(() => _printing = true);
    try {
      final saved = await _persistExam();
      if (!saved) return;
      await ReceiptPdfService.printReceiptPage(
        _collect(),
        position: _printPosition,
      );
      // طباعة ناجحة تُغني عن تنبيه الحفظ حتى التعديل التالي.
      if (mounted) setState(() => _wasPrinted = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ في الطباعة: $e')));
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  FocusNode? _nextOf(String key) {
    final i = _order.indexOf(key);
    if (i >= 0 && i + 1 < _order.length) return _f[_order[i + 1]];
    return null;
  }

  int get _filledCount =>
      _c.values.where((e) => e.text.trim().isNotEmpty).length;

  int get _totalCount => _order.length;

  double get _progress => _totalCount == 0 ? 0 : _filledCount / _totalCount;

  bool _eyeDone(List<String> keys) =>
      keys.every((k) => (_c[k]?.text.trim().isNotEmpty ?? false));

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    _patientCodeCtrl.dispose();
    _idCtrl.dispose();
    _dateCtrl.dispose();
    _notesCtrl.dispose();
    for (final c in _c.values) {
      c.dispose();
    }
    for (final f in _f.values) {
      f.dispose();
    }
    _ocr.dispose();
    super.dispose();
  }

  // ═══════════════ البناء ═══════════════

  @override
  Widget build(BuildContext context) {
    final lockedName = _lockedToPatient ? _nameCtrl.text.trim() : null;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      // تأكيد الحفظ عند الخروج مع تعديلات غير محفوظة (زر الرجوع/النظام).
      child: PopScope(
        canPop: !_shouldConfirmExit && !_saving,
        onPopInvokedWithResult: _onPopInvoked,
        child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_lockedToPatient && lockedName != null && lockedName.isNotEmpty
                  ? 'فحص جديد — $lockedName'
                  : _examId != null
                      ? 'تعديل الفحص'
                      : 'فحص النظر'),
              const Text(
                'ID FOR SICK = رقم المريض الثابت • رقم الفحص لكل زيارة',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'إيصال جديد',
              onPressed: _newReceipt,
              icon: const Icon(Icons.fiber_new_outlined),
            ),
            IconButton(
              tooltip: 'طباعة',
              onPressed: _printing ? null : _print,
              icon: const Icon(Icons.print_outlined),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Builder(
              builder: (ctx) {
                final compact = MediaQuery.sizeOf(ctx).width < 600;
                // عمود ثابت: محتوى قابل للتمرير ثم شريط الأزرار بعده،
                // فلا تمر أي خانة خلف زر الطباعة أبداً.
                return Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 10 : 14,
                          compact ? 10 : 14,
                          compact ? 10 : 14,
                          compact ? 12 : 16,
                        ),
                        child: Column(
                          children: [
                            _heroCard(),
                            const SizedBox(height: 12),
                            _patientCard(),
                            const SizedBox(height: 12),
                            _examCard(),
                            const SizedBox(height: 12),
                            _infoBanner(),
                            const SizedBox(height: 12),
                            // الصف العلوي: Refraction Result + Keratometer (مطابق لشبكة PDF)
                            LayoutBuilder(
                              builder: (ctx, cons) {
                                final wide = cons.maxWidth > 700;
                                final refraction = _refractionResultCard();
                                final kerato = _keratoCard();
                                if (!wide) {
                                  return Column(
                                    children: [
                                      refraction,
                                      const SizedBox(height: 12),
                                      kerato,
                                    ],
                                  );
                                }
                                return Directionality(
                                  textDirection: ui.TextDirection.ltr,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: refraction),
                                      const SizedBox(width: 12),
                                      Expanded(child: kerato),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            // الصف السفلي: Best Correction + Auto Lens Meter
                            LayoutBuilder(
                              builder: (ctx, cons) {
                                final wide = cons.maxWidth > 700;
                                final best = _bestCard();
                                final lens = _autoLensCard();
                                if (!wide) {
                                  return Column(
                                    children: [
                                      best,
                                      const SizedBox(height: 12),
                                      lens,
                                    ],
                                  );
                                }
                                return Directionality(
                                  textDirection: ui.TextDirection.ltr,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: best),
                                      const SizedBox(width: 12),
                                      Expanded(child: lens),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    _bottomBar(),
                  ],
                );
              },
            ),
          ),
        ),
        ),
      ),
    );
  }

  // ── البطل: ملخص + تقدم ──

  Widget _heroCard() {
    final name = _nameCtrl.text.trim();
    final initial = name.isNotEmpty ? name.characters.first : '◉';
    final pct = (_progress * 100).round();
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF083E75), Color(0xFF0B5CAD), Color(0xFF009688)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.3),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: compact ? 44 : 52,
                height: compact ? 44 : 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54),
                ),
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: compact ? 18 : 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'إيصال جديد' : name,
                      style: TextStyle(
                        fontSize: compact ? 15 : 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _heroChip(
                          Icons.badge_outlined,
                          _patientCodeCtrl.text.isEmpty
                              ? 'ID FOR SICK …'
                              : 'ID ${_patientCodeCtrl.text}',
                        ),
                        _heroChip(
                          Icons.receipt_long_outlined,
                          _idCtrl.text.isEmpty
                              ? 'فحص …'
                              : 'فحص ${_idCtrl.text}',
                        ),
                        InkWell(
                          onTap: _pickDate,
                          child: _heroChip(
                            Icons.calendar_today_outlined,
                            _dateCtrl.text.isEmpty ? 'التاريخ' : _dateCtrl.text,
                          ),
                        ),
                        if (_ageCtrl.text.trim().isNotEmpty)
                          _heroChip(
                            Icons.cake_outlined,
                            'العمر ${_ageCtrl.text.trim()}',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _progressRing(pct, compact),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 8,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'اكتمال الإدخال $_filledCount/$_totalCount',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              Text(
                '$pct%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroChip(IconData icon, String text) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 11 : 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: compact ? 10 : 11.5,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressRing(int pct, bool compact) {
    final ready = _nameCtrl.text.trim().isNotEmpty && pct > 0;
    final size = compact ? 46.0 : 56.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: _progress,
            strokeWidth: 6,
            backgroundColor: Colors.white24,
            valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
          ),
          Icon(
            ready ? Icons.check_rounded : Icons.edit_outlined,
            color: Colors.white,
            size: compact ? 19 : 22,
          ),
        ],
      ),
    );
  }

  // ── بيانات المريض ──

  Widget _patientCard() {
    final locked = _lockedToPatient;
    final nameField = TextField(
      controller: _nameCtrl,
      readOnly: locked,
      enabled: !locked,
      textInputAction: TextInputAction.next,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        labelText: locked ? 'المريض (من ملفه — مقفل)' : 'اسم المريض *',
        hintText: 'مثال: محمد أحمد',
        prefixIcon: Icon(locked ? Icons.lock_outline : Icons.person_outline),
        suffixIcon: !locked && _nameCtrl.text.isNotEmpty
            ? IconButton(
                tooltip: 'مسح',
                icon: const Icon(Icons.clear_rounded, size: 18),
                onPressed: () => setState(() => _nameCtrl.clear()),
              )
            : null,
      ),
    );
    final ageField = TextField(
      controller: _ageCtrl,
      readOnly: locked,
      enabled: !locked,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(
        labelText: 'العمر (سنوات)',
        hintText: 'مثال: 30',
        prefixIcon: Icon(Icons.cake_outlined),
      ),
    );
    final phoneField = TextField(
      controller: _phoneCtrl,
      readOnly: locked,
      enabled: !locked,
      keyboardType: const TextInputType.numberWithOptions(signed: false),
      decoration: const InputDecoration(
        labelText: 'الهاتف',
        hintText: '07xxxxxxxx',
        prefixIcon: Icon(Icons.phone_outlined),
      ),
    );
    final patientCodeField = TextField(
      controller: _patientCodeCtrl,
      readOnly: locked,
      enabled: !locked,
      autofocus: false,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.next,
      style: const TextStyle(fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        labelText: 'ID FOR SICK *',
        hintText: locked ? '' : 'رقم المريض الثابت',
        prefixIcon:
            Icon(locked ? Icons.lock_outline : Icons.badge_outlined),
        errorText:
            _patientCodeCtrl.text.trim().isEmpty ? 'إجباري' : null,
        suffixIcon: !locked && _patientCodeCtrl.text.isNotEmpty
            ? IconButton(
                tooltip: 'مسح',
                icon: const Icon(Icons.clear_rounded, size: 18),
                onPressed: () =>
                    setState(() => _patientCodeCtrl.clear()),
              )
            : null,
      ),
    );
    const gap = SizedBox(height: 10);

    return _sectionCard(
      icon: Icons.person_outline_rounded,
      tint: AppTheme.primary,
      title: 'بيانات المريض',
      subtitle: locked
          ? 'من ملف المريض — مقفلة'
          : 'الاسم والعمر والهاتف وID FOR SICK',
      children: [
        nameField,
        gap,
        // العمر في سطر مستقل كامل ليكون واضحاً.
        ageField,
        gap,
        phoneField,
        gap,
        patientCodeField,
      ],
    );
  }

  /// قسم الفحص: رقم الفحص في سطر خاص مستقل (بدون autofocus)،
  /// ثم التاريخ والملاحظات في سطر ثانٍ — أسفل قسم بيانات المريض مباشرة.
  Widget _examCard() {
    final idField = TextField(
      controller: _idCtrl,
      autofocus: false,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      style: const TextStyle(fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        labelText: 'رقم الفحص *',
        hintText: 'رقم عشوائي — يمكن تعديله',
        prefixIcon: const Icon(Icons.receipt_long_outlined),
        errorText: _idCtrl.text.trim().isEmpty ? 'إجباري' : null,
        suffixIcon: SizedBox(
          width: 96,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'توليد رقم عشوائي جديد',
                icon: const Icon(Icons.casino_outlined, size: 20),
                onPressed: _regenerateExamCode,
              ),
              if (_idCtrl.text.isNotEmpty)
                IconButton(
                  tooltip: 'مسح',
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: () => setState(() => _idCtrl.clear()),
                ),
            ],
          ),
        ),
      ),
    );
    final dateField = TextField(
      controller: _dateCtrl,
      readOnly: true,
      onTap: _pickDate,
      decoration: const InputDecoration(
        labelText: 'التاريخ',
        prefixIcon: Icon(Icons.calendar_today_outlined),
      ),
    );
    final notesField = TextField(
      controller: _notesCtrl,
      maxLines: 1,
      decoration: const InputDecoration(
        labelText: 'ملاحظات (اختياري)',
        hintText: 'ملاحظة سريرية قصيرة',
        prefixIcon: Icon(Icons.notes_outlined),
      ),
    );
    const gap = SizedBox(height: 10);

    return _sectionCard(
      icon: Icons.receipt_long_outlined,
      tint: AppTheme.teal,
      title: 'بيانات الفحص',
      subtitle: 'رقم الفحص لكل زيارة — في سطر خاص',
      children: [
        // رقم الفحص في سطر خاص مستقل بكامل العرض.
        idField,
        gap,
        LayoutBuilder(
          builder: (ctx, cons) {
            if (cons.maxWidth < 560) {
              return Column(
                children: [
                  dateField,
                  gap,
                  notesField,
                ],
              );
            }
            return Row(
              children: [
                SizedBox(width: 150, child: dateField),
                const SizedBox(width: 10),
                Expanded(child: notesField),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _infoBanner() {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F1FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB9D4F2)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.bolt_rounded,
            color: AppTheme.primary,
            size: compact ? 17 : 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'أربع جداول مطابقة للتقرير: Refraction و Keratom و Best و Lens — استخدم ±0.25 والتنقل بزر التالي.',
              style: TextStyle(fontSize: compact ? 11 : 12.5, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  // ── بطاقات الأقسام ──

  Widget _sectionCard({
    required IconData icon,
    required Color tint,
    required String title,
    required String subtitle,
    List<Widget> actions = const [],
    required List<Widget> children,
  }) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 10 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: compact ? 36 : 44,
                  height: compact ? 36 : 44,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: tint, size: compact ? 20 : 24),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: compact ? 14 : 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: compact ? 10.5 : 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  // ── البطاقات الأربع المطابقة لجداول PDF (شبكة 2×2) ──

  List<Widget> _cardActions({
    required String prefix,
    required String title,
    required List<String> allKeys,
    bool allowOcr = true,
  }) {
    return [
      if (allowOcr)
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: OcrService.isPlatformSupported
              ? 'مسح بالقراءة الضوئية'
              : 'المسح غير متاح على هذا الجهاز',
          onPressed: !OcrService.isPlatformSupported || _scanningSection != null
              ? null
              : () => _scanSection(prefix, title),
          icon: _scanningSection == prefix
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.document_scanner_outlined, size: 20),
        ),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'تبديل OD ⇄ OS',
        onPressed: () {
          final mid = allKeys.length ~/ 2;
          _swapEyes(allKeys.sublist(0, mid), allKeys.sublist(mid));
        },
        icon: const Icon(Icons.swap_horiz_rounded, size: 20),
      ),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'مسح القسم',
        onPressed: () => _clearKeys(allKeys),
        icon: const Icon(Icons.delete_sweep_outlined, size: 20),
      ),
    ];
  }

  /// Table 1 — Refraction Result: قسما Before و After داخل بطاقة واحدة.
  Widget _refractionResultCard() {
    const fields = ['SPH', 'CYL', 'Axis'];
    final beforeOD = [for (final f in fields) 'before_OD_$f'];
    final beforeOS = [for (final f in fields) 'before_OS_$f'];
    final afterOD = [for (final f in fields) 'after_OD_$f'];
    final afterOS = [for (final f in fields) 'after_OS_$f'];
    final allKeys = [...beforeOD, ...beforeOS, ...afterOD, ...afterOS];
    return _sectionCard(
      icon: Icons.visibility_outlined,
      tint: AppTheme.primary,
      title: 'Refraction Result',
      subtitle: 'Before (أولي) + After (نهائي) — OD / OS',
      actions: _cardActions(
        prefix: 'before',
        title: 'Refraction Result',
        allKeys: allKeys,
        // زر المسح مُنقل إلى داخل كل Sub-header (Before / After).
        allowOcr: false,
      ),
      children: [
        _subHeader(
          'Before — القياس الأولي',
          AppTheme.primary,
          trailing: _subScanButton(
            prefix: 'before',
            title: 'Refraction Before',
            color: AppTheme.primary,
          ),
        ),
        const SizedBox(height: 8),
        _eyeBlock(
          eye: 'OD',
          arabic: 'اليمنى',
          color: AppTheme.odColor,
          sphKey: 'before_OD_SPH',
          cylKey: 'before_OD_CYL',
          axisKey: 'before_OD_Axis',
          keys: beforeOD,
          labels: fields,
        ),
        const SizedBox(height: 8),
        _eyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          sphKey: 'before_OS_SPH',
          cylKey: 'before_OS_CYL',
          axisKey: 'before_OS_Axis',
          keys: beforeOS,
          labels: fields,
        ),
        const SizedBox(height: 10),
        _subHeader(
          'After — القياس النهائي',
          AppTheme.teal,
          trailing: _subScanButton(
            prefix: 'after',
            title: 'Refraction After',
            color: AppTheme.teal,
          ),
        ),
        const SizedBox(height: 8),
        _eyeBlock(
          eye: 'OD',
          arabic: 'اليمنى',
          color: AppTheme.odColor,
          sphKey: 'after_OD_SPH',
          cylKey: 'after_OD_CYL',
          axisKey: 'after_OD_Axis',
          keys: afterOD,
          labels: fields,
        ),
        const SizedBox(height: 8),
        _eyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          sphKey: 'after_OS_SPH',
          cylKey: 'after_OS_CYL',
          axisKey: 'after_OS_Axis',
          keys: afterOS,
          labels: fields,
        ),
        const SizedBox(height: 10),
        _copyButton(),
      ],
    );
  }

  /// Table 2 — Keratometer: R1/R2/CyL مع المحور لكل عين.
  Widget _keratoCard() {
    final odKeys = [
      'kerato_OD_R1',
      'kerato_OD_R1Ax',
      'kerato_OD_R2',
      'kerato_OD_R2Ax',
      'kerato_OD_CYL',
      'kerato_OD_CYLAx',
    ];
    final osKeys = [
      'kerato_OS_R1',
      'kerato_OS_R1Ax',
      'kerato_OS_R2',
      'kerato_OS_R2Ax',
      'kerato_OS_CYL',
      'kerato_OS_CYLAx',
    ];
    return _sectionCard(
      icon: Icons.blur_circular_outlined,
      tint: AppTheme.teal,
      title: 'Keratom Result',
      subtitle: 'R1 / R2 / CyL مع Ax — OD / OS',
      actions: _cardActions(
        prefix: 'kerato',
        title: 'Keratom Result',
        allKeys: [...odKeys, ...osKeys],
        allowOcr: false,
      ),
      children: [
        _keratoEyeBlock(
          eye: 'OD',
          arabic: 'اليمنى',
          color: AppTheme.odColor,
          keys: odKeys,
        ),
        const SizedBox(height: 10),
        _keratoEyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          keys: osKeys,
        ),
      ],
    );
  }

  /// Table 3 — Best Correction: VA + BcVA (عمود واحد) + SPH/CYL/Axis.
  Widget _bestCard() {
    const fields = ['VA', 'BcVA', 'SPH', 'CYL', 'Axis'];
    final odKeys = [for (final f in fields) 'best_OD_$f'];
    final osKeys = [for (final f in fields) 'best_OS_$f'];
    return _sectionCard(
      icon: Icons.verified_outlined,
      tint: Colors.green.shade700,
      title: 'Best Correction',
      subtitle: 'أفضل تصحيح — VA ⇒ BcVA في عمود واحد + العدسة',
      actions: _cardActions(
        prefix: 'best',
        title: 'Best Correction',
        allKeys: [...odKeys, ...osKeys],
      ),
      children: [
        _bestEyeBlock(
          eye: 'OD',
          arabic: 'اليمنى',
          color: AppTheme.odColor,
          keys: odKeys,
        ),
        const SizedBox(height: 10),
        _bestEyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          keys: osKeys,
        ),
      ],
    );
  }

  /// بلوك عين Best: خانتا VA و BcVA مدمجتان بصرياً في سطر واحد
  /// (VA ⇒ BcVA) ثم SPH/CYL/Axis في سطر ثانٍ.
  Widget _bestEyeBlock({
    required String eye,
    required String arabic,
    required Color color,
    required List<String> keys,
  }) {
    final done = _eyeDone(keys);
    final sphKey = 'best_${eye}_SPH';
    final cylKey = 'best_${eye}_CYL';
    final axisKey = 'best_${eye}_Axis';
    final vaKey = 'best_${eye}_VA';
    final bcvaKey = 'best_${eye}_BcVA';
    final se = OpticalCalculations.sphericalEquivalent(
      sph: _c[sphKey]?.text ?? '',
      cyl: _c[cylKey]?.text ?? '',
    );
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 10,
                  vertical: compact ? 4 : 5,
                ),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.remove_red_eye_outlined,
                      size: compact ? 12 : 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$eye • $arabic',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 10.5 : 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'المكافئ الكروي = SPH + (CYL ÷ 2)',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: se == null
                        ? Colors.grey.shade200
                        : Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: se == null
                          ? Colors.grey.shade300
                          : Colors.amber.shade400,
                    ),
                  ),
                  child: Text(
                    'SE ${OpticalCalculations.formatSe(se)}',
                    style: TextStyle(
                      fontSize: compact ? 10 : 11.5,
                      fontWeight: FontWeight.w800,
                      color: se == null
                          ? Colors.grey.shade500
                          : Colors.brown.shade800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                done
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: compact ? 16 : 18,
                color: done ? Colors.green : Colors.grey.shade400,
              ),
              const SizedBox(width: 4),
              Text(
                done ? 'مكتملة' : '…',
                style: TextStyle(
                  fontSize: compact ? 10 : 11,
                  color: done ? Colors.green.shade700 : Colors.grey.shade500,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // سطر VA ⇒ BcVA: عمود واحد منطقياً، خانتان فعلياً — LTR.
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: Row(
              children: [
                Expanded(child: _fieldFor(vaKey, 'VA', accent: color)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: compact ? 16 : 18,
                    color: color,
                  ),
                ),
                Expanded(child: _fieldFor(bcvaKey, 'BcVA', accent: color)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // سطر العدسة: SPH → CYL → Axis.
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: Row(
              children: [
                Expanded(
                  child: _fieldFor(sphKey, 'SPH', accent: color),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _fieldFor(cylKey, 'CYL', accent: color),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _fieldFor(axisKey, 'Axis', accent: color),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _transposeEye(sphKey, cylKey, axisKey),
              icon: const Icon(Icons.swap_horizontal_circle_outlined, size: 17),
              label: const Text(
                'تحويل الأسطوانة (Transposition)',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: color,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Table 4 — Auto lens meter: SPH/CYL/Axis/ADD.
  Widget _autoLensCard() {
    const fields = ['SPH', 'CYL', 'Axis', 'ADD'];
    final odKeys = [for (final f in fields) 'lens_OD_$f'];
    final osKeys = [for (final f in fields) 'lens_OS_$f'];
    return _sectionCard(
      icon: Icons.remove_red_eye_outlined,
      tint: AppTheme.primary,
      title: 'Auto lens meter',
      subtitle: 'عدسة النظارة — مع ADD',
      actions: _cardActions(
        prefix: 'lens',
        title: 'Auto lens meter',
        allKeys: [...odKeys, ...osKeys],
      ),
      children: [
        _eyeBlock(
          eye: 'OD',
          arabic: 'اليمنى',
          color: AppTheme.odColor,
          sphKey: 'lens_OD_SPH',
          cylKey: 'lens_OD_CYL',
          axisKey: 'lens_OD_Axis',
          keys: odKeys,
          labels: fields,
        ),
        const SizedBox(height: 10),
        _eyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          sphKey: 'lens_OS_SPH',
          cylKey: 'lens_OS_CYL',
          axisKey: 'lens_OS_Axis',
          keys: osKeys,
          labels: fields,
        ),
      ],
    );
  }

  Widget _subHeader(String text, Color color, {Widget? trailing}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  /// زر مسح ضوئي مدمج في عنوان قسم فرعي (Before / After).
  /// يظهر مؤشراً أثناء مسح هذا القسم بالذات، ومعطّلاً عند عدم دعم
  /// المنصة أو أثناء مسح أي قسم آخر في الشاشة.
  Widget _subScanButton({
    required String prefix,
    required String title,
    required Color color,
  }) {
    final scanning = _scanningSection == prefix;
    return IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: OcrService.isPlatformSupported ? 'مسح $title' : 'المسح غير متاح على هذا الجهاز',
      onPressed: !OcrService.isPlatformSupported || _scanningSection != null
          ? null
          : () => _scanSection(prefix, title),
      icon: scanning
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          : Icon(Icons.document_scanner_outlined, size: 18, color: color),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
    );
  }

  /// بلوك عين القرنية: 3 صفوف مزدوجة (القيمة + المحور).
  Widget _keratoEyeBlock({
    required String eye,
    required String arabic,
    required Color color,
    required List<String> keys,
  }) {
    final done = _eyeDone(keys);
    final compact = MediaQuery.sizeOf(context).width < 600;
    final eyePrefix = keys.first.split('_').take(2).join('_'); // kerato_OD
    final avg = OpticalCalculations.keratoAvg(
      r1: _c['${eyePrefix}_R1']?.text ?? '',
      r2: _c['${eyePrefix}_R2']?.text ?? '',
    );
    Widget pair(String valueKey, String axKey, String title) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w800,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 4),
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _fieldFor(valueKey, title, accent: color),
                ),
                const SizedBox(width: 6),
                Expanded(flex: 2, child: _fieldFor(axKey, 'Ax', accent: color)),
              ],
            ),
          ),
        ],
      );
    }

    return Container(
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 10,
                  vertical: compact ? 4 : 5,
                ),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '$eye • $arabic',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 10.5 : 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'AVG = (R1 + R2) ÷ 2 — يُحسب تلقائياً ويُطبع في التقرير',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: avg == null
                        ? Colors.grey.shade200
                        : Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: avg == null
                          ? Colors.grey.shade300
                          : Colors.amber.shade400,
                    ),
                  ),
                  child: Text(
                    'AVG ${OpticalCalculations.formatAvg(avg)}',
                    style: TextStyle(
                      fontSize: compact ? 10 : 11.5,
                      fontWeight: FontWeight.w800,
                      color: avg == null
                          ? Colors.grey.shade500
                          : Colors.brown.shade800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                done
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: compact ? 16 : 18,
                color: done ? Colors.green : Colors.grey.shade400,
              ),
              const SizedBox(width: 4),
              Text(
                done ? 'مكتملة' : '…',
                style: TextStyle(
                  fontSize: compact ? 10 : 11,
                  color: done ? Colors.green.shade700 : Colors.grey.shade500,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          pair('${eyePrefix}_R1', '${eyePrefix}_R1Ax', 'R1'),
          const SizedBox(height: 8),
          pair('${eyePrefix}_R2', '${eyePrefix}_R2Ax', 'R2'),
          const SizedBox(height: 8),
          pair('${eyePrefix}_CYL', '${eyePrefix}_CYLAx', 'CyL'),
        ],
      ),
    );
  }

  Widget _eyeBlock({
    required String eye,
    required String arabic,
    required Color color,
    required String sphKey,
    required String cylKey,
    required String axisKey,
    required List<String> keys,
    required List<String> labels,
  }) {
    final done = _eyeDone(keys);
    final se = OpticalCalculations.sphericalEquivalent(
      sph: _c[sphKey]?.text ?? '',
      cyl: _c[cylKey]?.text ?? '',
    );
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 10,
                  vertical: compact ? 4 : 5,
                ),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.remove_red_eye_outlined,
                      size: compact ? 12 : 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$eye • $arabic',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 10.5 : 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'المكافئ الكروي = SPH + (CYL ÷ 2)',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: se == null
                        ? Colors.grey.shade200
                        : Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: se == null
                          ? Colors.grey.shade300
                          : Colors.amber.shade400,
                    ),
                  ),
                  child: Text(
                    'SE ${OpticalCalculations.formatSe(se)}',
                    style: TextStyle(
                      fontSize: compact ? 10 : 11.5,
                      fontWeight: FontWeight.w800,
                      color: se == null
                          ? Colors.grey.shade500
                          : Colors.brown.shade800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                done
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: compact ? 16 : 18,
                color: done ? Colors.green : Colors.grey.shade400,
              ),
              const SizedBox(width: 4),
              Text(
                done ? 'مكتملة' : '…',
                style: TextStyle(
                  fontSize: compact ? 10 : 11,
                  color: done ? Colors.green.shade700 : Colors.grey.shade500,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // خانات العين في سطر واحد دائماً — LTR لتطابق ترتيب الطباعة
          // (SPH → CYL → Axis من اليسار لليمين) مع بقاء التطبيق عربياً.
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: Row(
              children: [
                for (var i = 0; i < keys.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(child: _fieldFor(keys[i], labels[i], accent: color)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _transposeEye(sphKey, cylKey, axisKey),
              icon: const Icon(Icons.swap_horizontal_circle_outlined, size: 17),
              label: const Text(
                'تحويل الأسطوانة (Transposition)',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: color,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// تطبيق معادلات تحويل الأسطوانة على خانات العين.
  void _transposeEye(String sphKey, String cylKey, String axisKey) {
    final sphText = _c[sphKey]?.text.trim() ?? '';
    final cylText = _c[cylKey]?.text.trim() ?? '';
    final axisText = _c[axisKey]?.text.trim() ?? '';
    bool isMark(String t) => t == '-' ||
        t == '–' ||
        t == '—' ||
        t == '−' ||
        t == '×' ||
        t == 'x' ||
        t == 'X' ||
        t == '✕';
    if (axisText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل قيمة المحور (Axis) أولاً لإجراء التحويل'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (isMark(sphText) || isMark(cylText) || isMark(axisText)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يمكن التحويل مع قيمة – أو × — أدخل أرقاماً'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    try {
      final r = OpticalCalculations.transpose(
        sph: _c[sphKey]?.text ?? '',
        cyl: _c[cylKey]?.text ?? '',
        axis: axisText,
      );
      setState(() {
        _c[sphKey]?.text = r.sph;
        _c[cylKey]?.text = r.cyl;
        _c[axisKey]?.text = r.axis;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم التحويل: ${r.sph} / ${r.cyl} / ${r.axis}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ArgumentError catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل SPH و CYL صالحين (مثال: -1.00 / -0.50)'),
          backgroundColor: Color(0xFFB00020),
        ),
      );
    }
  }

  Widget _copyButton() {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.tonalIcon(
        onPressed: _quickFill,
        icon: const Icon(Icons.copy_all_rounded, size: 20),
        label: Text(
          compact
              ? 'نسخ After ← Best + Lens'
              : 'نسخ After ← إلى Best و Lens Meter (زر واحد)',
        ),
        style: FilledButton.styleFrom(
          minimumSize: Size(48, compact ? 44 : 48),
          textStyle: TextStyle(
            fontSize: compact ? 12.5 : 13.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _fieldFor(String key, String label, {required Color accent}) {
    final isDiopter =
        label == 'SPH' || label == 'CYL' || label == 'ADD' || label == 'CyL';
    final isAxis = label == 'Axis' || label == 'Ax';
    final isR = label == 'R1' || label == 'R2';
    final isRAx = label == 'R1Ax' || label == 'R2Ax' || label == 'CYLAx';
    final isBcva = label == 'BcVA' || label == 'VA';
    return QuickOpticsField(
      label: label,
      hint: (isAxis || isRAx)
          ? '180'
          : isBcva
          ? '6/6'
          : isR
          ? '7.80'
          : '0.00',
      controller: _c[key]!,
      focusNode: _f[key],
      nextFocus: _nextOf(key),
      accent: accent,
      step: isDiopter
          ? 0.25
          : (isAxis || isRAx)
          ? 1.0
          : 0.1,
      signed: isDiopter,
      showStepper: !isBcva,
      fillWidth: true,
      onChangedExternal: (_) {
        if (mounted) setState(() {});
      },
    );
  }

  // ── الشريط السفلي ──

  Widget _bottomBar() {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 14,
        compact ? 8 : 10,
        compact ? 10 : 14,
        compact ? 12 : 18,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  Icons.print_outlined,
                  size: 16,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 6),
                Text(
                  'موضع الطباعة على A5:',
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SegmentedButton<PrintPosition>(
                    segments: const [
                      ButtonSegment<PrintPosition>(
                        value: PrintPosition.top,
                        label: Text('علوي'),
                        icon: Icon(Icons.vertical_align_top_rounded, size: 16),
                      ),
                      ButtonSegment<PrintPosition>(
                        value: PrintPosition.bottom,
                        label: Text('سفلي'),
                        icon: Icon(Icons.vertical_align_bottom_rounded, size: 16),
                      ),
                    ],
                    selected: {_printPosition},
                    onSelectionChanged: (sel) =>
                        setState(() => _printPosition = sel.first),
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: TextStyle(
                        fontSize: compact ? 11.5 : 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: FilledButton.icon(
                    onPressed: _printing ? null : _print,
                    icon: _printing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.print_rounded, size: 20),
                    label: Text(
                      compact
                          ? 'طباعة (A5 ${_printPosition.label})'
                          : 'معاينة وطباعة • A5 ${_printPosition.label}',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: Size(48, compact ? 46 : 52),
                      textStyle: TextStyle(
                        fontSize: compact ? 12.5 : 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : () => _saveToArchive(),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_alt_rounded, size: 20),
                    label: const Text('حفظ'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: Size(48, compact ? 46 : 52),
                      textStyle: TextStyle(
                        fontSize: compact ? 12.5 : 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: compact ? 46 : 52,
                  height: compact ? 46 : 52,
                  child: OutlinedButton(
                    onPressed: _newReceipt,
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Tooltip(
                      message: 'إيصال جديد',
                      child: Icon(Icons.add_circle_outline_rounded, size: 22),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
