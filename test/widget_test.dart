import 'package:flutter_test/flutter_test.dart';

import 'package:eyecare_printing/main.dart';

void main() {
  testWidgets('App builds smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const EyeCareApp());
    await tester.pumpAndSettle();

    expect(find.text('بيانات المريض'), findsOneWidget);
    expect(find.textContaining('معاينة وطباعة'), findsOneWidget);
  });
}
