import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:travel_photo/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('앱 실행·홈 렌더링 (폰/태블릿 크기)', (tester) async {
    await tester.pumpWidget(const TravelPhotoApp());
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('PinPiece'), findsWidgets);
    expect(tester.takeException(), isNull);

    // 태블릿 크기로 바꿔도 깨지지 않는지
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('PinPiece'), findsWidgets);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
