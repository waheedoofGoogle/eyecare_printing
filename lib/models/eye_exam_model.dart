/// نموذج بيانات فحص النظر — تقرير نصف A5 (شبكة 2x2).
///  1) Refraction Result: Before/After OD/OS (SPH, CYL, Axis)
///  2) Keratometer: OD/OS (R1+R1Ax, R2+R2Ax, CYL+CYLAx)
///  3) Best Correction: OD/OS (VA, BcVA, SPH, CYL, Axis)
///  4) Auto Lens Meter: OD/OS (SPH, CYL, Axis, ADD)
class EyeExamModel {
  String patientName;
  String age;
  String phone;

  /// رقم المريض الثابت (ID FOR SICK) — هو ما يُطبع في الـ PDF.
  String patientCode;

  /// رقم الفحص/الإيصال — للربط والأرشفة فقط، لا يُطبع.
  String id;
  String date;
  String notes;

  // Refraction Result — Before & After — OD / OS : SPH, CYL, Axis (+KAVG قديم اختياري)
  Map<String, String> refractionBeforeOD;
  Map<String, String> refractionBeforeOS;
  Map<String, String> refractionAfterOD;
  Map<String, String> refractionAfterOS;

  // Keratometer Result — OD / OS : R1, R1Ax, R2, R2Ax, CYL, CYLAx
  Map<String, String> keratoOD;
  Map<String, String> keratoOS;

  // Best Correction — OD / OS : VA, BcVA, SPH, CYL, Axis
  // يُعرض VA و BcVA في عمود واحد بصيغة "VA ⇒ BcVA".
  Map<String, String> bestCorrOD;
  Map<String, String> bestCorrOS;

  // Auto Lens Meter — OD / OS : SPH, CYL, Axis, ADD
  Map<String, String> autoLensOD;
  Map<String, String> autoLensOS;

  // ── حقول قديمة للتوافق مع الأرشيف (قبل تقرير نصف A5) ──
  // تُحفظ/تُقرأ تلقائياً لكن الواجهة الجديدة لا تعتمد عليها.
  Map<String, String> lensMeterTopOD;
  Map<String, String> lensMeterTopOS;
  Map<String, String> lensMeterBottomOD;
  Map<String, String> lensMeterBottomOS;

  EyeExamModel({
    required this.patientName,
    required this.age,
    this.phone = '',
    this.patientCode = '',
    required this.id,
    required this.date,
    this.notes = '',
    required this.refractionBeforeOD,
    required this.refractionBeforeOS,
    required this.refractionAfterOD,
    required this.refractionAfterOS,
    required this.keratoOD,
    required this.keratoOS,
    required this.bestCorrOD,
    required this.bestCorrOS,
    required this.autoLensOD,
    required this.autoLensOS,
    Map<String, String>? lensMeterTopOD,
    Map<String, String>? lensMeterTopOS,
    Map<String, String>? lensMeterBottomOD,
    Map<String, String>? lensMeterBottomOS,
  })  : lensMeterTopOD = lensMeterTopOD ?? {'SPH': '', 'CYL': '', 'Axis': ''},
        lensMeterTopOS = lensMeterTopOS ?? {'SPH': '', 'CYL': '', 'Axis': ''},
        lensMeterBottomOD =
            lensMeterBottomOD ?? {'CVA': '', 'SPH': '', 'CYL': '', 'Axis': ''},
        lensMeterBottomOS =
            lensMeterBottomOS ?? {'CVA': '', 'SPH': '', 'CYL': '', 'Axis': ''};

  factory EyeExamModel.empty({required String id, required String date}) {
    Map<String, String> refr() => {'SPH': '', 'CYL': '', 'Axis': ''};
    Map<String, String> ker() => {
          'R1': '',
          'R1Ax': '',
          'R2': '',
          'R2Ax': '',
          'CYL': '',
          'CYLAx': '',
        };
    Map<String, String> best() =>
        {'VA': '', 'BcVA': '', 'SPH': '', 'CYL': '', 'Axis': ''};
    Map<String, String> lens() =>
        {'SPH': '', 'CYL': '', 'Axis': '', 'ADD': ''};
    return EyeExamModel(
      patientName: '',
      age: '',
      patientCode: '',
      id: id,
      date: date,
      refractionBeforeOD: refr(),
      refractionBeforeOS: refr(),
      refractionAfterOD: refr(),
      refractionAfterOS: refr(),
      keratoOD: ker(),
      keratoOS: ker(),
      bestCorrOD: best(),
      bestCorrOS: best(),
      autoLensOD: lens(),
      autoLensOS: lens(),
    );
  }

  Map<String, dynamic> toJson() => {
        'patientName': patientName,
        'age': age,
        'phone': phone,
        'patientCode': patientCode,
        'id': id,
        'date': date,
        'notes': notes,
        'refractionBeforeOD': refractionBeforeOD,
        'refractionBeforeOS': refractionBeforeOS,
        'refractionAfterOD': refractionAfterOD,
        'refractionAfterOS': refractionAfterOS,
        'keratoOD': keratoOD,
        'keratoOS': keratoOS,
        'bestCorrOD': bestCorrOD,
        'bestCorrOS': bestCorrOS,
        'autoLensOD': autoLensOD,
        'autoLensOS': autoLensOS,
        // توافق قديم
        'lensMeterTopOD': lensMeterTopOD,
        'lensMeterTopOS': lensMeterTopOS,
        'lensMeterBottomOD': lensMeterBottomOD,
        'lensMeterBottomOS': lensMeterBottomOS,
      };

  static Map<String, String> _strMap(dynamic v) =>
      v is Map ? v.map((k, val) => MapEntry(k.toString(), val.toString())) : <String, String>{};

  factory EyeExamModel.fromJson(Map<String, dynamic> json) {
    Map<String, String> ker(String eye) {
      final m = _strMap(json['kerato$eye']);
      if (m.isEmpty) return {'R1': '', 'R1Ax': '', 'R2': '', 'R2Ax': '', 'CYL': '', 'CYLAx': ''};
      return {
        'R1': m['R1'] ?? '',
        'R1Ax': m['R1Ax'] ?? m['R1Axis'] ?? m['Ax'] ?? '',
        'R2': m['R2'] ?? '',
        'R2Ax': m['R2Ax'] ?? m['R2Axis'] ?? '',
        'CYL': m['CYL'] ?? m['CyL'] ?? '',
        'CYLAx': m['CYLAx'] ?? m['CYLAxis'] ?? m['Ax'] ?? '',
      };
    }

    Map<String, String> best(String eye, Map<String, String> legacyBottom) {
      final m = _strMap(json['bestCorr$eye']);
      if (m.isEmpty && legacyBottom.isNotEmpty) {
        // ترحيل من CVA القديمة → BcVA الجديدة
        return {
          'VA': legacyBottom['VA'] ?? '',
          'BcVA': legacyBottom['CVA'] ?? legacyBottom['BcVA'] ?? '',
          'SPH': legacyBottom['SPH'] ?? '',
          'CYL': legacyBottom['CYL'] ?? '',
          'Axis': legacyBottom['Axis'] ?? '',
        };
      }
      if (m.isEmpty) {
        return {'VA': '', 'BcVA': '', 'SPH': '', 'CYL': '', 'Axis': ''};
      }
      return {
        'VA': m['VA'] ?? '',
        'BcVA': m['BcVA'] ?? m['CVA'] ?? '',
        'SPH': m['SPH'] ?? '',
        'CYL': m['CYL'] ?? '',
        'Axis': m['Axis'] ?? '',
      };
    }

    Map<String, String> auto(String eye, Map<String, String> legacyTop) {
      final m = _strMap(json['autoLens$eye']);
      if (m.isEmpty && legacyTop.isNotEmpty) {
        return {
          'SPH': legacyTop['SPH'] ?? '',
          'CYL': legacyTop['CYL'] ?? '',
          'Axis': legacyTop['Axis'] ?? '',
          'ADD': legacyTop['ADD'] ?? '',
        };
      }
      if (m.isEmpty) return {'SPH': '', 'CYL': '', 'Axis': '', 'ADD': ''};
      return {
        'SPH': m['SPH'] ?? '',
        'CYL': m['CYL'] ?? '',
        'Axis': m['Axis'] ?? '',
        'ADD': m['ADD'] ?? '',
      };
    }

    final topOD = _strMap(json['lensMeterTopOD']);
    final topOS = _strMap(json['lensMeterTopOS']);
    final botOD = _strMap(json['lensMeterBottomOD']);
    final botOS = _strMap(json['lensMeterBottomOS']);
    return EyeExamModel(
      patientName: (json['patientName'] ?? '') as String,
      age: (json['age'] ?? '') as String,
      phone: (json['phone'] ?? '') as String,
      patientCode: (json['patientCode'] ?? '') as String,
      id: (json['id'] ?? '') as String,
      date: (json['date'] ?? '') as String,
      notes: (json['notes'] ?? '') as String,
      refractionBeforeOD: _strMap(json['refractionBeforeOD']),
      refractionBeforeOS: _strMap(json['refractionBeforeOS']),
      refractionAfterOD: _strMap(json['refractionAfterOD']),
      refractionAfterOS: _strMap(json['refractionAfterOS']),
      keratoOD: ker('OD'),
      keratoOS: ker('OS'),
      bestCorrOD: best('OD', botOD),
      bestCorrOS: best('OS', botOS),
      autoLensOD: auto('OD', topOD),
      autoLensOS: auto('OS', topOS),
      lensMeterTopOD: topOD,
      lensMeterTopOS: topOS,
      lensMeterBottomOD: botOD,
      lensMeterBottomOS: botOS,
    );
  }

  /// نسخ قيم After (OD/OS) إلى Best Correction و Auto Lens Meter بضغطة واحدة.
  void copyAfterToLensMeter() {
    for (final eye in ['OD', 'OS']) {
      final src = eye == 'OD' ? refractionAfterOD : refractionAfterOS;
      final best = eye == 'OD' ? bestCorrOD : bestCorrOS;
      final auto = eye == 'OD' ? autoLensOD : autoLensOS;
      final top = eye == 'OD' ? lensMeterTopOD : lensMeterTopOS;
      final bottom = eye == 'OD' ? lensMeterBottomOD : lensMeterBottomOS;
      for (final dst in [best, auto, top, bottom]) {
        dst['SPH'] = src['SPH'] ?? '';
        dst['CYL'] = src['CYL'] ?? '';
        dst['Axis'] = src['Axis'] ?? '';
      }
    }
  }
}
