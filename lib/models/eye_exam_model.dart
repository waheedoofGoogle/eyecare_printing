/// نموذج بيانات فحص النظر — مطابق للنموذج الورقي.
class EyeExamModel {
  String patientName;
  String age;
  String id;
  String date;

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
    required this.id,
    required this.date,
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
