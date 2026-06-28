import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:guanxingyun_pan_client/src/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('renders app shell', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const GuanxingyunPanApp());
    await tester.pumpAndSettle();

    expect(find.text('观星云盘'), findsWidgets);
    expect(find.text('打开连接设置'), findsOneWidget);
  });
}
