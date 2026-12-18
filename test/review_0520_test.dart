// 0.5.19 재검토(N-1~N-9) + #18 중간 단계 회귀 테스트 (0.5.20).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

String readMain() => File('lib/main.dart').readAsStringSync();
String readKt() => File(
  'android/app/src/main/kotlin/com/park/travel_photo/MainActivity.kt',
).readAsStringSync();

void main() {
  group('N-2 거주 국가 기본값', () {
    test('기존 설정 파일 + 저장값 없음 + English(US)면 한국 유지', () {
      // 폰 언어를 English(US)로 쓰는 한국 사용자가 업데이트로
      // 미국으로 바뀌면 한국 사진이 해외로 분류된다.
      expect(
        resolveHomeCountry(
          saved: null,
          hasSettingsFile: true,
          localeDefault: homeCountryForLocaleCode('US'),
        ),
        '한국',
      );
    });

    test('신규 사용자는 기기 지역 기본값 (확인 흐름에서 표시)', () {
      expect(
        resolveHomeCountry(
          saved: null,
          hasSettingsFile: false,
          localeDefault: homeCountryForLocaleCode('US'),
        ),
        '미국',
      );
      expect(homeCountryForLocaleCode('KR'), '한국');
      expect(homeCountryForLocaleCode('JP'), '일본');
      expect(homeCountryForLocaleCode(null), isNull);
      expect(homeCountryForLocaleCode('XX'), isNull);
    });

    test('저장된 값이 있으면 항상 그 값', () {
      expect(
        resolveHomeCountry(
          saved: '일본',
          hasSettingsFile: true,
          localeDefault: '미국',
        ),
        '일본',
      );
    });
  });

  group('N-3 여행 단위 부분 정리 계획', () {
    test('남은 1600, 여행 3개 합계 2500 → 앞 여행들만 정리', () {
      // 상한 = 1600 + 500 = 2100. 1000 + 800 = 1800까지 포함,
      // 다음 여행 700을 더하면 2500 > 2100이라 미룬다.
      final plan = planTripQuota(
        tripNewCounts: [1000, 800, 700],
        remaining: 1600,
      );
      expect(plan.includedTrips, 2);
      expect(plan.includedNew, 1800);
      expect(plan.deferredTrips, 1);
      expect(plan.deferredNew, 700);
    });

    test('상한과 정확히 같으면 포함', () {
      final plan = planTripQuota(tripNewCounts: [1100, 1000], remaining: 1600);
      expect(plan.includedTrips, 2);
      expect(plan.deferredTrips, 0);
    });

    test('첫 여행이 상한을 넘으면 건너뛰고 뒤의 작은 여행을 포함 (R-4)', () {
      // 0.5.20까지는 첫 초과 여행에서 멈춰 뒤 여행까지 막혔다.
      final plan = planTripQuota(tripNewCounts: [2200, 100], remaining: 1600);
      expect(plan.includedTrips, 1);
      expect(plan.includedIndexes, [1]);
      expect(plan.includedNew, 100);
      expect(plan.deferredTrips, 1);
      expect(plan.deferredNew, 2200);
    });

    test('남은 장수 0이면 초과 허용분만으로 정리하지 않음', () {
      final plan = planTripQuota(tripNewCounts: [100, 100], remaining: 0);
      expect(plan.includedTrips, 0);
      expect(plan.deferredNew, 200);
    });

    test('이미 정리된 여행(새로 셀 장수 0)은 앞에서 포함', () {
      final plan = planTripQuota(
        tripNewCounts: [0, 2000, 900],
        remaining: 1600,
      );
      expect(plan.includedTrips, 2);
      expect(plan.deferredTrips, 1);
    });
  });

  group('N-4 정리된 앨범 판정', () {
    test('상대 경로가 Pictures/PinPiece 아래면 앨범 이름과 무관하게 정리된 앨범', () {
      expect(
        isOrganizedAlbum(
          name: '26.1_뉴질랜드',
          relativePath: 'Pictures/PinPiece/여행사진/26.1_뉴질랜드/',
        ),
        isTrue,
      );
      expect(
        isOrganizedAlbum(name: 'PinPiece', relativePath: 'Pictures/PinPiece/'),
        isTrue,
      );
    });

    test('다른 경로의 앨범은 이름에 pinpiece가 있어도 정리된 앨범 아님', () {
      expect(
        isOrganizedAlbum(
          name: 'my pinpiece backup',
          relativePath: 'DCIM/Camera/',
        ),
        isFalse,
      );
      expect(
        isOrganizedAlbum(name: 'Camera', relativePath: 'DCIM/Camera/'),
        isFalse,
      );
    });

    test('경로를 모르면 이름으로 폴백 (구형 기기)', () {
      expect(isOrganizedAlbum(name: 'PinPiece'), isTrue);
      expect(isOrganizedAlbum(name: 'Camera'), isFalse);
    });
  });

  group('N-8 Block Store에는 기본 키만', () {
    test('기본 키는 이름+촬영시각+크기, 모르면 null (URI 키 제외)', () {
      final t = DateTime(2026, 1, 3, 12);
      expect(
        blockStoreIdentityKey(name: 'a.jpg', takenAt: t, size: 100),
        'file:a.jpg|${t.millisecondsSinceEpoch}|100',
      );
      expect(blockStoreIdentityKey(name: 'a.jpg', takenAt: t), isNull);
      expect(blockStoreIdentityKey(name: 'a.jpg', size: 100), isNull);
    });

    test('업그레이드 마이그레이션: 원격 URI 키 해시는 기본 키로 승격되지 않음', () {
      final identity = shortOrganizedKey('file:a.jpg|1|100');
      final uriKey = shortOrganizedKey('uri:content://media/123');
      final merged = mergeCounterOnLoad(
        localCount: 10,
        localKeys: {identity, uriKey},
        localIdentityKeys: {identity},
        // 0.5.19 이하 저장분: URI 키 해시가 섞여 있음
        remote: FreeCounterSnapshot(10, {identity, uriKey}),
      );
      expect(merged.count, 10);
      expect(merged.keys, containsAll([identity, uriKey])); // 로컬 대조 유지
      expect(merged.identityKeys, {identity}); // URI 키는 Block Store에서 빠짐
      final stored = encodeCounterEntries(
        blockStoreSnapshot(
          count: merged.count,
          identityKeys: merged.identityKeys,
        ),
      );
      expect(decodeCounterEntries(stored).keys, {identity});
      expect(decodeCounterEntries(stored).count, 10);
    });

    test('재설치: 로컬이 비어 있으면 원격 키를 기본 키로 이어받음', () {
      final identity = shortOrganizedKey('file:a.jpg|1|100');
      final merged = mergeCounterOnLoad(
        localCount: 0,
        localKeys: {},
        localIdentityKeys: {},
        remote: FreeCounterSnapshot(2000, {identity}),
      );
      expect(merged.count, 2000);
      expect(merged.identityKeys, {identity});
      expect(merged.keys, {identity});
    });
  });

  group('#18 국경 근처 확인 표시 (중간 단계)', () {
    test('기준값은 거리 차이 30km 이내', () {
      expect(kBorderAmbiguityKm, 30.0);
    });

    test('빈/브라티슬라바 중간 지점: 다른 나라 두 도시가 경합해 확인 필요', () {
      final check = nearestCityCheck(48.1784, 16.7407);
      expect(check.needsReview, isTrue);
      expect(check.city.country, isNot(check.secondCity.country));
      expect(check.secondKm - check.km, lessThanOrEqualTo(kBorderAmbiguityKm));
      // 분류 결과 자체는 기존 최근접 도시 판정과 같다
      expect(check.city.city, nearestCity(48.1784, 16.7407).city.city);
    });

    test('서울 중심: 확인 표시 없음 (secondCity는 가장 가까운 다른 나라 도시)', () {
      final check = nearestCityCheck(37.5665, 126.978);
      expect(check.city.country, '한국');
      // R-2: 두 번째 도시가 아니라 가장 가까운 다른 나라 도시와 비교한다.
      expect(check.secondCity.country, isNot('한국'));
      expect(check.secondKm - check.km, greaterThan(kBorderAmbiguityKm));
      expect(check.farFromCity, isFalse);
      expect(check.needsReview, isFalse);
    });

    test('사진 항목에 확인 표시가 붙는다', () async {
      final item = await photoItemFromBytes(
        const [],
        'border.jpg',
        nativeLat: 48.1784,
        nativeLng: 16.7407,
      );
      expect(item.borderNeedsReview, isTrue);
      expect(item.borderOtherPlace, isNotNull);
      expect(item.place, isNotNull);
    });
  });

  group('네이티브/CI 회귀 방지 (소스 스캔)', () {
    test('N-1: integration_test에 불필요한 material import 없음 + info 비치명', () {
      final it = File('integration_test/app_test.dart').readAsStringSync();
      expect(it, isNot(contains("import 'package:flutter/material.dart';")));
      final wf = File('.github/workflows/test.yml').readAsStringSync();
      expect(wf, contains('flutter analyze --no-fatal-infos'));
    });

    test('N-5: 앨범 조회 실패가 Log.w + 개발자 로그로 남음', () {
      final kt = readKt();
      expect(kt, contains('Log.w("PinPiece"'));
      expect(kt, contains('listAlbums'));
      expect(kt, contains('조회 실패'));
      expect(kt, contains('"nativeLogs"'));
      expect(readMain(), contains('_pullNativeLogs'));
      // 에뮬레이터 CI 권한 부여 + 앨범 1개 이상 확인
      final script = File(
        '.github/scripts/emulator-test.sh',
      ).readAsStringSync();
      expect(script, contains('pm grant'));
      expect(script, contains('EXPECT_ALBUMS=true'));
    });

    test('N-6: 표지 교체는 임시 이름 복사 후 기존 삭제·이름 변경 순서', () {
      final kt = readKt();
      final start = kt.indexOf('private fun replaceCoverInMediaStore');
      final body = kt.substring(
        start,
        kt.indexOf('private fun replaceCoverInDir'),
      );
      expect(
        body.indexOf('copyToMediaStore'),
        lessThan(body.indexOf('deleteCoverInMediaStore')),
      );
      expect(body, contains('pinpiece-cover-tmp-'));
      expect(kt, contains('기존 표지 삭제 거부'));
      // Dart는 삭제 후 복사 순서를 쓰지 않는다
      final main = readMain();
      expect(main, contains('replaceCoverInMediaStore'));
      expect(main, contains('replaceCoverInDir'));
      expect(main, isNot(contains("invokeMethod<int>('deleteCoverInDir'")));
      expect(
        main,
        isNot(contains("invokeMethod<int>('deleteCoverInMediaStore'")),
      );
    });

    test('N-7: API 34+ 권한 요청에 READ_MEDIA_VISUAL_USER_SELECTED 포함', () {
      final kt = readKt();
      final start = kt.indexOf('private fun ensurePhotoAccess');
      final body = kt.substring(
        start,
        kt.indexOf('private fun ensureWriteAccess'),
      );
      expect(body, contains('SDK_INT >= 34'));
      expect(body, contains('READ_MEDIA_VISUAL_USER_SELECTED'));
    });

    test('N-9: 정리 배치 시작 시 폴더 목록 캐시 비움', () {
      expect(readKt(), contains('"clearFolderCache"'));
      expect(readKt(), contains('folderCache.clear()'));
      final main = readMain();
      final runStart = main.indexOf('Future<void> _runOrganize(');
      final batchStart = main.indexOf('runOrganizeBatch', runStart);
      final clearAt = main.indexOf('clearFolderCache', runStart);
      expect(clearAt, greaterThan(runStart));
      expect(clearAt, lessThan(batchStart));
    });

    test('N-4: listAlbums가 RELATIVE_PATH를 반환', () {
      final kt = readKt();
      final start = kt.indexOf('private fun listAlbums()');
      final body = kt.substring(
        start,
        kt.indexOf('private fun listAlbumPhotos'),
      );
      expect(body, contains('RELATIVE_PATH'));
      expect(body, contains('"relativePath" to album.relativePath'));
    });
  });
}
