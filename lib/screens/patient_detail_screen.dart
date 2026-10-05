import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/data_models.dart';
import '../data/database_helper.dart';
import '../data/exam_record_mapper.dart';
import '../services/receipt_pdf_service.dart';
import '../theme/app_theme.dart';
import 'exam_form_screen.dart';

/// شاشة المريض: بياناته + قائمة فحوصاته + زر فحص جديد ينتمي له.
/// رقم المريض (ID FOR SICK) ثابت في بياناته، ورقم الفحص يُحدد يدوياً
/// داخل شاشة الإدخال لكل زيارة.
class PatientDetailScreen extends StatefulWidget {
  final int patientId;

  const PatientDetailScreen({super.key, required this.patientId});

  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<PatientDetailScreen> {
  PatientModel? _patient;
  List<ExamRecord> _exams = [];
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    try {
      final p = await DatabaseHelper.instance.getPatientById(widget.patientId);
      final exams = await DatabaseHelper.instance
          .getPatientExams(widget.patientId)
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      setState(() {
        _patient = p;
        _exams = exams;
        _busy = false;
      });
      if (p == null && mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// فحص جديد لهذا المريض: يفتح شاشة الإدخال مرتبطة بالمريض،
  /// وID الفحص يُدخل يدوياً هناك.
  Future<void> _newExam() async {
    if (_patient == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ExamFormScreen(prefillPatient: _patient),
      ),
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> _editExam(ExamRecord rec) async {
    final model = ExamRecordMapper.toModel(
      rec,
      patientName: _patient?.name ?? rec.patientName ?? '',
      age: _patient?.age ?? '',
      phone: rec.patientPhone ?? _patient?.phone ?? '',
      patientCode: _patient?.code ?? '',
    );
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ExamFormScreen(
          initialExam: model,
          patientId: rec.patientId,
          examId: rec.id,
        ),
      ),
    );
    if ((changed == true || mounted) && mounted) await _load();
  }

  Future<void> _printExam(ExamRecord rec) async {
    final model = ExamRecordMapper.toModel(
      rec,
      patientName: _patient?.name ?? rec.patientName ?? '',
      age: _patient?.age ?? '',
      phone: rec.patientPhone ?? _patient?.phone ?? '',
      patientCode: _patient?.code ?? '',
    );
    if (model.patientName.isEmpty) model.patientName = '—';
    final position = await showDialog<PrintPosition>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('موضع الطباعة على A5؟'),
        content: const Text(
          'اختر القسم الذي سيُطبع فيه التقرير (النصف الآخر يبقى فارغاً).',
        ),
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
    if (position == null || !mounted) return;
    try {
      await ReceiptPdfService.printReceiptPage(model, position: position);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ في الطباعة: $e')));
      }
    }
  }

  Future<void> _confirmDeleteExam(ExamRecord rec) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الفحص؟'),
        content: Text('سيُحذف الفحص ${rec.code} نهائياً.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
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
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم حذف الفحص')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  /// تعديل بيانات المريض (ID FOR SICK + الاسم/العمر/الهاتف).
  Future<void> _editPatient() async {
    final p = _patient;
    if (p == null) return;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _EditPatientDialog(patient: p),
    );
    if (result == null) return;
    final newCode = (result['code'] ?? '').trim();
    final newName = (result['name'] ?? '').trim();
    final newAge = (result['age'] ?? '').trim();
    final newPhone = (result['phone'] ?? '').trim();
    try {
      // منع تكرار رقم المريض الثابت لمريض آخر.
      final owner = await DatabaseHelper.instance.findPatientByCode(newCode);
      if (owner != null && owner.id != p.id) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'رقم المريض "$newCode" مستخدم للمريض "${owner.name}"',
              ),
            ),
          );
        }
        return;
      }
      await DatabaseHelper.instance.updatePatient(
        PatientModel(
          id: p.id,
          code: newCode,
          name: newName,
          age: newAge,
          phone: newPhone,
          createdAt: p.createdAt,
        ),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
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
                'فحص ${rec.code} — ${rec.date}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('فتح للتعديل'),
              onTap: () {
                Navigator.pop(ctx);
                _editExam(rec);
              },
            ),
            ListTile(
              leading: const Icon(Icons.print_outlined),
              title: const Text('إعادة الطباعة (نصف A5)'),
              onTap: () {
                Navigator.pop(ctx);
                _printExam(rec);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text(
                'حذف الفحص',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _confirmDeleteExam(rec);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final pad = compact ? 10.0 : 14.0;
    final p = _patient;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ملف المريض'),
              if (p != null)
                Text(
                  '${p.name} • ${p.code.isNotEmpty ? 'ID FOR SICK ${p.code}' : 'مريض #${p.id}'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Colors.white70,
                  ),
                ),
            ],
          ),
          actions: [
            if (p != null)
              IconButton(
                tooltip: 'تعديل بيانات المريض',
                onPressed: _editPatient,
                icon: const Icon(Icons.edit_outlined),
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _busy
                ? const Center(child: CircularProgressIndicator())
                : p == null
                ? const Text('المريض غير موجود')
                : Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
                        child: _patientHeader(p),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.receipt_long_rounded,
                              size: 18,
                              color: AppTheme.teal,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'الفحوصات (${_exams.length})',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Flexible(
                              child: Text(
                                'رقم الفحص لكل زيارة — والـ PDF يطبع ID FOR SICK',
                                textAlign: TextAlign.end,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _exams.isEmpty
                            ? _emptyExams()
                            : ListView.separated(
                                padding: EdgeInsets.fromLTRB(pad, 8, pad, pad),
                                itemCount: _exams.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, i) => _examTile(_exams[i]),
                              ),
                      ),
                    ],
                  ),
          ),
        ),
        floatingActionButton: p == null
            ? null
            : FloatingActionButton.extended(
                onPressed: _newExam,
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'فحص جديد',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
      ),
    );
  }

  Widget _patientHeader(PatientModel p) {
    final initial = p.name.isNotEmpty ? p.name.characters.first : '؟';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
              child: Text(
                initial,
                style: const TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      if (p.phone.isNotEmpty)
                        _mini(Icons.phone_outlined, p.phone),
                      if (p.age.isNotEmpty)
                        _mini(Icons.cake_outlined, 'العمر ${p.age}'),
                      _mini(
                        Icons.badge_outlined,
                        p.code.isNotEmpty
                            ? 'ID FOR SICK ${p.code}'
                            : 'مريض #${p.id}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mini(IconData icon, String text) {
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

  Widget _examTile(ExamRecord rec) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppTheme.teal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.receipt_long_rounded,
            color: AppTheme.teal,
            size: 24,
          ),
        ),
        title: Text(
          'فحص ${rec.code}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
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
              onPressed: () => _printExam(rec),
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

  Widget _emptyExams() {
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
                color: AppTheme.teal.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.summarize_outlined,
                size: 38,
                color: AppTheme.teal,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'لا توجد فحوصات بعد',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'اضغط "فحص جديد" — وسيُطلب رقم الفحص داخل شاشة الإدخال.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}

/// ديالوج تعديل بيانات المريض.
///
/// يملك الـ Controllers والـ FocusNodes الخاصة به ويتخلص منها في [dispose]
/// الخاص به — أي بعد انتهاء أنيميشن إغلاق الديالوج وخروج حقول الإدخال من
/// الشجرة. هذا يمنع خطأ `A FocusNode was used after being disposed` الذي
/// كان يحدث عند إنشائها في `_editPatient` والتخلص منها فور رجوع
/// `showDialog` (أو حتى بتأخير 300ms غير مضمون) بينما الديالوج ما زال
/// يُعاد بناؤه أثناء الـ pop-reverse animation.
class _EditPatientDialog extends StatefulWidget {
  final PatientModel patient;

  const _EditPatientDialog({required this.patient});

  @override
  State<_EditPatientDialog> createState() => _EditPatientDialogState();
}

class _EditPatientDialogState extends State<_EditPatientDialog> {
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
    _codeCtrl = TextEditingController(text: widget.patient.code);
    _nameCtrl = TextEditingController(text: widget.patient.name);
    _ageCtrl = TextEditingController(text: widget.patient.age);
    _phoneCtrl = TextEditingController(text: widget.patient.phone);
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
    Navigator.pop(context, <String, String>{
      'code': _codeCtrl.text.trim(),
      'name': _nameCtrl.text.trim(),
      'age': _ageCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تعديل بيانات المريض'),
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
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'أدخل رقم المريض'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _nameCtrl,
                focusNode: _nameFocus,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => _ageFocus.requestFocus(),
                decoration: const InputDecoration(labelText: 'الاسم *'),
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
                decoration: const InputDecoration(labelText: 'الهاتف'),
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
