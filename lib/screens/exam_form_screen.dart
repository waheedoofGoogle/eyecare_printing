import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/eye_exam_model.dart';
import '../services/receipt_pdf_service.dart';
import '../theme/app_theme.dart';
import '../widgets/quick_optics_field.dart';

class ExamFormScreen extends StatefulWidget {
  const ExamFormScreen({super.key});

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();

  final Map<String, TextEditingController> _c = {};
  final Map<String, FocusNode> _f = {};
  final List<String> _order = [];

  bool _printing = false;
  DateTime _date = DateTime.now();

  @override
  void initState() {
    super.initState();
    _registerAll();
    _initAutoValues();
    _nameCtrl.addListener(_refresh);
    _ageCtrl.addListener(_refresh);
    for (final ctrl in _c.values) {
      ctrl.addListener(_refresh);
    }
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

  Future<void> _initAutoValues() async {
    _date = DateTime.now();
    _dateCtrl.text = DateFormat('yyyy/MM/dd').format(_date);
    final prefs = await SharedPreferences.getInstance();
    final seq = (prefs.getInt('last_seq') ?? 0) + 1;
    await prefs.setInt('last_seq', seq);
    final id =
        '${DateFormat('yyyyMMdd').format(_date)}-${seq.toString().padLeft(3, '0')}';
    setState(() => _idCtrl.text = id);
  }

  Future<void> _newReceipt() async {
    final hasData = _nameCtrl.text.trim().isNotEmpty ||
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
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('جديد')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final prefs = await SharedPreferences.getInstance();
    final seq = (prefs.getInt('last_seq') ?? 0) + 1;
    await prefs.setInt('last_seq', seq);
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تبديل OD ⇄ OS')),
    );
  }

  EyeExamModel _collect() {
    String g(String k) => _c[k]?.text.trim() ?? '';
    return EyeExamModel(
      patientName: _nameCtrl.text.trim(),
      age: _ageCtrl.text.trim(),
      id: _idCtrl.text.trim(),
      date: _dateCtrl.text.trim(),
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ في الطباعة: $e')));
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
  double get _progress =>
      _totalCount == 0 ? 0 : _filledCount / _totalCount;

  bool _eyeDone(List<String> keys) =>
      keys.every((k) => (_c[k]?.text.trim().isNotEmpty ?? false));

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _idCtrl.dispose();
    _dateCtrl.dispose();
    for (final c in _c.values) {
      c.dispose();
    }
    for (final f in _f.values) {
      f.dispose();
    }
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
              Text('إدخال سريع — إيصال ثلاثي A4',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: Colors.white70)),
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
            constraints: const BoxConstraints(maxWidth: 960),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 110),
              child: Column(
                children: [
                  _heroCard(),
                  const SizedBox(height: 12),
                  _patientCard(),
                  const SizedBox(height: 12),
                  _infoBanner(),
                  const SizedBox(height: 12),
                  // Before / After جنباً إلى جنب على الشاشات العريضة
                  LayoutBuilder(builder: (ctx, cons) {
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
                      return Column(children: [
                        before,
                        const SizedBox(height: 12),
                        after
                      ]);
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: before),
                        const SizedBox(width: 12),
                        Expanded(child: after),
                      ],
                    );
                  }),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (ctx, cons) {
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
                      return Column(children: [
                        top,
                        const SizedBox(height: 12),
                        bottom
                      ]);
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: top),
                        const SizedBox(width: 12),
                        Expanded(child: bottom),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
        bottomSheet: _bottomBar(),
      ),
    );
  }

  // ── البطل: ملخص + تقدم ──

  Widget _heroCard() {
    final name = _nameCtrl.text.trim();
    final initial = name.isNotEmpty ? name.characters.first : '◉';
    final pct = (_progress * 100).round();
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
              offset: const Offset(0, 8)),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54),
                ),
                child: Text(initial,
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'إيصال جديد' : name,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _heroChip(Icons.badge_outlined,
                            _idCtrl.text.isEmpty ? 'ID …' : _idCtrl.text),
                        InkWell(
                          onTap: _pickDate,
                          child: _heroChip(Icons.calendar_today_outlined,
                              _dateCtrl.text.isEmpty ? 'التاريخ' : _dateCtrl.text),
                        ),
                        if (_ageCtrl.text.trim().isNotEmpty)
                          _heroChip(Icons.cake_outlined,
                              'العمر ${_ageCtrl.text.trim()}'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _progressRing(pct),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 8,
              backgroundColor: Colors.white24,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('اكتمال الإدخال $_filledCount/$_totalCount',
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 12)),
              Text('$pct%',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(text,
              style: const TextStyle(
                  fontSize: 11.5,
                  color: Colors.white,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _progressRing(int pct) {
    final ready = _nameCtrl.text.trim().isNotEmpty && pct > 0;
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: _progress,
            strokeWidth: 6,
            backgroundColor: Colors.white24,
            valueColor:
                const AlwaysStoppedAnimation<Color>(Colors.white),
          ),
          Icon(
              ready ? Icons.check_rounded : Icons.edit_outlined,
              color: Colors.white,
              size: 22),
        ],
      ),
    );
  }

  // ── بيانات المريض ──

  Widget _patientCard() {
    return _sectionCard(
      icon: Icons.person_outline_rounded,
      tint: AppTheme.primary,
      title: 'بيانات المريض',
      subtitle: 'الاسم والعمر ورقم الإيصال والتاريخ',
      children: [
        TextField(
          controller: _nameCtrl,
          textInputAction: TextInputAction.next,
          style:
              const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ageCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'العمر',
                  hintText: '30',
                  prefixIcon: Icon(Icons.cake_outlined),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _idCtrl,
                style: const TextStyle(fontWeight: FontWeight.w700),
                decoration: const InputDecoration(
                  labelText: 'ID تلقائي',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _dateCtrl,
                readOnly: true,
                onTap: _pickDate,
                decoration: const InputDecoration(
                  labelText: 'التاريخ',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _infoBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F1FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB9D4F2)),
      ),
      child: const Row(
        children: [
          Icon(Icons.bolt_rounded,
              color: AppTheme.primary, size: 20),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'إدخال خلال 30 ثانية: استخدم ±0.25 بجانب SPH/CYL، والانتقال تلقائي بين الخانات.',
              style: TextStyle(fontSize: 12.5, height: 1.6),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: tint, size: 24),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800)),
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600)),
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
    final odKeys = ['${prefix}_OD_SPH', '${prefix}_OD_CYL', '${prefix}_OD_Axis', '${prefix}_OD_KAVG'];
    final osKeys = ['${prefix}_OS_SPH', '${prefix}_OS_CYL', '${prefix}_OS_Axis', '${prefix}_OS_KAVG'];
    return _sectionCard(
      icon: icon,
      tint: tint,
      title: title,
      subtitle: subtitle,
      actions: [
        IconButton(
          tooltip: 'تبديل OD ⇄ OS',
          onPressed: () => _swapEyes(odKeys, osKeys),
          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
        ),
        IconButton(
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
          keys: odKeys,
          labels: const ['SPH', 'CYL', 'Axis', 'KAVG'],
        ),
        const SizedBox(height: 10),
        _eyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
          keys: osKeys,
          labels: const ['SPH', 'CYL', 'Axis', 'KAVG'],
        ),
        if (extra != null) ...[
          const SizedBox(height: 10),
          extra,
        ],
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
          tooltip: 'تبديل OD ⇄ OS',
          onPressed: () => _swapEyes(odKeys, osKeys),
          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
        ),
        IconButton(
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
          keys: odKeys,
          labels: fields,
        ),
        const SizedBox(height: 10),
        _eyeBlock(
          eye: 'OS',
          arabic: 'اليسرى',
          color: AppTheme.osColor,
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
    required List<String> keys,
    required List<String> labels,
  }) {
    final done = _eyeDone(keys);
    return Container(
      padding: const EdgeInsets.all(10),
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
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.remove_red_eye_outlined,
                        size: 14, color: Colors.white),
                    const SizedBox(width: 5),
                    Text('$eye • $arabic',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              const Spacer(),
              Icon(
                done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                size: 18,
                color: done ? Colors.green : Colors.grey.shade400,
              ),
              const SizedBox(width: 4),
              Text(done ? 'مكتملة' : '…',
                  style: TextStyle(
                      fontSize: 11,
                      color: done ? Colors.green.shade700 : Colors.grey.shade500,
                      fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 12,
            children: [
              for (var i = 0; i < keys.length; i++)
                _fieldFor(keys[i], labels[i], accent: color),
            ],
          ),
        ],
      ),
    );
  }

  Widget _copyButton() {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.tonalIcon(
        onPressed: _quickFill,
        icon: const Icon(Icons.copy_all_rounded, size: 20),
        label: const Text('نسخ After ← إلى Lens Meter  (زر واحد)'),
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
              fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _fieldFor(String key, String label, {required Color accent}) {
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
      showStepper: isDiopter,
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
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, -4)),
        ],
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(18)),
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
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.print_rounded),
                label: const Text('معاينة وطباعة • 3 نسخ'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: _newReceipt,
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: const Text('جديد'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
