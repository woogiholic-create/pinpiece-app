// P0 안전 묶음 테스트 (0.5.17): 중복 건너뜀, 대체 저장 없음,
// 삭제 동의 거부 시 원본 보존, 무료 카운트 중복 차감 방지.
// 0.5.19 추가: 자기 자신 삭제 방지, 키 마이그레이션, 네이티브 회귀 스캔.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/organize_tx.dart';

void main() {
  group('다시 정리 중복 방지 판정', () {
    test('같은 이름+같은 크기면 이미 정리됨', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001.jpg',
          size: 12345,
          existing: [('IMG_0001.jpg', 12345), ('IMG_0002.jpg', 999)],
        ),
        isTrue,
      );
    });

    test('같은 이름이어도 크기가 다르면 다른 파일 — 건너뛰지 않음', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001.jpg',
          size: 12345,
          existing: [('IMG_0001.jpg', 999)],
        ),
        isFalse,
      );
    });

    test('크기를 모르면 같은 파일로 단정하지 않음 (복사 쪽으로 기움)', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001.jpg',
          size: 0,
          existing: [('IMG_0001.jpg', 0)],
        ),
        isFalse,
      );
    });

    test('리네이밍된 복사본 (1)도 같은 파일로 알아봄', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001 (1).jpg',
          size: 12345,
          existing: [('IMG_0001 (1).jpg', 12345)],
        ),
        isTrue,
      );
    });
  });

  group('배치: 건너뜀과 실패 분리, 대체 저장 없음', () {
    test('이미 정리된 파일은 skipped, 새로 복사한 것만 done', () async {
      final result = await runOrganizeBatch<int>(
        [1, 2, 3],
        copyOne: (i) async => i == 2, // 2번만 이미 있음
      );
      expect(result.done, [1, 3]);
      expect(result.skipped, [2]);
      expect(result.failures, isEmpty);
      expect(result.remaining, 0);
    });

    test('지정 폴더 복사 실패는 실패로 남고 다른 곳에 저장하지 않음', () async {
      // copyOne이 실패를 던지면 배치는 그 파일을 done/skipped 어디에도
      // 넣지 않는다 — 조용한 대체 저장이 끼어들 자리가 없다.
      final attempted = <int>[];
      final result = await runOrganizeBatch<int>(
        [1, 2, 3],
        copyOne: (i) async {
          attempted.add(i);
          if (i == 2) throw StateError('지정 폴더에 쓸 수 없어요');
          return false;
        },
      );
      expect(attempted, [1, 2, 3]); // 각 파일 한 번씩만 시도
      expect(result.done, [1, 3]);
      expect(result.skipped, isEmpty);
      expect(result.failures.map((f) => f.$1), [2]);
    });

    test('전부 이미 정리됨이면 done 0, skipped 전부 (재실행 시나리오)', () async {
      final result = await runOrganizeBatch<int>([
        1,
        2,
      ], copyOne: (i) async => true);
      expect(result.done, isEmpty);
      expect(result.skipped, [1, 2]);
    });
  });

  group('원본 삭제 허용 조건', () {
    test('복사 검증 끝난 이동만 삭제 가능', () {
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: true,
          alreadyExists: false,
        ),
        isTrue,
      );
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: false,
          alreadyExists: true,
        ),
        isTrue,
      );
    });

    test('복사 실패 시 원본 절대 삭제 금지', () {
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: false,
          alreadyExists: false,
        ),
        isFalse,
      );
    });

    test('원본 uri == 대상 uri면 삭제 안 함 (자기 자신 삭제 방지)', () {
      // PinPiece 폴더를 원본으로 같은 폴더에 이동 정리: 목적지의 기존
      // 파일이 원본 그 자체라 지우면 유일한 정리본이 사라진다.
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: false,
          alreadyExists: true,
          sameFile: true,
        ),
        isFalse,
      );
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: true,
          alreadyExists: false,
          sameFile: true,
        ),
        isFalse,
      );
      expect(isSameUri('content://media/1', 'content://media/1'), isTrue);
      expect(isSameUri('content://media/1', 'content://media/2'), isFalse);
      expect(isSameUri('', ''), isFalse);
    });

    test('복사 모드에서는 검증돼도 원본 유지', () {
      expect(
        shouldDeleteOriginal(
          moveMode: false,
          copyVerified: true,
          alreadyExists: false,
        ),
        isFalse,
      );
    });
  });

  group('삭제 동의 거부 분류', () {
    test('전부 삭제됨', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 3, consentRefused: false),
        DeleteConsentOutcome.allDeleted,
      );
    });

    test('동의 거부 — 하나도 안 지워짐, 원본 그대로', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 0, consentRefused: true),
        DeleteConsentOutcome.refused,
      );
    });

    test('일부만 삭제됨', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 1, consentRefused: true),
        DeleteConsentOutcome.partial,
      );
    });

    test('거부 아닌데 하나도 못 지움', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 0, consentRefused: false),
        DeleteConsentOutcome.noneDeleted,
      );
    });
  });

  group('무료 카운트 중복 차감 방지', () {
    test('같은 사진 재실행 시 다시 세지 않음', () {
      final first = countNewOrganizedKeys({}, ['a', 'b', 'c']);
      expect(first.newlyCounted, 3);
      final second = countNewOrganizedKeys(first.keys, ['a', 'b', 'c']);
      expect(second.newlyCounted, 0);
      final third = countNewOrganizedKeys(second.keys, ['c', 'd']);
      expect(third.newlyCounted, 1);
    });

    test('한 배치 안에 같은 사진이 두 번 있어도 한 번만 셈', () {
      final r = countNewOrganizedKeys({}, ['a', 'a', 'b']);
      expect(r.newlyCounted, 2);
    });

    test('고유 키: 이름+촬영시각+크기 우선, 모르면 URI 폴백', () {
      final t = DateTime(2026, 1, 3, 12);
      // URI가 달라도(이동 후 새 URI) 이름+시각+크기가 같으면 같은 사진
      expect(
        organizedIdentityKey(
          uri: 'content://media/123',
          name: 'a.jpg',
          takenAt: t,
          size: 100,
        ),
        organizedIdentityKey(
          uri: 'content://media/999',
          name: 'a.jpg',
          takenAt: t,
          size: 100,
        ),
      );
      expect(
        organizedIdentityKey(uri: '', name: 'a.jpg', takenAt: t, size: 100),
        isNot(
          organizedIdentityKey(uri: '', name: 'a.jpg', takenAt: t, size: 200),
        ),
      );
      // 촬영시각·크기를 모르면 URI 키로 폴백
      expect(
        organizedIdentityKey(uri: 'content://media/123', name: 'a.jpg'),
        'uri:content://media/123',
      );
    });

    test('키 마이그레이션: 옛 URI 키만 있어도 같은 사진으로 알아봄', () {
      final t = DateTime(2026, 1, 3, 12);
      // 0.5.18이 저장한 키 (URI 기반 해시라고 가정하고 원본 키로 대조)
      final known = {legacyOrganizedUriKey('content://media/123')};
      final group = organizedKeysFor(
        uri: 'content://media/123',
        name: 'a.jpg',
        takenAt: t,
        size: 100,
        destUri: 'content://media/555',
      );
      final r = countNewOrganizedKeyGroups(known, [group]);
      expect(r.newlyCounted, 0); // 다시 세지 않음
      // 새 키·목적지 URI 키까지 저장돼 다음 대조도 통과
      expect(r.keys, containsAll(group));
      // 이동 후 복사본(uri 555)을 다시 정리해도 새 사진 아님
      final group2 = organizedKeysFor(
        uri: 'content://media/555',
        name: 'a (1).jpg',
        takenAt: t,
        size: 100,
      );
      expect(countNewOrganizedKeyGroups(r.keys, [group2]).newlyCounted, 0);
      // 전혀 다른 사진은 새로 셈
      final group3 = organizedKeysFor(
        uri: 'content://media/777',
        name: 'b.jpg',
        takenAt: t,
        size: 200,
      );
      expect(countNewOrganizedKeyGroups(r.keys, [group3]).newlyCounted, 1);
    });
  });

  group('네이티브 회귀 방지 (소스 스캔)', () {
    test('listAlbums: 조회 컬럼에 없는 컬럼을 getColumnIndexOrThrow로 읽지 않음', () {
      final kt = File(
        'android/app/src/main/kotlin/app/travel/pinpiece/MainActivity.kt',
      ).readAsStringSync();
      final start = kt.indexOf('private fun listAlbums()');
      final end = kt.indexOf('private fun listOrganizedMedia');
      expect(start, greaterThanOrEqualTo(0));
      expect(end, greaterThan(start));
      final body = kt.substring(start, end);
      final colsBlock = RegExp(
        r'val cols = arrayOf\(([^)]*)\)',
      ).firstMatch(body)!.group(1)!;
      final queried = RegExp(
        r'MediaColumns\.(\w+)',
      ).allMatches(colsBlock).map((m) => m.group(1)).toSet();
      final read = RegExp(
        r'getColumnIndexOrThrow\(\s*MediaStore\.MediaColumns\.(\w+)',
      ).allMatches(body).map((m) => m.group(1)).toSet();
      // 0.5.18 크래시: SIZE를 조회하지 않고 읽었다
      expect(read.difference(queried), isEmpty);
      expect(queried, isNotEmpty);
    });

    test('listOrganizedMedia: 조회 컬럼에 없는 컬럼을 getColumnIndexOrThrow로 읽지 않음', () {
      final kt = File(
        'android/app/src/main/kotlin/app/travel/pinpiece/MainActivity.kt',
      ).readAsStringSync();
      final start = kt.indexOf('private fun listOrganizedMedia');
      final end = kt.indexOf('private fun listAlbumPhotos');
      expect(start, greaterThanOrEqualTo(0));
      expect(end, greaterThan(start));
      final body = kt.substring(start, end);
      final colsBlock = RegExp(
        r'val cols = mutableListOf\(([^)]*)\)',
      ).firstMatch(body)!.group(1)!;
      final queried = RegExp(
        r'MediaColumns\.(\w+)',
      ).allMatches(colsBlock).map((m) => m.group(1)).toSet();
      final read = RegExp(
        r'getColumnIndexOrThrow\(\s*MediaStore\.MediaColumns\.(\w+)',
      ).allMatches(body).map((m) => m.group(1)).toSet();
      expect(read.difference(queried), isEmpty);
      expect(queried, isNotEmpty);
    });

    test('매니페스트: 부분 접근 권한 선언 + 쓰기 권한 범위', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(manifest, contains('READ_MEDIA_VISUAL_USER_SELECTED'));
      expect(manifest, contains('READ_MEDIA_IMAGES'));
      expect(manifest, contains('WRITE_EXTERNAL_STORAGE'));
    });

    test('버전 표기 동기화: pubspec과 앱 정보 화면', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version: ([0-9.]+)\+',
        multiLine: true,
      ).firstMatch(pubspec)!.group(1)!;
      final main = File('lib/main.dart').readAsStringSync();
      // 앱 내 표기는 kAppVersion 상수를 쓰고, 상수가 pubspec과 같아야 한다.
      expect(main, contains("const kAppVersion = '$version'"));
      expect(main, contains(r'PinPiece $kAppVersion'));
    });
  });
}
