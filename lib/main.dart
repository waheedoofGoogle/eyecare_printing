import 'package:flutter/material.dart';

import 'screens/patients_list_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const EyeCareApp());
}

class EyeCareApp extends StatelessWidget {
  const EyeCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'فحص النظر — طباعة الإيصالات',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const PatientsListScreen(),
    );
  }
}
