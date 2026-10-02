import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  const ExamFormScreen({
    super.key,
    this.initialExam,
    this.patientId,
    this.examId,
  });

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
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

  @override
  void initState() {
    super.initState();
    _registerAll();
    _patientId = widget.patientId;
    _examId = widget.examId;
    if (widget.initialExam != null) {
      _loadInitial(widget.initialExam!);
    } else {
      _initAutoValues();
    }
    _nameCtrl.addListener(_refresh);
    _ageCtrl.addListener(_refresh);
    for (final ctrl in _c.values) {
      ctrl.addListener(_refresh);
    }
  }

  void _loadInitial(EyeExamModel e) {
    _nameCtrl.text = e.patientName;
    _ageCtrl.text = e.age;
    _phoneCtrl.text = e.phone;
    _idCtrl.text = e.id;
    _dateCtrl.text = e.date;
    _notesCtrl.text = e.notes;
    for (final entry in e.refractionBeforeOD.entries) {
      _c['before_OD_${entry.key}']?.text = entry.value;
    }
    for (final entry in e.refractionBeforeOS.entries) {
      _c['before_OS_${entry.key}']?.text = entry.value;
    }
    for (final entry in e.refractionAfterOD.entries) {
      _c['after_OD_${entry.key}']?.text = entry.value;
    }
    for (final entry in e.refractionAfterOS.entries) {
      _c['after_OS_${entry.key}']?.text = entry.value;
    }
    for (final entry in e.lensMeterTopOD.entries) {
      _c['top_OD_${entry.key}']?.text = entry.value;
    }
    for (final entry in e.lensMeterTopOS.entries) {
      _c['top_OS_${entry.key}']?.text = entry.value;
    }
    for (final entry in e.lensMeterBottomOD.entries) {
      _c['bottom_OD_${entry.key}']?.text = entry.value;
    }
    for (final entry in e.lensMeterBottomOS.entries) {
      _c['bottom_OS_${entry.key}']?.text = entry.value;
    }
    final d = DateTime.tryParse(e.date);
    if (d != null) _date = d;
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _reg(String key) {
    _c[key] = TextEditingController();
    _f[key] = FocusNode();
    _order.add(key);
  }

  void _registerAll() {
    for (final sec in ['before', 'after']) {
      for (final eye in ['OD', 'OS']) {
        for (final k in ['SPH', 'CYL', 'Axis', 'KAVG']) {
          _reg('${sec}_${eye}_$k');
        }
      }
    }
    for (final eye in ['OD', 'OS']) {
      for (final k in ['SPH', 'CYL', 'Axis']) {
        _reg('top_${eye}_$k');
      }
    }
    for (final eye in ['OD', 'OS']) {
      for (final k in ['CVA', 'SPH', 'CYL', 'Axis']) {
        _reg('bottom_${eye}_$k');
      }
    }
  }

  Future<int> _nextSeq() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seq = (prefs.getInt('last_seq') ?? 0) + 1;
      await prefs.setInt('last_seq', seq);
      return seq;
    } catch (_) {
      // في حال تعذر الوصول للتفضيلات نستخدم تسلسلاً مؤقتاً غير متكرر.
      return DateTime.now().millisecondsSinceEpoch % 1000000;
    }
  }

  Future<void> _initAutoValues() async {
    _date = DateTime.now();
    _dateCtrl.text = DateFormat('yyyy/MM/dd').format(_date);
    final seq = await _nextSeq();
    final id =
        '${DateFormat('yyyyMMdd').format(_date)}-${seq.toString().padLeft(3, '0')}';
    if (mounted) setState(() => _idCtrl.text = id);
  }

  Future<void> _newReceipt() async {
    final hasData =
        _nameCtrl.text.trim().isNotEmpty ||
        _c.values.any((e) => e.text.trim().isNotEmpty);
    if (hasData) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('إيصال جديد؟'),
          content: const Text('سيتم مسح بيانات الإيصال الحالي وفتح رقم جديد.'),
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
    final seq = await _nextSeq();
    setState(() {
      _nameCtrl.clear();
      _ageCtrl.clear();
      for (final ctrl in _c.values) {
        ctrl.clear();
      }
      _date = DateTime.now();
      _dateCtrl.text = DateFormat('yyyy/MM/dd').format(_date);
      _idCtrl.text =
          '${DateFormat('yyyyMMdd').format(_date)}-${seq.toString().padLeft(3, '0')}';
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('إيصال جديد برقم ${_idCtrl.text}')),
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
        _c['top_${eye}_SPH']!.text = _c['after_${eye}_SPH']!.text;
        _c['top_${eye}_CYL']!.text = _c['after_${eye}_CYL']!.text;
        _c['top_${eye}_Axis']!.text = _c['after_${eye}_Axis']!.text;
        _c['bottom_${eye}_SPH']!.text = _c['after_${eye}_SPH']!.text;
        _c['bottom_${eye}_CYL']!.text = _c['after_${eye}_CYL']!.text;
        _c['bottom_${eye}_Axis']!.text = _c['after_${eye}_Axis']!.text;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ قيم After إلى Lens Meter — وفّرت ~20 ثانية'),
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
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'مسح بالقراءة الضوئية — مصدر الصورة',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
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

        put('SPH', vals.sph);
        put('CYL', vals.cyl);
        put('Axis', vals.axis);
      }

      fill('OD', result.values.od);
      fill('OS', result.values.os);
    });
    return applied;
  }

  // ── الحفظ في الأرشفة (SQLite) ──

  Future<void> _saveToArchive() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل اسم المريض قبل الحفظ'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final db = DatabaseHelper.instance;
      final phone = _phoneCtrl.text.trim();
      final now = DateTime.now().toIso8601String();

      // 1) مريض: موجود مسبقاً أم جديد؟
      var pid = _patientId;
      if (pid == null) {
        final dup = await db.findDuplicate(name: name, phone: phone);
        pid =
            dup?.id ??
            await db.insertPatient(
              PatientModel(
                name: name,
                age: _ageCtrl.text.trim(),
                phone: phone,
                createdAt: now,
              ),
            );
      } else {
        await db.updatePatient(
          PatientModel(
            id: pid,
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
      };
      final lens = {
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
            content: Text('تم حفظ الفحص برقم ${exam.id} في الأرشيف'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ في الحفظ: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  EyeExamModel _collect() {
    String g(String k) => _c[k]?.text.trim() ?? '';
    return EyeExamModel(
      patientName: _nameCtrl.text.trim(),
      age: _ageCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      id: _idCtrl.text.trim(),
      date: _dateCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      refractionBeforeOD: {
        'SPH': g('before_OD_SPH'),
        'CYL': g('before_OD_CYL'),
        'Axis': g('before_OD_Axis'),
        'KAVG': g('before_OD_KAVG'),
      },
      refractionBeforeOS: {
        'SPH': g('before_OS_SPH'),
        'CYL': g('before_OS_CYL'),
        'Axis': g('before_OS_Axis'),
        'KAVG': g('before_OS_KAVG'),
      },
      refractionAfterOD: {
        'SPH': g('after_OD_SPH'),
        'CYL': g('after_OD_CYL'),
        'Axis': g('after_OD_Axis'),
        'KAVG': g('after_OD_KAVG'),
      },
      refractionAfterOS: {
        'SPH': g('after_OS_SPH'),
        'CYL': g('after_OS_CYL'),
        'Axis': g('after_OS_Axis'),
        'KAVG': g('after_OS_KAVG'),
      },
      lensMeterTopOD: {
        'SPH': g('top_OD_SPH'),
        'CYL': g('top_OD_CYL'),
        'Axis': g('top_OD_Axis'),
      },
      lensMeterTopOS: {
        'SPH': g('top_OS_SPH'),
        'CYL': g('top_OS_CYL'),
        'Axis': g('top_OS_Axis'),
      },
      lensMeterBottomOD: {
        'CVA': g('bottom_OD_CVA'),
        'SPH': g('bottom_OD_SPH'),
        'CYL': g('bottom_OD_CYL'),
        'Axis': g('bottom_OD_Axis'),
      },
      lensMeterBottomOS: {
        'CVA': g('bottom_OS_CVA'),
        'SPH': g('bottom_OS_SPH'),
        'CYL': g('bottom_OS_CYL'),
        'Axis': g('bottom_OS_Axis'),
      },
    );
  }

  Future<void> _print() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل اسم المريض أولاً قبل الطباعة'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _printing = true);
    try {
      await ReceiptPdfService.printReceiptPage(_collect());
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
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('فحص النظر'),
              Text(
                'إدخال سريع — إيصال ثلاثي A4',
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
                            _infoBanner(),
                            const SizedBox(height: 12),
                            // Before / After جنباً إلى جنب على الشاشات العريضة
                            LayoutBuilder(
                              builder: (ctx, cons) {
                                final wide = cons.maxWidth > 700;
                                final before = _refractionCard(
                                  title: 'Auto Refraction',
                                  subtitle: 'Before — القياس الأولي',
                                  icon: Icons.visibility_outlined,
                                  tint: AppTheme.primary,
                                  prefix: 'before',
                                );
                                final after = _refractionCard(
                                  title: 'Auto Refraction',
                                  subtitle: 'After — القياس النهائي',
                                  icon: Icons.verified_outlined,
                                  tint: AppTheme.teal,
                                  prefix: 'after',
                                  extra: _copyButton(),
                                );
                                if (!wide) {
                                  return Column(
                                    children: [
                                      before,
                                      const SizedBox(height: 12),
                                      after,
                                    ],
                                  );
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: before),
                                    const SizedBox(width: 12),
                                    Expanded(child: after),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            LayoutBuilder(
                              builder: (ctx, cons) {
                                final wide = cons.maxWidth > 700;
                                final top = _lensCard(
                                  title: 'Auto Lens Meter',
                                  subtitle: 'العلوي — النظارة الحالية',
                                  icon: Icons.remove_red_eye_outlined,
                                  prefix: 'top',
                                  fields: const ['SPH', 'CYL', 'Axis'],
                                );
                                final bottom = _lensCard(
                                  title: 'Auto Lens Meter',
                                  subtitle: 'السفلي — مع حدة النظر CVA',
                                  icon: Icons.auto_awesome_mosaic_outlined,
                                  prefix: 'bottom',
                                  fields: const ['CVA', 'SPH', 'CYL', 'Axis'],
                                );
                                if (!wide) {
                                  return Column(
                                    children: [
                                      top,
                                      const SizedBox(height: 12),
                                      bottom,
                                    ],
                                  );
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: top),
                                    const SizedBox(width: 12),
                                    Expanded(child: bottom),
                                  ],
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
                          _idCtrl.text.isEmpty ? 'ID …' : _idCtrl.text,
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
    final nameField = TextField(
      controller: _nameCtrl,
      textInputAction: TextInputAction.next,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        labelText: 'اسم المريض *',
        hintText: 'مثال: محمد أحمد',
        prefixIcon: const Icon(Icons.person_outline),
        suffixIcon: _nameCtrl.text.isNotEmpty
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
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(
        labelText: 'العمر',
        hintText: '30',
        prefixIcon: Icon(Icons.cake_outlined),
      ),
    );
    final phoneField = TextField(
      controller: _phoneCtrl,
      keyboardType: const TextInputType.numberWithOptions(signed: false),
      decoration: const InputDecoration(
        labelText: 'الهاتف',
        hintText: '07xxxxxxxx',
        prefixIcon: Icon(Icons.phone_outlined),
      ),
    );
    final idField = TextField(
      controller: _idCtrl,
      readOnly: true,
      style: const TextStyle(fontWeight: FontWeight.w700),
      decoration: const InputDecoration(
        labelText: 'ID تلقائي',
        prefixIcon: Icon(Icons.badge_outlined),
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
      icon: Icons.person_outline_rounded,
      tint: AppTheme.primary,
      title: 'بيانات المريض',
      subtitle: 'الاسم والعمر ورقم الإيصال والتاريخ',
      children: [
        nameField,
        gap,
        LayoutBuilder(
          builder: (ctx, cons) {
            // شاشة ضيقة: 2 خانة في السطر + ملاحظات في سطر مستقل.
            if (cons.maxWidth < 560) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: ageField),
                      const SizedBox(width: 10),
                      Expanded(child: phoneField),
                    ],
                  ),
                  gap,
                  Row(
                    children: [
                      Expanded(child: idField),
                      const SizedBox(width: 10),
                      Expanded(child: dateField),
                    ],
                  ),
                  gap,
                  notesField,
                ],
              );
            }
            // شاشة عريضة: صف كامل للعمر/الهاتف/ID وآخر للتاريخ/الملاحظات.
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: ageField),
                    const SizedBox(width: 10),
                    Expanded(child: phoneField),
                    const SizedBox(width: 10),
                    Expanded(child: idField),
                  ],
                ),
                gap,
                Row(
                  children: [
                    SizedBox(width: 168, child: dateField),
                    const SizedBox(width: 10),
                    Expanded(child: notesField),
                  ],
                ),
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
              'إدخال خلال 30 ثانية: استخدم ±0.25 بجانب SPH/CYL، والانتقال تلقائي بين الخانات.',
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

  Widget _refractionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color tint,
    required String prefix,
    Widget? extra,
  }) {
    final odKeys = [
      '${prefix}_OD_SPH',
      '${prefix}_OD_CYL',
      '${prefix}_OD_Axis',
      '${prefix}_OD_KAVG',
    ];
    final osKeys = [
      '${prefix}_OS_SPH',
      '${prefix}_OS_CYL',
      '${prefix}_OS_Axis',
      '${prefix}_OS_KAVG',
    ];
    return _sectionCard(
      icon: icon,
      tint: tint,
      title: title,
      subtitle: subtitle,
      actions: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: OcrService.isPlatformSupported
              ? 'مسح بالقراءة الضوئية'
              : 'المسح غير متاح على هذا الجهاز',
          onPressed: !OcrService.isPlatformSupported || _scanningSection != null
              ? null
              : () => _scanSection(prefix, '$title $subtitle'),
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
          onPressed: () => _swapEyes(odKeys, osKeys),
          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'مسح القسم',
          onPressed: () => _clearKeys([...odKeys, ...osKeys]),
          icon: const Icon(Icons.delete_sweep_outlined, size: 20),
        ),
      ],
      children: [
        _eyeBlock(
          eye: 'OD',
          arabic: 'اليمنى',
          color: AppTheme.odColor,
          sphKey: '${prefix}_OD_SPH',
          cylKey: '${prefix}_OD_CYL',
          axisKey: '${prefix}_OD_Axis',
          keys: odKeys,
          labels: const ['SPH', 'CYL', 'Axis', 'KAVG'],
        ),
        const SizedBox(height: 10),
        _eyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          sphKey: '${prefix}_OS_SPH',
          cylKey: '${prefix}_OS_CYL',
          axisKey: '${prefix}_OS_Axis',
          keys: osKeys,
          labels: const ['SPH', 'CYL', 'Axis', 'KAVG'],
        ),
        if (extra != null) ...[const SizedBox(height: 10), extra],
      ],
    );
  }

  Widget _lensCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required String prefix,
    required List<String> fields,
  }) {
    final odKeys = [for (final fl in fields) '${prefix}_OD_$fl'];
    final osKeys = [for (final fl in fields) '${prefix}_OS_$fl'];
    return _sectionCard(
      icon: icon,
      tint: AppTheme.primary,
      title: title,
      subtitle: subtitle,
      actions: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: OcrService.isPlatformSupported
              ? 'مسح بالقراءة الضوئية'
              : 'المسح غير متاح على هذا الجهاز',
          onPressed: !OcrService.isPlatformSupported || _scanningSection != null
              ? null
              : () => _scanSection(prefix, '$title $subtitle'),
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
          onPressed: () => _swapEyes(odKeys, osKeys),
          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'مسح القسم',
          onPressed: () => _clearKeys([...odKeys, ...osKeys]),
          icon: const Icon(Icons.delete_sweep_outlined, size: 20),
        ),
      ],
      children: [
        _eyeBlock(
          eye: 'OD',
          arabic: 'اليمنى',
          color: AppTheme.odColor,
          sphKey: '${prefix}_OD_SPH',
          cylKey: '${prefix}_OD_CYL',
          axisKey: '${prefix}_OD_Axis',
          keys: odKeys,
          labels: fields,
        ),
        const SizedBox(height: 10),
        _eyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          sphKey: '${prefix}_OS_SPH',
          cylKey: '${prefix}_OS_CYL',
          axisKey: '${prefix}_OS_Axis',
          keys: osKeys,
          labels: fields,
        ),
      ],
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
          // خانات العين في سطر واحد دائماً — تتوزع بالتساوي على العرض المتاح.
          LayoutBuilder(
            builder: (ctx, cons) {
              const gap = 6.0;
              final n = keys.length;
              final perField = (cons.maxWidth - gap * (n - 1)) / n;
              // أزرار +/− فقط عندما يتسع الحقل لها، وإلا تبقى الخانة نظيفة.
              final allowStepper = perField >= 140;
              return Row(
                children: [
                  for (var i = 0; i < n; i++) ...[
                    if (i > 0) const SizedBox(width: gap),
                    Expanded(
                      child: _fieldFor(
                        keys[i],
                        labels[i],
                        accent: color,
                        allowStepper: allowStepper,
                      ),
                    ),
                  ],
                ],
              );
            },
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
    final axisText = _c[axisKey]?.text.trim() ?? '';
    if (axisText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل قيمة المحور (Axis) أولاً لإجراء التحويل'),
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
              ? 'نسخ After ← Lens Meter'
              : 'نسخ After ← إلى Lens Meter  (زر واحد)',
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

  Widget _fieldFor(
    String key,
    String label, {
    required Color accent,
    required bool allowStepper,
  }) {
    final isDiopter = label == 'SPH' || label == 'CYL';
    final isAxis = label == 'Axis';
    final isKavg = label == 'KAVG';
    final isCva = label == 'CVA';
    return QuickOpticsField(
      label: label,
      hint: isAxis
          ? '180'
          : isCva
          ? '6/6'
          : '0.00',
      controller: _c[key]!,
      focusNode: _f[key],
      nextFocus: _nextOf(key),
      accent: accent,
      step: isDiopter
          ? 0.25
          : isAxis
          ? 1.0
          : 0.1,
      signed: isDiopter,
      showStepper: isDiopter && allowStepper,
      fillWidth: true,
      autoAdvanceLength: isAxis
          ? 3
          : isCva
          ? 3
          : isKavg
          ? 4
          : 5,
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
        child: Row(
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
                  compact ? 'طباعة (3 نسخ)' : 'معاينة وطباعة • 3 نسخ',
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
                onPressed: _saving ? null : _saveToArchive,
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
      ),
    );
  }
}
