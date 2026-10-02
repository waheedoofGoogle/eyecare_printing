import 'dart:convert';

import '../models/eye_exam_model.dart';
import 'data_models.dart';

/// تحويل بين سجل القاعدة (JSON) ونموذج الفحص.
class ExamRecordMapper {
  const ExamRecordMapper._();

  static Map<String, String> _strMap(dynamic v) {
    if (v is Map) {
      return v.map((k, val) => MapEntry(k.toString(), val.toString()));
    }
    return <String, String>{};
  }

  /// سجل قاعدة البيانات ← نموذج قابل للعرض/الطباعة/التعديل.
  static EyeExamModel toModel(
    ExamRecord rec, {
    String patientName = '',
    String age = '',
    String phone = '',
  }) {
    Map<String, dynamic> decode(String src) {
      try {
        final v = jsonDecode(src);
        return v is Map<String, dynamic> ? v : <String, dynamic>{};
      } catch (_) {
        return <String, dynamic>{};
      }
    }

    final refr = decode(rec.refractionJson);
    final lens = decode(rec.lensmeterJson);

    return EyeExamModel(
      patientName: patientName,
      age: age,
      phone: phone,
      id: rec.code,
      date: rec.date,
      notes: rec.notes,
      refractionBeforeOD: _strMap(refr['beforeOD']),
      refractionBeforeOS: _strMap(refr['beforeOS']),
      refractionAfterOD: _strMap(refr['afterOD']),
      refractionAfterOS: _strMap(refr['afterOS']),
      lensMeterTopOD: _strMap(lens['topOD']),
      lensMeterTopOS: _strMap(lens['topOS']),
      lensMeterBottomOD: _strMap(lens['bottomOD']),
      lensMeterBottomOS: _strMap(lens['bottomOS']),
    );
  }
}
