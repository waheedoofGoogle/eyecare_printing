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
  /// يدعم السجلات القديمة (top/bottom + KAVG/CVA) والجديدة (kerato/best/auto).
  static EyeExamModel toModel(
    ExamRecord rec, {
    String patientName = '',
    String age = '',
    String phone = '',
    String patientCode = '',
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

    Map<String, String> ker(String eye) {
      final m = _strMap(refr['kerato$eye']);
      if (m.isEmpty) {
        return {'R1': '', 'R1Ax': '', 'R2': '', 'R2Ax': '', 'CYL': '', 'CYLAx': ''};
      }
      return {
        'R1': m['R1'] ?? '',
        'R1Ax': m['R1Ax'] ?? m['R1Axis'] ?? '',
        'R2': m['R2'] ?? '',
        'R2Ax': m['R2Ax'] ?? m['R2Axis'] ?? '',
        'CYL': m['CYL'] ?? m['CyL'] ?? '',
        'CYLAx': m['CYLAx'] ?? m['CYLAxis'] ?? '',
      };
    }

    Map<String, String> best(String eye) {
      final m = _strMap(refr['best$eye']);
      if (m.isNotEmpty) {
        return {
          'VA': m['VA'] ?? '',
          'BcVA': m['BcVA'] ?? m['CVA'] ?? '',
          'SPH': m['SPH'] ?? '',
          'CYL': m['CYL'] ?? '',
          'Axis': m['Axis'] ?? '',
        };
      }
      // ترحيل من bottom القديم
      final legacy = _strMap(lens['bottom$eye']);
      if (legacy.isNotEmpty) {
        return {
          'VA': legacy['VA'] ?? '',
          'BcVA': legacy['CVA'] ?? legacy['BcVA'] ?? '',
          'SPH': legacy['SPH'] ?? '',
          'CYL': legacy['CYL'] ?? '',
          'Axis': legacy['Axis'] ?? '',
        };
      }
      return {'VA': '', 'BcVA': '', 'SPH': '', 'CYL': '', 'Axis': ''};
    }

    Map<String, String> auto(String eye) {
      final m = _strMap(lens['auto$eye']);
      if (m.isNotEmpty) {
        return {
          'SPH': m['SPH'] ?? '',
          'CYL': m['CYL'] ?? '',
          'Axis': m['Axis'] ?? '',
          'ADD': m['ADD'] ?? '',
        };
      }
      final legacy = _strMap(lens['top$eye']);
      return {
        'SPH': legacy['SPH'] ?? '',
        'CYL': legacy['CYL'] ?? '',
        'Axis': legacy['Axis'] ?? '',
        'ADD': legacy['ADD'] ?? '',
      };
    }

    final topOD = _strMap(lens['topOD']);
    final topOS = _strMap(lens['topOS']);
    final botOD = _strMap(lens['bottomOD']);
    final botOS = _strMap(lens['bottomOS']);

    return EyeExamModel(
      patientName: patientName,
      age: age,
      phone: phone,
      patientCode: patientCode,
      id: rec.code,
      date: rec.date,
      notes: rec.notes,
      refractionBeforeOD: _strMap(refr['beforeOD']),
      refractionBeforeOS: _strMap(refr['beforeOS']),
      refractionAfterOD: _strMap(refr['afterOD']),
      refractionAfterOS: _strMap(refr['afterOS']),
      keratoOD: ker('OD'),
      keratoOS: ker('OS'),
      bestCorrOD: best('OD'),
      bestCorrOS: best('OS'),
      autoLensOD: auto('OD'),
      autoLensOS: auto('OS'),
      lensMeterTopOD: topOD,
      lensMeterTopOS: topOS,
      lensMeterBottomOD: botOD,
      lensMeterBottomOS: botOS,
    );
  }
}
