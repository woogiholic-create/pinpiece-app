import 'dart:convert';
import 'dart:io';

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

  // N-5: CI 에뮬레이터에서 권한을 미리 부여하고(--dart-define=EXPECT_ALBUMS=true)
  // 테스트 사진을 넣으면 앨범이 1개 이상 조회돼야 한다.
  // 권한 부여는 .github/workflows/test.yml의 에뮬레이터 잡이 한다
  // (앱 설치 → adb pm grant → 이 테스트 실행).
  testWidgets('권한 부여 시 앨범 1개 이상 + 상대 경로 반환', (tester) async {
    const expectAlbums = bool.fromEnvironment('EXPECT_ALBUMS');
    if (!expectAlbums) return; // 로컬/무권한 환경에서는 건너뜀
    const channel = MethodChannel('pinpiece/saf');
    // 1x1 JPEG를 임시 파일로 써서 갤러리 폴더에 넣는다 (미디어 스캔 불필요).
    final tmp = File('${Directory.systemTemp.path}/pinpiece_ci_test.jpg');
    await tmp.writeAsBytes(
      base64Decode(
        '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////'
        '2wBDAf//////////////////////////////////////////////////////////////////////////////////////'
        'wAARCAABAAEDASIAAhEBAxEB/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/'
        'xAAUAQEAAAAAAAAAAAAAAAAAAAAA/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AvwH/2Q==',
      ),
    );
    final res = await channel.invokeMapMethod<String, dynamic>(
      'copyToMediaStore',
      {
        'src': tmp.path,
        'relativePath': 'Pictures/PinPiece/ci-test',
        'name': 'pinpiece_ci_test.jpg',
        'isVideo': false,
        'takenMs': 0,
      },
    );
    expect(res?['sha256'], isNotNull);
    final albums = await channel.invokeListMethod<dynamic>('listAlbums');
    expect(albums, isNotNull);
    expect(albums!.length, greaterThanOrEqualTo(1));
    final maps = albums.map((e) => Map<String, dynamic>.from(e as Map));
    // N-4: 상대 경로가 함께 오고, 정리 폴더 앨범을 알아볼 수 있어야 한다.
    expect(
      maps.any(
        (a) => (a['relativePath']?.toString() ?? '').startsWith(
          'Pictures/PinPiece',
        ),
      ),
      isTrue,
    );
  });
}
