import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kross2_controller/main.dart';

void main() {
  testWidgets('Kross2ControllerApp smoke test builds root widget cleanly', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const Kross2ControllerApp());
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(Kross2ControllerApp), findsOneWidget);
  });
}
