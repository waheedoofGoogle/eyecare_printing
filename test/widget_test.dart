import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eyecare_printing/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App builds smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const EyeCareApp());
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('بيانات المريض'), findsOneWidget);
    expect(find.textContaining('معاينة وطباعة'), findsOneWidget);

    // التنقل لتبويب السجل — DB يعمل في الخلفية (منطقة زمن حقيقية)
    await tester.tap(find.text('السجل').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('السجل والبحث'), findsWidgets);

    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('Portrait phone: لا يوجد Overflow في الواجهة',
      (WidgetTester tester) async {
    tester.view.physicalSize = const ui.Size(1170, 2532); // 390×844 @3x
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const EyeCareApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('بيانات المريض'), findsOneWidget);

    await tester.tap(find.text('السجل').last);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('السجل والبحث'), findsWidgets);

    await tester.tap(find.text('إدخال فحص').last);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('بيانات المريض'), findsOneWidget);

    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(seconds: 60)));

  testWidgets('Landscape phone: تخطيط عريض بدون Overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const ui.Size(2532, 1170); // 844×390 @3x
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const EyeCareApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('بيانات المريض'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(seconds: 60)));
}
