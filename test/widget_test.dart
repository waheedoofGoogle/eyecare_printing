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
}
