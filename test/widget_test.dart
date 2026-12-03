import 'package:flutter_test/flutter_test.dart';

import 'package:galore_bx_pro/main.dart';

void main() {
  testWidgets('App launches scan page', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.textContaining('DEVICE('), findsOneWidget);
  });
}
