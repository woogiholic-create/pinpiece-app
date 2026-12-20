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

  Future<void> insertPhoto(
    MethodChannel channel,
    String name,
    String relativePath,
    int takenMs,
  ) async {
    final tmp = File('${Directory.systemTemp.path}/$name');
    await tmp.writeAsBytes(base64Decode(tinyJpeg));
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
    // 사진 40장은 스크립트가 EXIF 날짜와 함께 adb로 넣어 스캔해 둔다
    // (앱 삽입 사진은 DATE_TAKEN이 채워지지 않음).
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

  // #40 되돌리기 기반 채널: 기록 폴더·설치 정보·파일 확인·해시·
  // 앱 소유 복사본 휴지통 이동. 휴지통 복원 동의 창은 시스템 UI라
  // CI에서 누를 수 없어 실기기 확인 항목으로 남긴다.
  testWidgets('되돌리기 채널 (저널·mediaInfo·trashOwn)', (tester) async {
    const expectAlbums = bool.fromEnvironment('EXPECT_ALBUMS');
    if (!expectAlbums) return;
    const channel = MethodChannel('pinpiece/saf');
    final dir = await channel.invokeMethod<String>('journalDir');
    expect(dir, isNotNull);
    expect(dir, contains('organize_journal'));
    final info = await channel.invokeMapMethod<String, dynamic>(
      'appInstallInfo',
    );
    expect(info?['pkg'], 'app.travel.pinpiece');
    expect((info?['installTime'] as num?)?.toInt(), greaterThan(0));

    await insertPhoto(
      channel,
      'ci_undo_0.jpg',
      'Pictures/PinPiece/ci-undo',
      DateTime(2025, 6, 1).millisecondsSinceEpoch,
    );
    final albumId = await albumIdByName(channel, 'ci-undo');
    expect(albumId, isNotNull);
    final res = await channel.invokeMapMethod<String, dynamic>(
      'listAlbumPhotos',
      {
        'albumIds': [albumId],
        'limit': 3000,
      },
    );
    final photos = ((res?['photos'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    expect(photos, isNotEmpty);
    final uri = photos.first['uri'].toString();
    final media = await channel.invokeMapMethod<String, dynamic>('mediaInfo', {
      'uri': uri,
    });
    expect(media?['exists'], isTrue);
    expect((media?['size'] as num?)?.toInt(), greaterThan(0));
    final hash = await channel.invokeMapMethod<String, dynamic>('hashUri', {
      'uri': uri,
    });
    expect(hash?['sha256']?.toString().length, 64);

    final sdk = await channel.invokeMethod<int>('sdkInt') ?? 0;
    if (sdk >= 30) {
      final trashed = await channel.invokeMethod<bool>('trashOwn', {
        'uri': uri,
      });
      // ignore: avoid_print
      print('UNDO_TRASH_OWN sdk=$sdk result=$trashed');
      if (trashed == true) {
        final after = await channel.invokeMapMethod<String, dynamic>(
          'mediaInfo',
          {'uri': uri},
        );
        expect(after?['isTrashed'], isTrue);
      }
    }
    // 빈 복원 요청은 동의 창 없이 바로 돌아온다.
    final restore = await channel.invokeMapMethod<String, dynamic>(
      'restoreOriginals',
      {'uris': <String>[]},
    );
    expect((restore?['restored'] as List?)?.length, 0);
  });

  // #43 N-1: Android 10(API 29) 이동 정리 → 되돌리기 경로.
  // 원본이 영구 삭제되므로 되돌리기는 복사본에서 원본을 다시
  // 복사(recopy)하고, 그 새 URI(restoredUri)를 기록해야 복사본을
  // 지울 수 있다. 채널 순서로 재현해 원본 1장·복사본 0장을 확인.
  testWidgets('N-1 API 29 이동 정리 되돌리기: 원본 1장·복사본 0장', (tester) async {
    const expectAlbums = bool.fromEnvironment('EXPECT_ALBUMS');
    if (!expectAlbums) return;
    const channel = MethodChannel('pinpiece/saf');
    final sdk = await channel.invokeMethod<int>('sdkInt');
    if (sdk != 29) {
      // ignore: avoid_print
      print('N1_SKIP sdk=$sdk');
      return;
    }
    Future<List<Map<String, dynamic>>> photosIn(String album) async {
      final id = await albumIdByName(channel, album);
      if (id == null) return [];
      final res = await channel.invokeMapMethod<String, dynamic>(
        'listAlbumPhotos',
        {
          'albumIds': [id],
          'limit': 3000,
        },
      );
      return ((res?['photos'] as List?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }

    // 1) 원본 사진 1장.
    await insertPhoto(
      channel,
      'ci_n1_orig.jpg',
      'Pictures/ci-n1-orig',
      DateTime(2025, 6, 1).millisecondsSinceEpoch,
    );
    final origPhotos = await photosIn('ci-n1-orig');
    expect(origPhotos.length, 1);
    final origUri = origPhotos.single['uri'].toString();

    // 2) 이동 정리: 정리 폴더로 복사 후 원본 삭제 (Android 10은 영구 삭제).
    final copied = await channel.invokeMapMethod<String, dynamic>(
      'copyToMediaStore',
      {
        'src': origUri,
        'relativePath': 'Pictures/PinPiece/ci-n1-copy',
        'name': 'ci_n1_orig.jpg',
        'isVideo': false,
        'takenMs': DateTime(2025, 6, 1).millisecondsSinceEpoch,
      },
    );
    final copyUri = copied?['uri']?.toString() ?? '';
    expect(copyUri, isNotEmpty);
    expect(copyUri, isNot(origUri));
    final del = await channel.invokeMapMethod<String, dynamic>(
      'deleteOriginals',
      {
        'uris': [origUri],
      },
    );
    expect((del?['deleted'] as List?)?.map((e) => e.toString()), contains(origUri));
    final origAfter = await channel.invokeMapMethod<String, dynamic>(
      'mediaInfo',
      {'uri': origUri},
    );
    expect(origAfter?['exists'], isFalse);

    // 3) 되돌리기 recopy: 복사본에서 원래 위치로 다시 복사.
    //    새 URI가 돌아와야 하고(restoredUri 기록 대상), 그 파일이
    //    휴지통 밖에 있어야 복사본 삭제 판정이 delete가 된다.
    await channel.invokeMethod<bool>('clearFolderCache');
    final recopied = await channel.invokeMapMethod<String, dynamic>(
      'copyToMediaStore',
      {
        'src': copyUri,
        'relativePath': 'Pictures/ci-n1-orig',
        'name': 'ci_n1_orig.jpg',
        'isVideo': false,
        'takenMs': DateTime(2025, 6, 1).millisecondsSinceEpoch,
      },
    );
    final restoredUri = recopied?['uri']?.toString() ?? '';
    expect(restoredUri, isNotEmpty);
    expect(restoredUri, isNot(copyUri));
    final restoredInfo = await channel.invokeMapMethod<String, dynamic>(
      'mediaInfo',
      {'uri': restoredUri},
    );
    expect(restoredInfo?['exists'], isTrue);
    expect(restoredInfo?['isTrashed'], isNot(true));

    // 4) 복사본 삭제 후 원본 1장·복사본 0장.
    final delCopy = await channel.invokeMapMethod<String, dynamic>(
      'deleteOriginals',
      {
        'uris': [copyUri],
      },
    );
    expect(
      (delCopy?['deleted'] as List?)?.map((e) => e.toString()),
      contains(copyUri),
    );
    final copyAfter = await channel.invokeMapMethod<String, dynamic>(
      'mediaInfo',
      {'uri': copyUri},
    );
    expect(copyAfter?['exists'], isFalse);
    final origFinal = await photosIn('ci-n1-orig');
    expect(origFinal.length, 1);
    expect(origFinal.single['uri'].toString(), restoredUri);
    expect(await photosIn('ci-n1-copy'), isEmpty);
  });

  // 복구 후 폴더 정리: 복사 정리본 + 표지(_표지)만 남은 폴더는
  // 복사본을 지운 뒤 표지까지 지워 갤러리에서 사라져야 한다.
  // 다른 파일이 남아 있으면 표지도 지우지 않는다.
  testWidgets('복구 후 빈 폴더 정리: 복사본+표지 삭제, 남은 파일 보호', (tester) async {
    const expectAlbums = bool.fromEnvironment('EXPECT_ALBUMS');
    if (!expectAlbums) return;
    const channel = MethodChannel('pinpiece/saf');
    Future<List<Map<String, dynamic>>> organizedIn(String rel) async {
      final raw = await channel.invokeListMethod<dynamic>('listOrganizedMedia');
      return ((raw ?? []))
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((m) => (m['rel']?.toString() ?? '') == rel)
          .toList();
    }

    // 1) 정리 폴더에 복사본 1장 + 표지 1장.
    await insertPhoto(
      channel,
      'ci_undo_folder.jpg',
      'Pictures/PinPiece/ci-undo-folder',
      DateTime(2025, 6, 1).millisecondsSinceEpoch,
    );
    await insertPhoto(
      channel,
      '_표지.jpg',
      'Pictures/PinPiece/ci-undo-folder',
      DateTime(2025, 6, 1).millisecondsSinceEpoch,
    );
    var files = await organizedIn('Pictures/PinPiece/ci-undo-folder');
    expect(files.length, 2, reason: '복사본+표지가 있어야 함: $files');

    // 2) 복사본이 남아 있는 동안은 표지를 지우지 않는다.
    final early = await channel.invokeMapMethod<String, dynamic>(
      'cleanupOrganizedFolder',
      {'relativePath': 'Pictures/PinPiece/ci-undo-folder'},
    );
    expect((early?['coversDeleted'] as num?)?.toInt(), 0);
    expect((early?['remaining'] as num?)?.toInt(), greaterThanOrEqualTo(1));
    expect((await organizedIn('Pictures/PinPiece/ci-undo-folder')).length, 2);

    // 3) 복구: 복사본 삭제 (앱 소유라 동의 없이 지워진다).
    final copy = files.firstWhere(
      (m) => m['name'] == 'ci_undo_folder.jpg',
    );
    final del = await channel.invokeMapMethod<String, dynamic>(
      'deleteOriginals',
      {
        'uris': [copy['uri'].toString()],
      },
    );
    expect(
      (del?['deleted'] as List?)?.map((e) => e.toString()),
      contains(copy['uri'].toString()),
    );

    // 4) 표지만 남았으므로 폴더 정리로 표지까지 지워져 폴더가 빈다.
    final cleaned = await channel.invokeMapMethod<String, dynamic>(
      'cleanupOrganizedFolder',
      {'relativePath': 'Pictures/PinPiece/ci-undo-folder'},
    );
    // ignore: avoid_print
    print('UNDO_FOLDER_CLEANUP result=$cleaned');
    expect((cleaned?['remaining'] as num?)?.toInt(), 0);
    files = await organizedIn('Pictures/PinPiece/ci-undo-folder');
    expect(files, isEmpty, reason: '폴더에 남은 파일이 없어야 함: $files');
  });
}
