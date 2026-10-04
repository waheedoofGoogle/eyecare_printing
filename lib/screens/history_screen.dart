import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/data_models.dart';
import '../data/database_helper.dart';
import '../data/exam_record_mapper.dart';
import '../services/excel_service.dart';
import '../services/receipt_pdf_service.dart';
import '../theme/app_theme.dart';
import 'exam_form_screen.dart';

/// السجل والأرشيف: بحث لحظي بالاسم/الهاتف/ID/التاريخ + النسخ الاحتياطي Excel.
class HistoryScreen extends StatefulWidget {
  /// يتحدث السجل تلقائياً عند ظهور التبويب بعد حفظ فحص جديد.
  final bool visible;

  const HistoryScreen({super.key, this.visible = true});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _searchCtrl = TextEditingController();
  final _excel = ExcelService();

  List<PatientModel> _patients = [];
  PatientModel? _selectedPatient;
  List<ExamRecord> _exams = [];
  bool _busy = false;
  bool _excelBusy = false;

  @override
  void initState() {
    super.initState();
    // لا نفتح القاعدة قبل ظهور التبويب فعلياً.
    if (widget.visible) _refresh();
    _searchCtrl.addListener(_onQueryChanged);
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible && _selectedPatient == null) {
      _refresh();
    }
  }

  void _onQueryChanged() {
    if (_selectedPatient != null) return;
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _busy = true);
    try {
      final results = await DatabaseHelper.instance
          .searchPatients(_searchCtrl.text)
          .timeout(const Duration(seconds: 6));
      if (mounted) setState(() => _patients = results);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPatient(PatientModel p) async {
    setState(() => _busy = true);
    try {
      final exams = await DatabaseHelper.instance
          .getPatientExams(p.id!)
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      setState(() {
        _selectedPatient = p;
        _exams = exams;
        _busy = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  void _closePatient() {
    setState(() => _selectedPatient = null);
    _refresh();
  }

  // ── طباعة / تعديل / حذف ──

  Future<void> _printRecord(ExamRecord rec) async {
    final model = ExamRecordMapper.toModel(
      rec,
      patientName: rec.patientName ?? _selectedPatient?.name ?? '',
      age: _selectedPatient?.age ?? '',
      phone: rec.patientPhone ?? _selectedPatient?.phone ?? '',
    );
    if (model.patientName.isEmpty) {
      model.patientName = '—';
    }
    final position = await _askPrintPosition();
    if (position == null || !mounted) return;
    try {
      await ReceiptPdfService.printReceiptPage(model, position: position);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ في الطباعة: $e')));
      }
    }
  }

  /// حوار اختيار موضع الطباعة على ورقة A5 (علوي / سفلي).
  Future<PrintPosition?> _askPrintPosition() {
    return showDialog<PrintPosition>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('موضع الطباعة على A5؟'),
        content: const Text('اختر القسم الذي سيُطبع فيه التقرير (النصف الآخر يبقى فارغاً).'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, PrintPosition.top),
            icon: const Icon(Icons.vertical_align_top_rounded, size: 18),
            label: const Text('علوي'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, PrintPosition.bottom),
            icon: const Icon(Icons.vertical_align_bottom_rounded, size: 18),
            label: const Text('سفلي'),
          ),
        ],
      ),
    );
  }

  /// فحص جديد لمريض موجود: ينقل بيانات المريض إلى شاشة الإدخال
  /// (الاسم/العمر/الهاتف + patientId) مع خانات فحص فارغة وID يدوي فارغ.
  Future<void> _newExamForPatient(PatientModel p) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExamFormScreen(prefillPatient: p),
      ),
    );
    if (!mounted) return;
    if (_selectedPatient != null) {
      await _openPatient(_selectedPatient!);
    } else {
      await _refresh();
    }
  }

  Future<void> _editRecord(ExamRecord rec) async {
    final model = ExamRecordMapper.toModel(
      rec,
      patientName: rec.patientName ?? _selectedPatient?.name ?? '',
      age: _selectedPatient?.age ?? '',
      phone: rec.patientPhone ?? _selectedPatient?.phone ?? '',
    );
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ExamFormScreen(
          initialExam: model,
          patientId: rec.patientId,
          examId: rec.id,
        ),
      ),
    );
    if (ok == true || mounted) {
      if (_selectedPatient != null) await _openPatient(_selectedPatient!);
      await _refresh();
    }
  }

  Future<void> _confirmDelete(ExamRecord rec) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الفحص؟'),
        content: Text('سيُحذف الفحص ${rec.code} نهائياً من الأرشيف.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await DatabaseHelper.instance.deleteExam(rec.id!);
      if (_selectedPatient != null) await _openPatient(_selectedPatient!);
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حذف الفحص')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  /// حذف مريض نهائياً مع كل فحوصاته (CASCADE في القاعدة).
  Future<void> _confirmDeletePatient(PatientModel p) async {
    if (p.id == null) return;
    var examCount = 0;
    if (_selectedPatient?.id == p.id) {
      examCount = _exams.length;
    } else {
      try {
        final exams = await DatabaseHelper.instance
            .getPatientExams(p.id!)
            .timeout(const Duration(seconds: 6));
        examCount = exams.length;
      } catch (_) {
        examCount = 0;
      }
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المريض؟'),
        content: Text(
          'سيُحذف المريض "${p.name}" نهائياً'
          '${examCount > 0 ? ' مع $examCount فحص مرتبط' : ''}.\n'
          'لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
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
      if (!mounted) return;
      if (_selectedPatient?.id == p.id) {
        setState(() {
          _selectedPatient = null;
          _exams = [];
        });
      }
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حذف المريض وفحوصاته')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  void _patientActions(PatientModel p) {
    showModalBottomSheet(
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
                p.name,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('فتح فحوصات المريض'),
              onTap: () {
                Navigator.pop(ctx);
                _openPatient(p);
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('فحص جديد لهذا المريض'),
              onTap: () {
                Navigator.pop(ctx);
                _newExamForPatient(p);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('حذف المريض وفحوصاته',
                  style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                _confirmDeletePatient(p);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _examActions(ExamRecord rec) {
    showModalBottomSheet(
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
                '${rec.code} — ${rec.date}',
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('فتح للتعديل'),
              onTap: () {
                Navigator.pop(ctx);
                _editRecord(rec);
              },
            ),
            ListTile(
              leading: const Icon(Icons.print_outlined),
              title: const Text('إعادة الطباعة (نصف A5)'),
              onTap: () {
                Navigator.pop(ctx);
                _printRecord(rec);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('حذف الفحص',
                  style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                _confirmDelete(rec);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Excel: تصدير / استيراد ──

  Future<void> _exportExcel() async {
    setState(() => _excelBusy = true);
    try {
      final path = await _excel.exportAndShare();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تم إنشاء الملف ومشاركته:\n$path')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$e'),
          backgroundColor: Colors.red.shade700,
        ));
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
            'اختر ملف Excel (.xlsx) سيُستعاد في قاعدة البيانات.\n'
            'السجلات المتطابقة ستُتخطى تلقائياً بدون تكرار.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('اختيار ملف')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _excelBusy = true);
    try {
      final r = await _excel.pickAndImport();
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'تم الاستيراد: ${r.patientsAdded} مريض + ${r.examsAdded} فحص جديد'
              ' (تُخطّي: ${r.patientsSkipped + r.examsSkipped} سجل مكرر)'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$e'),
          backgroundColor: Colors.red.shade700,
        ));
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
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_selectedPatient == null ? 'السجل والبحث' : 'فحوصات المريض'),
              if (_selectedPatient != null)
                Text(_selectedPatient!.name,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: Colors.white70)),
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
                      strokeWidth: 2, color: Colors.white),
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
            constraints: const BoxConstraints(maxWidth: 1200),
            child: _selectedPatient == null ? _buildSearchTab() : _buildExamsTab(),
          ),
        ),
        floatingActionButton: _selectedPatient == null
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _newExamForPatient(_selectedPatient!),
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'فحص جديد',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
      ),
    );
  }

  // ── تبويب البحث ──

  Widget _buildSearchTab() {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final pad = compact ? 10.0 : 14.0;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 8),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              labelText: 'بحث لحظي: الاسم، الهاتف، ID، التاريخ',
              hintText: 'مثال: أحمد، 0771، 20260101',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        _refresh();
                      },
                    )
                  : null,
            ),
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: _patients.isEmpty && !_busy
              ? _emptyState(
                  icon: Icons.people_outline_rounded,
                  title: 'لا يوجد سجل بعد',
                  message: 'ابدأ بإدخال فحص جديد ثم احفظه ليظهر هنا.')
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(pad, 6, pad, pad),
                  itemCount: _patients.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _patientTile(_patients[i]),
                ),
        ),
      ],
    );
  }

  Widget _patientTile(PatientModel p) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final initial = p.name.isNotEmpty ? p.name.characters.first : '؟';
    return Card(
      child: ListTile(
        dense: compact,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
          child: Text(initial,
              style: const TextStyle(
                  color: AppTheme.primary, fontWeight: FontWeight.w800)),
        ),
        title: Text(p.name,
            style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (p.phone.isNotEmpty)
              _miniChip(Icons.phone_outlined, p.phone),
            if (p.age.isNotEmpty) _miniChip(Icons.cake_outlined, p.age),
            _miniChip(Icons.badge_outlined, 'ID ${p.id}'),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'حذف المريض',
              icon: const Icon(Icons.delete_outline,
                  size: 21, color: Colors.red),
              onPressed: () => _confirmDeletePatient(p),
            ),
            IconButton(
              tooltip: 'خيارات',
              icon: const Icon(Icons.more_vert_rounded, size: 21),
              onPressed: () => _patientActions(p),
            ),
            const Icon(Icons.chevron_left_rounded),
          ],
        ),
        onTap: () => _openPatient(p),
        onLongPress: () => _patientActions(p),
      ),
    );
  }

  Widget _miniChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: Colors.grey.shade500),
        const SizedBox(width: 3),
        Text(text,
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700)),
      ],
    );
  }

  // ── تبويب فحوصات المريض ──

  Widget _buildExamsTab() {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final pad = compact ? 10.0 : 14.0;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _closePatient,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    tooltip: 'رجوع',
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_selectedPatient!.name,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (_selectedPatient!.phone.isNotEmpty)
                              _miniChip(Icons.phone_outlined,
                                  _selectedPatient!.phone),
                            if (_selectedPatient!.age.isNotEmpty)
                              _miniChip(Icons.cake_outlined,
                                  'العمر ${_selectedPatient!.age}'),
                            _miniChip(
                                Icons.summarize_outlined,
                                '${_exams.length} فحص'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () =>
                        _confirmDeletePatient(_selectedPatient!),
                    icon: const Icon(Icons.delete_outline,
                        color: Colors.red),
                    tooltip: 'حذف المريض وفحوصاته',
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: _exams.isEmpty
              ? _emptyState(
                  icon: Icons.summarize_outlined,
                  title: 'لا توجد فحوصات لهذا المريض',
                  message: 'احفظ فحصاً جديداً من تبويب الإدخال.')
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(pad, 10, pad, pad),
                  itemCount: _exams.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _examTile(_exams[i]),
                ),
        ),
      ],
    );
  }

  Widget _examTile(ExamRecord rec) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Card(
      child: ListTile(
        dense: compact,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppTheme.teal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.receipt_long_rounded,
              color: AppTheme.teal, size: 24),
        ),
        title: Text(rec.code,
            style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          '${rec.date}${rec.notes.isEmpty ? '' : ' • ${rec.notes}'}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'إعادة الطباعة',
              icon: const Icon(Icons.print_outlined, size: 21),
              onPressed: () => _printRecord(rec),
            ),
            IconButton(
              tooltip: 'خيارات',
              icon: const Icon(Icons.more_vert_rounded, size: 21),
              onPressed: () => _examActions(rec),
            ),
          ],
        ),
        onTap: () => _examActions(rec),
      ),
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
  }) {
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
              child: Icon(icon, size: 38, color: AppTheme.primary),
            ),
            const SizedBox(height: 14),
            Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(message,
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: 13, color: Colors.grey.shade600)),
          ],
        ),
      ),
    );
  }
}
