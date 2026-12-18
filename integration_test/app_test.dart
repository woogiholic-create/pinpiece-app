import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  // P0-1 회귀: 앨범 목록 조회가 예외 없이 반환돼야 한다.
  // 권한이 있으면 실제 MediaStore 쿼리가 돌고, 없으면 빈 목록이다.
  // (0.5.18은 조회 컬럼에 없는 SIZE를 읽어 크래시할 수 있었다)
  testWidgets('앨범 목록 조회가 예외 없이 반환됨', (tester) async {
    const channel = MethodChannel('pinpiece/saf');
    final albums = await channel.invokeListMethod<dynamic>('listAlbums');
    expect(albums, isNotNull);
    final level = await channel.invokeMethod<String>('photoAccessLevel');
    expect(level, isIn(['full', 'partial', 'none']));
  });
}
