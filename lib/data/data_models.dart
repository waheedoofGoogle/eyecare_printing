/// نماذج طبقة البيانات (Patients / Exams).
class PatientModel {
  final int? id;

  /// رقم المريض اليدوي الثابت (ID FOR SICK) — إجباري وفريد.
  /// للمرضى القدامى يُملأ تلقائياً من الرقم الداخلي (id).
  final String code;
  final String name;
  final String age;
  final String phone;
  final String createdAt;

  const PatientModel({
    this.id,
    this.code = '',
    required this.name,
    this.age = '',
    this.phone = '',
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'code': code,
        'name': name,
        'age': age,
        'phone': phone,
        'created_at': createdAt,
      };

  factory PatientModel.fromMap(Map<String, Object?> m) => PatientModel(
        id: m['id'] as int?,
        code: (m['code'] ?? '') as String,
        name: (m['name'] ?? '') as String,
        age: (m['age'] ?? '') as String,
        phone: (m['phone'] ?? '') as String,
        createdAt: (m['created_at'] ?? '') as String,
      );
}

/// سجل فحص واحد مرتبط بمريض.
class ExamRecord {
  final int? id;
  final int patientId;
  final String date;
  final String code;
  final String refractionJson;
  final String lensmeterJson;
  final String notes;
  final String createdAt;

  // حقول مضافة بالـ JOIN للعرض فقط
  final String? patientName;
  final String? patientPhone;

  const ExamRecord({
    this.id,
    required this.patientId,
    required this.date,
    required this.code,
    required this.refractionJson,
    required this.lensmeterJson,
    this.notes = '',
    required this.createdAt,
    this.patientName,
    this.patientPhone,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'patient_id': patientId,
        'date': date,
        'code': code,
        'refraction_data_json': refractionJson,
        'lensmeter_data_json': lensmeterJson,
        'notes': notes,
        'created_at': createdAt,
      };

  factory ExamRecord.fromMap(Map<String, Object?> m) => ExamRecord(
        id: m['id'] as int?,
        patientId: (m['patient_id'] as int?) ?? 0,
        date: (m['date'] ?? '') as String,
        code: (m['code'] ?? '') as String,
        refractionJson: (m['refraction_data_json'] ?? '{}') as String,
        lensmeterJson: (m['lensmeter_data_json'] ?? '{}') as String,
        notes: (m['notes'] ?? '') as String,
        createdAt: (m['created_at'] ?? '') as String,
        patientName: m['patient_name'] as String?,
        patientPhone: m['patient_phone'] as String?,
      );
}

/// إحصائيات شاملة للعيادة تُعرض أعلى الشاشة الرئيسية.
class ClinicStats {
  final int totalPatients;
  final int totalExams;
  final int patientsWithoutExams;
  final int newPatientsToday;
  final int newPatientsMonth;
  final int examsToday;
  final int examsWeek;
  final int examsMonth;

  /// متوسط العمر (من الأعمار الرقمية فقط) — null إن لم توجد أعمار.
  final double? avgAge;

  /// توزيع الأعمار: أقل من 18، 18–40، 41–60، أكثر من 60، غير محدد.
  final List<int> ageGroups;

  /// عدد الفحوصات لكل يوم من آخر 7 أيام (الأقدم أولاً، آخرها اليوم).
  final List<int> examsLast7Days;

  const ClinicStats({
    required this.totalPatients,
    required this.totalExams,
    required this.patientsWithoutExams,
    required this.newPatientsToday,
    required this.newPatientsMonth,
    required this.examsToday,
    required this.examsWeek,
    required this.examsMonth,
    required this.avgAge,
    required this.ageGroups,
    required this.examsLast7Days,
  });

  double get examsPerPatient =>
      totalPatients == 0 ? 0 : totalExams / totalPatients;
}
