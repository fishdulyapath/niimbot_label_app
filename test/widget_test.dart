import 'package:flutter_test/flutter_test.dart';

import 'package:niimbot_label_app/main.dart';

void main() {
  testWidgets('shows the printer home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const NiimbotLabelApp());

    expect(find.text('NIIMBOT Label Printer'), findsOneWidget);
    expect(find.text('ค้นหาเครื่องพิมพ์'), findsOneWidget);
    expect(find.text('ออกแบบฉลาก'), findsOneWidget);
  });
}
