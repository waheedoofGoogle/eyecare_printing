import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/data_models.dart';
import '../data/database_helper.dart';
import '../data/exam_record_mapper.dart';
import '../models/eye_exam_model.dart';
import '../services/receipt_pdf_service.dart';
import '../services/excel_service.dart';
import '../theme/app_theme.dart';
import '../widgets/clinic_stats_panel.dart';
import 'patient_detail_screen.dart';

/// الشاشة الرئيسية: قائمة المرضى + إضافة مريض جديد.
/// التدفق الجديد: مرضى → تفاصيل المريض → فحص جديد (ID الفحص يدوي في شاشة الإدخال).
class PatientsListScreen extends StatefulWidget {
  const PatientsListScreen({super.key});

  @override
  State<PatientsListScreen> createState() => _PatientsListScreenState();
}

class _PatientsListScreenState extends State<PatientsListScreen> {
  final _searchCtrl = TextEditingController();
  final _excel = ExcelService();

  List<PatientModel> _patients = [];
  ClinicStats? _stats;
  bool _statsExpanded = true;
  bool _busy = false;
  bool _excelBusy = false;
  bool _printBusy = false;

  /// المرضى المحددون للطباعة الجماعية (بترتيب التحديد). يبقى التحديد
  /// محفوظاً عند تغيير البحث، فيمكن جمع مرضى من عدة عمليات بحث.
  final Map<int, PatientModel> _selected = {};
  bool get _selecting => _selected.isNotEmpty;

  void _toggleSelect(PatientModel p) {
    if (p.id == null) return;
    setState(() {
      if (_selected.remove(p.id) == null) _selected[p.id!] = p;
    });
  }

  void _selectAllVisible() {
    setState(() {
      final allIn = _patients.every((p) => _selected.containsKey(p.id));
      for (final p in _patients) {
        if (p.id == null) continue;
        if (allIn) {
          _selected.remove(p.id);
        } else {
          _selected[p.id!] = p;
        }
      }
    });
  }

  /// طباعة جماعية: صفحة A5 لكل مريض بآخر فحصين له (الأقدم أعلى الصفحة)،
  /// أو فحصه الوحيد في الأعلى. المريض بلا فحوصات يُتخطّى مع تنبيه.
  Future<void> _printSelected() async {
    setState(() => _printBusy = true);
    try {
      final pages = <List<EyeExamModel>>[];
      final skipped = <String>[];
      for (final p in _selected.values) {
        // getPatientExams مرتبة من الأحدث للأقدم (id DESC).
        final exams = await DatabaseHelper.instance.getPatientExams(p.id!);
        if (exams.isEmpty) {
          skipped.add(p.name);
          continue;
        }
        final lastTwo = exams.take(2).toList().reversed;
        pages.add([
          for (final rec in lastTwo)
            ExamRecordMapper.toModel(
              rec,
              patientName: p.name.isEmpty ? '—' : p.name,
              age: p.age,
              phone: rec.patientPhone ?? p.phone,
              patientCode: p.code,
            ),
        ]);
      }
      if (!mounted) return;
      if (skipped.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('بلا فحوصات (لن يُطبعوا): ${skipped.join('، ')}'),
          ),
        );
      }
      if (pages.isEmpty) return;
      await ReceiptPdfService.printBatch(pages);
      if (mounted) setState(_selected.clear);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ في الطباعة: $e')));
      }
    } finally {
      if (mounted) setState(() => _printBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _refresh();
    _searchCtrl.addListener(() => _refresh(withStats: false));
  }

  Future<void> _loadStats() async {
    try {
      final s = await DatabaseHelper.instance.getStats();
      if (mounted) setState(() => _stats = s);
    } catch (_) {
      // الإحصائيات ثانوية؛ فشلها لا يعطّل القائمة.
    }
  }

  Future<void> _refresh({bool withStats = true}) async {
    if (withStats) _loadStats();
    setState(() => _busy = true);
    try {
      final results = await DatabaseHelper.instance
          .searchPatients(_searchCtrl.text)
          .timeout(const Duration(seconds: 6));
      if (mounted) setState(() => _patients = results);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPatient(PatientModel p) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PatientDetailScreen(patientId: p.id!)),
    );
    if (mounted) _refresh();
  }

  /// حوار إضافة مريض جديد (ID FOR SICK + اسم + عمر + هاتف).
  /// رقم المريض إجباري وفريد، مع اقتراح تلقائي لآخر رقم + 1.
  Future<void> _addPatient() async {
    final suggested = await DatabaseHelper.instance.suggestNextPatientCode();
    if (!mounted) return;

    final result = await showDialog<PatientModel>(
      context: context,
      builder: (ctx) => _AddPatientDialog(suggestedCode: suggested),
    );

    if (result == null) return;
    try {
      // منع تكرار رقم المريض الثابت.
      final codeDup = await DatabaseHelper.instance.findPatientByCode(
        result.code,
      );
      if (!mounted) return;
      if (codeDup != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'رقم المريض "${result.code}" مستخدم للمريض "${codeDup.name}"',
            ),
          ),
        );
        await _openPatient(codeDup);
        return;
      }
      // منع التكرار بنفس الاسم والهاتف.
      final dup = await DatabaseHelper.instance.findDuplicate(
        name: result.name,
        phone: result.phone,
      );
      if (!mounted) return;
      if (dup != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('المريض "${dup.name}" موجود مسبقاً — تم فتحه'),
          ),
        );
        await _openPatient(dup);
        return;
      }
      final id = await DatabaseHelper.instance.insertPatient(result);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت إضافة المريض'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _refresh();
      // فتح تفاصيل المريض الجديد مباشرة لبدء فحص له.
      final created = await DatabaseHelper.instance.getPatientById(id);
      if (created != null && mounted) await _openPatient(created);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _confirmDelete(PatientModel p) async {
    if (p.id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المريض؟'),
        content: Text(
          'سيُحذف "${p.name}" نهائياً مع كل فحوصاته.\nلا يمكن التراجع.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await DatabaseHelper.instance.deletePatient(p.id!);
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم حذف المريض وفحوصاته')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _exportExcel() async {
    setState(() => _excelBusy = true);
    try {
      final path = await _excel.exportAndShare();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم إنشاء الملف ومشاركته:\n$path')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
        );
      }
    } finally {
      if (mounted) setState(() => _excelBusy = false);
    }
  }

  Future<void> _importExcel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استيراد نسخة احتياطية؟'),
        content: const Text(
          'اختر ملف Excel (.xlsx) سيُستعاد في قاعدة البيانات.\nالسجلات المتطابقة ستُتخطى تلقائياً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('اختيار ملف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _excelBusy = true);
    try {
      final r = await _excel.pickAndImport();
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم الاستيراد: ${r.patientsAdded} مريض + ${r.examsAdded} فحص جديد',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
        );
      }
    } finally {
      if (mounted) setState(() => _excelBusy = false);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final pad = compact ? 10.0 : 14.0;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: PopScope(
        // زر الرجوع يلغي التحديد أولاً بدل الخروج.
        canPop: !_selecting,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(_selected.clear);
        },
        child: Scaffold(
          appBar: _selecting
              ? _selectionAppBar()
              : AppBar(
                  title: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('المرضى'),
                      Text(
                        'القائمة الرئيسية — اختر مريضاً لعرض فحوصاته',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    if (_excelBusy)
                      const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else ...[
                      IconButton(
                        tooltip: 'استيراد Excel',
                        onPressed: _importExcel,
                        icon: const Icon(Icons.upload_file_outlined),
                      ),
                      IconButton(
                        tooltip: 'تصدير Excel',
                        onPressed: _exportExcel,
                        icon: const Icon(Icons.ios_share_outlined),
                      ),
                    ],
                    const SizedBox(width: 4),
                  ],
                ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
                    sliver: SliverToBoxAdapter(
                      child: ClinicStatsPanel(
                        stats: _stats,
                        expanded: _statsExpanded,
                        onToggle: () =>
                            setState(() => _statsExpanded = !_statsExpanded),
                      ),
                    ),
                  ),
                  // شريط البحث يبقى مثبتاً أعلى الشاشة عند التمرير.
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _PinnedHeader(
                      height: 76,
                      child: Material(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(pad, 10, pad, 7),
                              child: TextField(
                                controller: _searchCtrl,
                                decoration: InputDecoration(
                                  labelText: 'بحث: ID FOR SICK، الاسم، الهاتف',
                                  hintText: 'مثال: 5، أحمد، 0771',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: _searchCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(
                                            Icons.clear_rounded,
                                            size: 18,
                                          ),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            _refresh();
                                          },
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            SizedBox(
                              height: 3,
                              child: _busy
                                  ? const LinearProgressIndicator(minHeight: 3)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_patients.isEmpty && !_busy)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _emptyState(),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 6, pad, pad + 72),
                      sliver: SliverList.separated(
                        itemCount: _patients.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => _patientTile(_patients[i]),
                      ),
                    ),
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _addPatient,
            icon: const Icon(Icons.person_add_alt_rounded),
            label: const Text(
              'مريض جديد',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _selectionAppBar() {
    final allIn =
        _patients.isNotEmpty &&
        _patients.every((p) => _selected.containsKey(p.id));
    return AppBar(
      leading: IconButton(
        tooltip: 'إلغاء التحديد',
        icon: const Icon(Icons.close_rounded),
        onPressed: () => setState(_selected.clear),
      ),
      title: Text('محدد: ${_selected.length}'),
      actions: [
        IconButton(
          tooltip: allIn ? 'إلغاء تحديد الظاهرين' : 'تحديد كل الظاهرين',
          icon: Icon(allIn ? Icons.deselect_rounded : Icons.select_all_rounded),
          onPressed: _patients.isEmpty ? null : _selectAllVisible,
        ),
        if (_printBusy)
          const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          )
        else
          IconButton(
            tooltip: 'طباعة المحددين (آخر فحصين لكل مريض)',
            icon: const Icon(Icons.print_rounded),
            onPressed: _printSelected,
          ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _patientTile(PatientModel p) {
    final initial = p.name.isNotEmpty ? p.name.characters.first : '؟';
    final selected = _selected.containsKey(p.id);
    return Card(
      color: selected ? AppTheme.primary.withValues(alpha: 0.10) : null,
      child: ListTile(
        selected: selected,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: selected
              ? AppTheme.primary
              : AppTheme.primary.withValues(alpha: 0.12),
          child: selected
              ? const Icon(Icons.check_rounded, color: Colors.white)
              : Text(
                  initial,
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
        title: Text(
          p.name,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (p.phone.isNotEmpty) _miniChip(Icons.phone_outlined, p.phone),
            if (p.age.isNotEmpty)
              _miniChip(Icons.cake_outlined, 'العمر ${p.age}'),
            _miniChip(
              Icons.badge_outlined,
              p.code.isNotEmpty ? 'ID FOR SICK ${p.code}' : 'مريض #${p.id}',
            ),
          ],
        ),
        trailing: _selecting
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'حذف المريض',
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 21,
                      color: Colors.red,
                    ),
                    onPressed: () => _confirmDelete(p),
                  ),
                  const Icon(Icons.chevron_left_rounded),
                ],
              ),
        // ضغطة مطوّلة تبدأ التحديد للطباعة الجماعية، وأثناء التحديد
        // تكفي النقرة العادية.
        onTap: () => _selecting ? _toggleSelect(p) : _openPatient(p),
        onLongPress: () => _toggleSelect(p),
      ),
    );
  }

  Widget _miniChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: Colors.grey.shade500),
        const SizedBox(width: 3),
        Text(
          text,
          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
        ),
      ],
    );
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.people_outline_rounded,
                size: 38,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'لا يوجد مرضى بعد',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'اضغط "مريض جديد" لإضافة أول مريض، ثم ادخل عليه لإنشاء فحص.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}

/// رأس ثابت الارتفاع يُستخدم لتثبيت شريط البحث أثناء التمرير.
class _PinnedHeader extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;

  _PinnedHeader({required this.height, required this.child});

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      SizedBox.expand(child: child);

  @override
  bool shouldRebuild(_PinnedHeader old) => true;
}

/// ديالوج إضافة مريض جديد.
///
/// يملك الـ Controllers والـ FocusNodes الخاصة به ويتخلص منها في [dispose]
/// الخاص به — أي بعد انتهاء أنيميشن إغلاق الديالوج وخروج حقول الإدخال من
/// الشجرة. هذا يمنع خطأ `A FocusNode was used after being disposed` الذي كان
/// يحدث عند إنشاء هذه الكائنات في [_PatientsListScreenState._addPatient]
/// والتخلص منها فور رجوع `showDialog` بينما الديالوج ما زال يُعاد بناؤه
/// أثناء الـ pop-reverse animation.
class _AddPatientDialog extends StatefulWidget {
  final String suggestedCode;

  const _AddPatientDialog({required this.suggestedCode});

  @override
  State<_AddPatientDialog> createState() => _AddPatientDialogState();
}

class _AddPatientDialogState extends State<_AddPatientDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _ageCtrl;
  late final TextEditingController _phoneCtrl;
  late final FocusNode _codeFocus;
  late final FocusNode _nameFocus;
  late final FocusNode _ageFocus;
  late final FocusNode _phoneFocus;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(text: widget.suggestedCode);
    _nameCtrl = TextEditingController();
    _ageCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _codeFocus = FocusNode();
    _nameFocus = FocusNode();
    _ageFocus = FocusNode();
    _phoneFocus = FocusNode();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    _codeFocus.dispose();
    _nameFocus.dispose();
    _ageFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    // إزالة الفوكس قبل الـ pop حتى لا يبقى أي FocusNode مرتبطاً أثناء
    // أنيميشن الإغلاق.
    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
      PatientModel(
        code: _codeCtrl.text.trim(),
        name: _nameCtrl.text.trim(),
        age: _ageCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مريض جديد'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _codeCtrl,
                focusNode: _codeFocus,
                autofocus: true,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => _nameFocus.requestFocus(),
                decoration: const InputDecoration(
                  labelText: 'ID FOR SICK *',
                  hintText: 'رقم المريض الثابت',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'أدخل رقم المريض' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _nameCtrl,
                focusNode: _nameFocus,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => _ageFocus.requestFocus(),
                decoration: const InputDecoration(
                  labelText: 'اسم المريض *',
                  hintText: 'مثال: محمد أحمد',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'أدخل الاسم' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _ageCtrl,
                focusNode: _ageFocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => _phoneFocus.requestFocus(),
                decoration: const InputDecoration(
                  labelText: 'العمر (سنوات)',
                  hintText: 'مثال: 30',
                  prefixIcon: Icon(Icons.cake_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneCtrl,
                focusNode: _phoneFocus,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: false,
                ),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'الهاتف',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.pop(context);
          },
          child: const Text('إلغاء'),
        ),
        FilledButton(onPressed: _submit, child: const Text('حفظ')),
      ],
    );
  }
}
