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

  const tinyJpeg =
      '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////'
      '2wBDAf//////////////////////////////////////////////////////////////////////////////////////'
      'wAARCAABAAEDASIAAhEBAxEB/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/'
      'xAAUAQEAAAAAAAAAAAAAAAAAAAAA/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AvwH/2Q==';

  // EXIF DateTimeOriginal을 넣은 JPEG. MediaStore DATE_TAKEN은 삽입
  // 값보다 파일 EXIF를 우선하므로, 기간 쿼리 검증에는 EXIF가 필요하다.
  List<int> jpegWithExifDate(DateTime dt) {
    String p2(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${dt.year}:${p2(dt.month)}:${p2(dt.day)} '
        '${p2(dt.hour)}:${p2(dt.minute)}:${p2(dt.second)}\x00';
    final stampBytes = stamp.codeUnits; // 20바이트
    // TIFF(리틀엔디언): 헤더 8 + IFD0(2+2*12+4) + ExifIFD(2+12+4) + 문자열 2개
    const ifd0Off = 8;
    const exifIfdOff = ifd0Off + 2 + 2 * 12 + 4; // 38
    const str0Off = exifIfdOff + 2 + 12 + 4; // 56
    const str1Off = str0Off + 20; // 76
    final tiff = <int>[];
    void u16(int v) => tiff.addAll([v & 0xff, (v >> 8) & 0xff]);
    void u32(int v) => tiff.addAll([
      v & 0xff,
      (v >> 8) & 0xff,
      (v >> 16) & 0xff,
      (v >> 24) & 0xff,
    ]);
    void entry(int tag, int type, int count, int value) {
      u16(tag);
      u16(type);
      u32(count);
      u32(value);
    }

    tiff.addAll('II'.codeUnits);
    u16(42);
    u32(ifd0Off);
    u16(2); // IFD0 항목 수
    entry(0x0132, 2, 20, str0Off); // DateTime
    entry(0x8769, 4, 1, exifIfdOff); // ExifIFD 포인터
    u32(0); // 다음 IFD 없음
    u16(1); // ExifIFD 항목 수
    entry(0x9003, 2, 20, str1Off); // DateTimeOriginal
    u32(0);
    tiff.addAll(stampBytes);
    tiff.addAll(stampBytes);
    final app1Len = 2 + 6 + tiff.length;
    final app1 = <int>[
      0xff, 0xe1, (app1Len >> 8) & 0xff, app1Len & 0xff,
      ...'Exif\x00\x00'.codeUnits,
      ...tiff,
    ];
    final jpeg = base64Decode(tinyJpeg);
    return [...jpeg.sublist(0, 2), ...app1, ...jpeg.sublist(2)];
  }

  Future<void> insertPhoto(
    MethodChannel channel,
    String name,
    String relativePath,
    int takenMs, {
    bool withExifDate = false,
  }) async {
    final tmp = File('${Directory.systemTemp.path}/$name');
    await tmp.writeAsBytes(
      withExifDate
          ? jpegWithExifDate(DateTime.fromMillisecondsSinceEpoch(takenMs))
          : base64Decode(tinyJpeg),
    );
    final res = await channel.invokeMapMethod<String, dynamic>(
      'copyToMediaStore',
      {
        'src': tmp.path,
        'relativePath': relativePath,
        'name': name,
        'isVideo': false,
        'takenMs': takenMs,
      },
    );
    expect(res?['sha256'], isNotNull);
  }

  Future<String?> albumIdByName(MethodChannel channel, String name) async {
    final albums = await channel.invokeListMethod<dynamic>('listAlbums');
    for (final e in albums ?? []) {
      final m = Map<String, dynamic>.from(e as Map);
      if (m['name']?.toString() == name ||
          (m['relativePath']?.toString() ?? '').contains(name)) {
        return m['id']?.toString();
      }
    }
    return null;
  }

  // K-1: 기간을 네이티브 쿼리 조건으로 넘기면 상한(여기서는 limit=5)에
  // 밀려 빠지던 오래된 사진이 기간 안에서 나온다. 잘림 플래그도 확인.
  testWidgets('K-1 기간 쿼리로 오래된 사진 불러오기 + 잘림 플래그', (tester) async {
    const expectAlbums = bool.fromEnvironment('EXPECT_ALBUMS');
    if (!expectAlbums) return;
    const channel = MethodChannel('pinpiece/saf');
    final base = DateTime(2024, 1, 5, 12);
    for (var i = 0; i < 40; i++) {
      await insertPhoto(
        channel,
        'ci_k1_$i.jpg',
        'Pictures/PinPiece/ci-k1',
        base.add(Duration(days: i * 18)).millisecondsSinceEpoch,
        withExifDate: true,
      );
    }
    final albumId = await albumIdByName(channel, 'ci-k1');
    expect(albumId, isNotNull);

    final all = await channel.invokeMapMethod<String, dynamic>(
      'listAlbumPhotos',
      {
        'albumIds': [albumId],
        'limit': 5,
      },
    );
    expect((all?['total'] as num?)?.toInt(), greaterThanOrEqualTo(40));
    expect((all?['photos'] as List?)?.length, 5);
    expect(all?['truncated'], isTrue);
    // ignore: avoid_print
    print('K1_SAMPLE newest=${(all?['photos'] as List?)?.first}');

    final oldest = await channel.invokeMapMethod<String, dynamic>(
      'listAlbumPhotos',
      {
        'albumIds': [albumId],
        'fromMs': DateTime(2024, 1, 1).millisecondsSinceEpoch,
        'toMsExclusive': DateTime(2024, 2, 1).millisecondsSinceEpoch,
        'limit': 3000,
      },
    );
    final photos = ((oldest?['photos'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    expect(photos, isNotEmpty);
    expect(oldest?['truncated'], isFalse);
    expect(photos.any((p) => p['name'] == 'ci_k1_0.jpg'), isTrue);
    for (final p in photos) {
      final taken = (p['taken'] as num?)?.toInt() ?? 0;
      expect(
        taken,
        lessThan(DateTime(2024, 2, 1).millisecondsSinceEpoch),
        reason: '기간 밖 사진이 섞이면 안 됨: $p',
      );
    }
  });

  // K-2: 화면 켜 두기 채널이 예외 없이 동작한다.
  testWidgets('K-2 keepScreenOn 채널', (tester) async {
    const channel = MethodChannel('pinpiece/saf');
    expect(await channel.invokeMethod<bool>('keepScreenOn', {'on': true}), isTrue);
    expect(
      await channel.invokeMethod<bool>('keepScreenOn', {'on': false}),
      isTrue,
    );
    final sdk = await channel.invokeMethod<int>('sdkInt');
    expect(sdk, greaterThan(0));
  });

  // K-4/K-6 보조: 앱 소유 사진은 동의 없이 바로 지워진다.
  // (다른 앱 소유 + 휴지통 동의는 시스템 창이라 CI에서 누를 수 없어
  // 실기기 확인 항목으로 남긴다.)
  testWidgets('앱 소유 사진 일괄 삭제', (tester) async {
    const expectAlbums = bool.fromEnvironment('EXPECT_ALBUMS');
    if (!expectAlbums) return;
    const channel = MethodChannel('pinpiece/saf');
    for (var i = 0; i < 3; i++) {
      await insertPhoto(
        channel,
        'ci_del_$i.jpg',
        'Pictures/PinPiece/ci-del',
        DateTime(2025, 6, 1).millisecondsSinceEpoch,
      );
    }
    final albumId = await albumIdByName(channel, 'ci-del');
    expect(albumId, isNotNull);
    final res = await channel.invokeMapMethod<String, dynamic>(
      'listAlbumPhotos',
      {
        'albumIds': [albumId],
        'limit': 3000,
      },
    );
    final uris = ((res?['photos'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map)['uri'].toString())
        .toList();
    expect(uris.length, greaterThanOrEqualTo(3));
    final del = await channel.invokeMapMethod<String, dynamic>(
      'deleteOriginals',
      {'uris': uris},
    );
    expect((del?['deleted'] as List?)?.length, uris.length);
  });

  // K-3: Android 10(API 29)에서 다른 앱(adb) 소유 사진 2장을
  // 레거시 저장소 권한으로 직접 지울 수 있는지. 스크립트가
  // /sdcard/Pictures/ci-other 에 사진을 넣고 스캔해 둔다.
  // 결과는 K3_RESULT 로그로 남기고, 안 되면 대안(남기고 안내)이
  // 동작하는지까지 확인한다.
  testWidgets('K-3 Android 10 다른 앱 소유 사진 삭제', (tester) async {
    const expectAlbums = bool.fromEnvironment('EXPECT_ALBUMS');
    if (!expectAlbums) return;
    const channel = MethodChannel('pinpiece/saf');
    final sdk = await channel.invokeMethod<int>('sdkInt');
    if (sdk != 29) {
      // ignore: avoid_print
      print('K3_SKIP sdk=$sdk');
      return;
    }
    final albumId = await albumIdByName(channel, 'ci-other');
    if (albumId == null) {
      // ignore: avoid_print
      print('K3_SKIP_NO_ALBUM');
      return;
    }
    final res = await channel.invokeMapMethod<String, dynamic>(
      'listAlbumPhotos',
      {
        'albumIds': [albumId],
        'limit': 3000,
      },
    );
    final uris = ((res?['photos'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map)['uri'].toString())
        .toList();
    expect(uris.length, greaterThanOrEqualTo(2));
    final del = await channel
        .invokeMapMethod<String, dynamic>('deleteOriginals', {'uris': uris})
        .timeout(const Duration(seconds: 60));
    final deleted = (del?['deleted'] as List?)?.length ?? 0;
    // ignore: avoid_print
    print(
      'K3_RESULT sdk=$sdk deleted=$deleted/${uris.length} log=${del?['log']}',
    );
    // 레거시 직접 삭제가 되면 전부, 안 되면 동의 창 없이 남기고
    // 로그에 Android 10 이유가 남아야 한다 (대안 동작).
    if (deleted < uris.length) {
      expect(del?['log']?.toString(), contains('Android 10'));
    }
  });
}
