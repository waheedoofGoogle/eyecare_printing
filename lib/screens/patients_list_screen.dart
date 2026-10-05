import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/data_models.dart';
import '../data/database_helper.dart';
import '../services/excel_service.dart';
import '../theme/app_theme.dart';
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
  bool _busy = false;
  bool _excelBusy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _searchCtrl.addListener(_refresh);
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
    final codeCtrl = TextEditingController(text: suggested);
    final nameCtrl = TextEditingController();
    final ageCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final codeFocus = FocusNode();
    final nameFocus = FocusNode();
    final ageFocus = FocusNode();
    final phoneFocus = FocusNode();
    final formKey = GlobalKey<FormState>();
    void submit(BuildContext ctx) {
      if (!(formKey.currentState?.validate() ?? false)) return;
      Navigator.pop(
        ctx,
        PatientModel(
          code: codeCtrl.text.trim(),
          name: nameCtrl.text.trim(),
          age: ageCtrl.text.trim(),
          phone: phoneCtrl.text.trim(),
          createdAt: DateTime.now().toIso8601String(),
        ),
      );
    }

    final result = await showDialog<PatientModel>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مريض جديد'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: codeCtrl,
                  focusNode: codeFocus,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => nameFocus.requestFocus(),
                  decoration: const InputDecoration(
                    labelText: 'ID FOR SICK *',
                    hintText: 'رقم المريض الثابت',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'أدخل رقم المريض'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: nameCtrl,
                  focusNode: nameFocus,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => ageFocus.requestFocus(),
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
                  controller: ageCtrl,
                  focusNode: ageFocus,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => phoneFocus.requestFocus(),
                  decoration: const InputDecoration(
                    labelText: 'العمر (سنوات)',
                    hintText: 'مثال: 30',
                    prefixIcon: Icon(Icons.cake_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phoneCtrl,
                  focusNode: phoneFocus,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: false,
                  ),
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => submit(ctx),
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
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(onPressed: () => submit(ctx), child: const Text('حفظ')),
        ],
      ),
    );
    codeCtrl.dispose();
    nameCtrl.dispose();
    ageCtrl.dispose();
    phoneCtrl.dispose();
    codeFocus.dispose();
    nameFocus.dispose();
    ageFocus.dispose();
    phoneFocus.dispose();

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
      child: Scaffold(
        appBar: AppBar(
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
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, pad, pad, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      labelText: 'بحث: ID FOR SICK، الاسم، الهاتف',
                      hintText: 'مثال: 5، أحمد، 0771',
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
                      ? _emptyState()
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(pad, 6, pad, pad),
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
    );
  }

  Widget _patientTile(PatientModel p) {
    final initial = p.name.isNotEmpty ? p.name.characters.first : '؟';
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
          child: Text(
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
        trailing: Row(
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
        onTap: () => _openPatient(p),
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
