import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/data_models.dart';
import '../theme/app_theme.dart';

/// لوحة إحصائيات شاملة قابلة للطي تُعرض أعلى الشاشة الرئيسية.
class ClinicStatsPanel extends StatelessWidget {
  final ClinicStats? stats;
  final bool expanded;
  final VoidCallback onToggle;

  const ClinicStatsPanel({
    super.key,
    required this.stats,
    required this.expanded,
    required this.onToggle,
  });

  static const _weekdays = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.insights_rounded,
                    color: AppTheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'الإحصائيات',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s == null
                          ? 'جارٍ الحساب…'
                          : expanded
                          ? ''
                          : '${s.totalPatients} مريض · ${s.totalExams} فحص · '
                                'اليوم ${s.examsToday}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: Colors.grey.shade600,
                  ),
                ],
              ),
            ),
          ),
          if (expanded && s != null) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= 640;
                  final charts = [
                    _section('الفحوصات — آخر 7 أيام', _weekChart(s)),
                    _section('توزيع الأعمار', _ageChart(s)),
                  ];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _kpiGrid(s, c.maxWidth),
                      const SizedBox(height: 12),
                      if (wide)
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: charts[0]),
                              const SizedBox(width: 12),
                              Expanded(child: charts[1]),
                            ],
                          ),
                        )
                      else ...[
                        charts[0],
                        const SizedBox(height: 10),
                        charts[1],
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kpiGrid(ClinicStats s, double width) {
    final tiles = [
      _Kpi(
        Icons.people_alt_rounded,
        'إجمالي المرضى',
        '${s.totalPatients}',
        AppTheme.primary,
        sub: 'جديد هذا الشهر: ${s.newPatientsMonth}',
      ),
      _Kpi(
        Icons.assignment_rounded,
        'إجمالي الفحوصات',
        '${s.totalExams}',
        AppTheme.teal,
        sub: 'متوسط ${s.examsPerPatient.toStringAsFixed(1)} لكل مريض',
      ),
      _Kpi(
        Icons.today_rounded,
        'فحوصات اليوم',
        '${s.examsToday}',
        Colors.orange.shade700,
        sub: 'مرضى جدد اليوم: ${s.newPatientsToday}',
      ),
      _Kpi(
        Icons.date_range_rounded,
        'آخر 7 أيام',
        '${s.examsWeek}',
        Colors.indigo,
        sub: 'هذا الشهر: ${s.examsMonth}',
      ),
      _Kpi(
        Icons.person_off_outlined,
        'بلا فحوصات',
        '${s.patientsWithoutExams}',
        Colors.red.shade600,
        sub: s.totalPatients == 0
            ? '—'
            : '${(s.patientsWithoutExams * 100 / s.totalPatients).round()}% من المرضى',
      ),
      _Kpi(
        Icons.cake_rounded,
        'متوسط العمر',
        s.avgAge == null ? '—' : s.avgAge!.toStringAsFixed(1),
        Colors.purple,
        sub: 'سنة',
      ),
    ];
    final cols = width >= 760
        ? 6
        : width >= 480
        ? 3
        : 2;
    const gap = 8.0;
    final tileW = (width - gap * (cols - 1)) / cols;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final t in tiles) SizedBox(width: tileW, child: _kpiTile(t)),
      ],
    );
  }

  Widget _kpiTile(_Kpi k) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: k.color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: k.color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(k.icon, size: 16, color: k.color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  k.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            k.value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: k.color,
              height: 1.1,
            ),
          ),
          if (k.sub != null)
            Text(
              k.sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
            ),
        ],
      ),
    );
  }

  Widget _section(String title, Widget child) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  /// أعمدة الفحوصات اليومية لآخر 7 أيام (اليوم في النهاية).
  Widget _weekChart(ClinicStats s) {
    final data = s.examsLast7Days;
    final maxV = math.max(1, data.fold<int>(0, math.max));
    final now = DateTime.now();
    const barMaxH = 64.0;
    return SizedBox(
      height: barMaxH + 34,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < data.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      '${data[i]}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: data[i] == 0
                            ? Colors.grey.shade400
                            : Colors.grey.shade800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      height: math.max(3, barMaxH * data[i] / maxV),
                      decoration: BoxDecoration(
                        color: i == data.length - 1
                            ? AppTheme.primary
                            : AppTheme.primary.withValues(alpha: 0.45),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      i == data.length - 1
                          ? 'اليوم'
                          : _weekdays[now
                                    .subtract(
                                      Duration(days: data.length - 1 - i),
                                    )
                                    .weekday -
                                1],
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// أشرطة أفقية لتوزيع الفئات العمرية.
  Widget _ageChart(ClinicStats s) {
    const labels = [
      'أقل من 18',
      '18 – 40',
      '41 – 60',
      'أكثر من 60',
      'غير محدد',
    ];
    final colors = [
      Colors.lightBlue,
      AppTheme.teal,
      Colors.orange.shade700,
      Colors.purple,
      Colors.grey,
    ];
    final total = math.max(1, s.ageGroups.fold<int>(0, (a, b) => a + b));
    return Column(
      children: [
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5),
            child: Row(
              children: [
                SizedBox(
                  width: 70,
                  child: Text(
                    labels[i],
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: s.ageGroups[i] / total,
                      minHeight: 9,
                      color: colors[i],
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                SizedBox(
                  width: 60,
                  child: Text(
                    '${s.ageGroups[i]} (${(s.ageGroups[i] * 100 / total).round()}%)',
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Kpi {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final String? sub;
  const _Kpi(this.icon, this.label, this.value, this.color, {this.sub});
}
