/// نموذج بيانات فحص النظر — مطابق للنموذج الورقي.
class EyeExamModel {
  String patientName;
  String age;
  String phone;
  String id;
  String date;
  String notes;

  // Auto Refraction — Before & After — OD / OS : SPH, CYL, Axis, KAVG
  Map<String, String> refractionBeforeOD;
  Map<String, String> refractionBeforeOS;
  Map<String, String> refractionAfterOD;
  Map<String, String> refractionAfterOS;

  // Auto Lens Meter — القسم العلوي: SPH, CYL, Axis
  Map<String, String> lensMeterTopOD;
  Map<String, String> lensMeterTopOS;

  // Auto Lens Meter — القسم السفلي: CVA, SPH, CYL, Axis
  Map<String, String> lensMeterBottomOD;
  Map<String, String> lensMeterBottomOS;

  EyeExamModel({
    required this.patientName,
    required this.age,
    this.phone = '',
    required this.id,
    required this.date,
    this.notes = '',
    required this.refractionBeforeOD,
    required this.refractionBeforeOS,
    required this.refractionAfterOD,
    required this.refractionAfterOS,
    required this.lensMeterTopOD,
    required this.lensMeterTopOS,
    required this.lensMeterBottomOD,
    required this.lensMeterBottomOS,
  });

  factory EyeExamModel.empty({required String id, required String date}) {
    Map<String, String> refr() =>
        {'SPH': '', 'CYL': '', 'Axis': '', 'KAVG': ''};
    Map<String, String> lensTop() => {'SPH': '', 'CYL': '', 'Axis': ''};
    Map<String, String> lensBottom() =>
        {'CVA': '', 'SPH': '', 'CYL': '', 'Axis': ''};
    return EyeExamModel(
      patientName: '',
      age: '',
      id: id,
      date: date,
      refractionBeforeOD: refr(),
      refractionBeforeOS: refr(),
      refractionAfterOD: refr(),
      refractionAfterOS: refr(),
      lensMeterTopOD: lensTop(),
      lensMeterTopOS: lensTop(),
      lensMeterBottomOD: lensBottom(),
      lensMeterBottomOS: lensBottom(),
    );
  }

  Map<String, dynamic> toJson() => {
        'patientName': patientName,
        'age': age,
        'phone': phone,
        'id': id,
        'date': date,
        'notes': notes,
        'refractionBeforeOD': refractionBeforeOD,
        'refractionBeforeOS': refractionBeforeOS,
        'refractionAfterOD': refractionAfterOD,
        'refractionAfterOS': refractionAfterOS,
        'lensMeterTopOD': lensMeterTopOD,
        'lensMeterTopOS': lensMeterTopOS,
        'lensMeterBottomOD': lensMeterBottomOD,
        'lensMeterBottomOS': lensMeterBottomOS,
      };

  static Map<String, String> _strMap(dynamic v) =>
      v is Map ? v.map((k, val) => MapEntry(k.toString(), val.toString())) : <String, String>{};

  factory EyeExamModel.fromJson(Map<String, dynamic> json) {
    return EyeExamModel(
      patientName: (json['patientName'] ?? '') as String,
      age: (json['age'] ?? '') as String,
      phone: (json['phone'] ?? '') as String,
      id: (json['id'] ?? '') as String,
      date: (json['date'] ?? '') as String,
      notes: (json['notes'] ?? '') as String,
      refractionBeforeOD: _strMap(json['refractionBeforeOD']),
      refractionBeforeOS: _strMap(json['refractionBeforeOS']),
      refractionAfterOD: _strMap(json['refractionAfterOD']),
      refractionAfterOS: _strMap(json['refractionAfterOS']),
      lensMeterTopOD: _strMap(json['lensMeterTopOD']),
      lensMeterTopOS: _strMap(json['lensMeterTopOS']),
      lensMeterBottomOD: _strMap(json['lensMeterBottomOD']),
      lensMeterBottomOS: _strMap(json['lensMeterBottomOS']),
    );
  }

  /// نسخ قيم After (OD/OS) إلى Lens Meter بضغطة واحدة لتوفير وقت الكتابة.
  void copyAfterToLensMeter() {
    for (final eye in ['OD', 'OS']) {
      final src = eye == 'OD' ? refractionAfterOD : refractionAfterOS;
      final top = eye == 'OD' ? lensMeterTopOD : lensMeterTopOS;
      final bottom = eye == 'OD' ? lensMeterBottomOD : lensMeterBottomOS;
      top['SPH'] = src['SPH'] ?? '';
      top['CYL'] = src['CYL'] ?? '';
      top['Axis'] = src['Axis'] ?? '';
      bottom['SPH'] = src['SPH'] ?? '';
      bottom['CYL'] = src['CYL'] ?? '';
      bottom['Axis'] = src['Axis'] ?? '';
    }
  }
}
