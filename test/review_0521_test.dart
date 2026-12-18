// 0.5.20 재검토(R-1~R-8, 이슈 #20~#26·#18) 회귀 테스트 (0.5.21).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

void main() {
  group('R-1 무료 카운터가 재실행마다 부풀지 않음 (#20)', () {
    test('사진 1장(키 3개) 정리 후 mergeCounterOnLoad 두 번 돌려도 카운트 1', () {
      final identity = shortOrganizedKey('file:a.jpg|1|100');
      final uriKey = shortOrganizedKey('uri:content://media/1');
      final destKey = shortOrganizedKey('uri:content://media/2');
      var localCount = 1;
      var localKeys = {identity, uriKey, destKey};
      var identityKeys = {identity};
      for (var restart = 0; restart < 2; restart++) {
        final merged = mergeCounterOnLoad(
          localCount: localCount,
          localKeys: localKeys,
          localIdentityKeys: identityKeys,
          remote: blockStoreSnapshot(
            count: localCount,
            identityKeys: identityKeys,
          ),
        );
        expect(merged.count, 1, reason: '재실행 $restart회차');
        localCount = merged.count;
        localKeys = merged.keys;
        identityKeys = merged.identityKeys;
      }
      expect(freeRemainingCount(localCount), 1999);
    });

    test('700장 정리 후 재시작해도 남은 장수 1,300 유지', () {
      final identityKeys = {
        for (var i = 0; i < 700; i++) shortOrganizedKey('file:p$i.jpg|1|100'),
      };
      // 사진마다 기본 키 + 원본/목적지 URI 키 = 키 2,100개.
      final localKeys = {
        ...identityKeys,
        for (var i = 0; i < 700; i++) shortOrganizedKey('uri:src/$i'),
        for (var i = 0; i < 700; i++) shortOrganizedKey('uri:dst/$i'),
      };
      var count = 700;
      var keys = localKeys;
      var identity = identityKeys;
      for (var restart = 0; restart < 2; restart++) {
        final merged = mergeCounterOnLoad(
          localCount: count,
          localKeys: keys,
          localIdentityKeys: identity,
          remote: blockStoreSnapshot(count: count, identityKeys: identity),
        );
        count = merged.count;
        keys = merged.keys;
        identity = merged.identityKeys;
        expect(count, 700, reason: '재실행 $restart회차');
        expect(freeRemainingCount(count), 1300);
      }
    });

    test('재설치 복원도 저장된 카운트 값을 그대로 믿음', () {
      final merged = mergeCounterOnLoad(
        localCount: 0,
        localKeys: {},
        localIdentityKeys: {},
        remote: FreeCounterSnapshot(700, {
          for (var i = 0; i < 700; i++) shortOrganizedKey('file:p$i.jpg|1|100'),
        }),
      );
      expect(merged.count, 700);
      expect(freeRemainingCount(merged.count), 1300);
    });

    test('개발자 메뉴에 카운터 재계산/초기화 수단이 있음', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main, contains('무료 카운터 재계산'));
      expect(main, contains('무료 카운터 초기화'));
      expect(main, contains('_devFixFreeCounter'));
    });
  });

  group('R-2 국경 표시: 가장 가까운 다른 나라 도시와 비교 (#18)', () {
    test('바레세 근처(45.8, 8.8): 스위스 분류 + 이탈리아 밀라노 경합 표시', () {
      final check = nearestCityCheck(45.8, 8.8);
      expect(check.city.country, '스위스'); // 분류 결과 불변
      expect(check.city.city, nearestCity(45.8, 8.8).city.city);
      expect(check.secondCity.country, '이탈리아');
      expect(check.secondKm - check.km, lessThanOrEqualTo(kBorderAmbiguityKm));
      expect(check.needsReview, isTrue);
      expect(check.farFromCity, isFalse);
    });

    test('프라이부르크(48.0, 8.0): 스위스 바젤 분류 + 프랑스 스트라스부르 경합 표시', () {
      final check = nearestCityCheck(48.0, 8.0);
      expect(check.city.country, '스위스');
      expect(check.city.city, nearestCity(48.0, 8.0).city.city);
      expect(check.secondCity.country, '프랑스');
      expect(check.secondKm - check.km, lessThanOrEqualTo(kBorderAmbiguityKm));
      expect(check.needsReview, isTrue);
    });

    test('이과수 폭포(-25.70, -54.44): 먼 거리 표시, 분류는 상파울루 그대로', () {
      final check = nearestCityCheck(-25.70, -54.44);
      expect(check.city.city, '상파울루');
      expect(check.km, greaterThan(kFarCityKm));
      expect(check.farFromCity, isTrue);
      expect(check.needsReview, isTrue);
    });

    test('사진 항목: 먼 도시는 경합 도시 없이 표시만 붙음', () async {
      final item = await photoItemFromBytes(
        const [],
        'iguazu.jpg',
        nativeLat: -25.70,
        nativeLng: -54.44,
      );
      expect(item.borderNeedsReview, isTrue);
      expect(item.borderFarFromCity, isTrue);
      expect(item.borderOtherPlace, isNull);
      expect(item.place?.city, '상파울루');
    });

    test('사진 항목: 바레세는 경합 도시가 함께 붙음', () async {
      final item = await photoItemFromBytes(
        const [],
        'varese.jpg',
        nativeLat: 45.8,
        nativeLng: 8.8,
      );
      expect(item.borderNeedsReview, isTrue);
      expect(item.borderFarFromCity, isFalse);
      expect(item.borderOtherPlace, contains('이탈리아'));
    });
  });

  group('R-3 부분 정리 문구 (#21)', () {
    test('한국어: 다음으로 미뤘어요 대신 평생 이용권 안내', () {
      const s = AppStrings('ko');
      expect(s.deferredTripsNote(2, 300), contains('평생 이용권으로 정리할 수 있어요'));
      expect(s.deferredTripsNote(2, 300), isNot(contains('다음으로 미뤘')));
      expect(s.partialTripsPreviewNote(2, 300), contains('평생 이용권으로 정리할 수 있어요'));
      expect(s.partialTripsPreviewNote(2, 300), isNot(contains('미뤄요')));
    });

    test('영어/일본어 문구도 평생 이용권 안내', () {
      expect(
        const AppStrings('en').deferredTripsNote(2, 300),
        contains('lifetime pass'),
      );
      expect(
        const AppStrings('ja').deferredTripsNote(2, 300),
        contains('生涯パス'),
      );
      expect(
        const AppStrings('en').partialTripsPreviewNote(2, 300),
        contains('lifetime pass'),
      );
      expect(
        const AppStrings('ja').partialTripsPreviewNote(2, 300),
        contains('生涯パス'),
      );
    });
  });

  group('R-4 큰 여행이 뒤의 작은 여행을 막지 않음 (#22)', () {
    test('넘치는 여행은 건너뛰고 뒤 여행 계속 포함, 오래된 순서 유지', () {
      // 남은 100, 상한 600: 500 포함 → 400 건너뜀 → 100 포함(누적 600).
      final plan = planTripQuota(
        tripNewCounts: [500, 400, 100],
        remaining: 100,
      );
      expect(plan.includedIndexes, [0, 2]);
      expect(plan.includedTrips, 2);
      expect(plan.includedNew, 600);
      expect(plan.deferredTrips, 1);
      expect(plan.deferredNew, 400);
    });

    test('새 차감 0장 여행은 남은 장수 0이어도 항상 포함', () {
      final plan = planTripQuota(tripNewCounts: [0, 100, 0], remaining: 0);
      expect(plan.includedIndexes, [0, 2]);
      expect(plan.includedNew, 0);
      expect(plan.deferredTrips, 1);
      expect(plan.deferredNew, 100);
    });

    test('새 차감 0장 여행은 큰 여행 뒤에 있어도 포함', () {
      final plan = planTripQuota(
        tripNewCounts: [2200, 0, 100],
        remaining: 1600,
      );
      expect(plan.includedIndexes, [1, 2]);
      expect(plan.deferredNew, 2200);
    });
  });

  group('R-5 SAF 지정 폴더 정리 앨범 판정 (#23)', () {
    const treeUri =
        'content://com.android.externalstorage.documents/tree/'
        'primary%3ADCIM%2F%EC%97%AC%ED%96%89'; // primary:DCIM/여행

    test('트리 URI에서 상대 경로 추출', () {
      expect(safTreeRelativePath(treeUri), 'dcim/여행');
      expect(
        safTreeRelativePath(
          'content://com.android.externalstorage.documents/tree/primary%3A',
        ),
        '',
      );
      expect(safTreeRelativePath(null), isNull);
      expect(safTreeRelativePath(''), isNull);
      expect(
        safTreeRelativePath('content://x/document/primary%3ADCIM'),
        isNull,
      );
    });

    test('지정 폴더 아래 정리 루트 안 앨범은 정리된 앨범', () {
      expect(
        isOrganizedAlbum(
          name: '26.1_뉴질랜드',
          relativePath: 'DCIM/여행/여행사진/26.1_뉴질랜드/',
          destTreeUri: treeUri,
        ),
        isTrue,
      );
      expect(
        isOrganizedAlbum(
          name: '26.1_뉴질랜드',
          relativePath: 'DCIM/여행/TravelPhotos/26.1_뉴질랜드/',
          destTreeUri: treeUri,
        ),
        isTrue,
      );
    });

    test('지정 폴더 안이라도 정리 루트 밖 사용자 폴더는 아님', () {
      expect(
        isOrganizedAlbum(
          name: '가족사진',
          relativePath: 'DCIM/여행/가족사진/',
          destTreeUri: treeUri,
        ),
        isFalse,
      );
      expect(
        isOrganizedAlbum(
          name: 'Camera',
          relativePath: 'DCIM/Camera/',
          destTreeUri: treeUri,
        ),
        isFalse,
      );
    });

    test('지정 폴더가 없으면 기존 판정 그대로', () {
      expect(
        isOrganizedAlbum(
          name: '26.1_뉴질랜드',
          relativePath: 'DCIM/여행/여행사진/26.1_뉴질랜드/',
        ),
        isFalse,
      );
      expect(
        isOrganizedAlbum(
          name: '26.1_뉴질랜드',
          relativePath: 'Pictures/PinPiece/여행사진/26.1_뉴질랜드/',
          destTreeUri: treeUri,
        ),
        isTrue,
      );
    });

    test('저장 공간 루트 지정: 루트 아래 정리 폴더 앨범 판정', () {
      const rootTree =
          'content://com.android.externalstorage.documents/tree/primary%3A';
      expect(
        isOrganizedAlbum(
          name: '26.1_뉴질랜드',
          relativePath: '여행사진/26.1_뉴질랜드/',
          destTreeUri: rootTree,
        ),
        isTrue,
      );
      expect(
        isOrganizedAlbum(
          name: 'Camera',
          relativePath: 'DCIM/Camera/',
          destTreeUri: rootTree,
        ),
        isFalse,
      );
    });
  });

  group('R-6 에뮬레이터 CI (#24)', () {
    test('버전 변경 push에서도 에뮬레이터 job 실행', () {
      final wf = File('.github/workflows/test.yml').readAsStringSync();
      expect(wf, contains('version-changed'));
      expect(wf, contains('pubspec.yaml'));
      expect(wf, contains("grep -qE '^[+-]version:'"));
      // push 전체를 건너뛰던 옛 조건은 없어야 한다.
      expect(wf, isNot(contains("if: github.event_name != 'push'")));
    });
  });

  group('R-7 표지 교체 실패 안내 (#25)', () {
    test('결과 화면 문구 (ko/en/ja)', () {
      expect(
        const AppStrings('ko').coverReplaceFailedNote(2),
        contains('표지 2개를 바꾸지 못했어요'),
      );
      expect(
        const AppStrings('en').coverReplaceFailedNote(2),
        contains('cover'),
      );
      expect(
        const AppStrings('ja').coverReplaceFailedNote(2),
        contains('表紙2枚'),
      );
    });

    test('표지 실패를 세어 결과에 표시하는 코드가 있음', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main, contains('coverFailed++'));
      expect(main, contains('coverReplaceFailedNote(coverFailed)'));
    });
  });

  group('R-8 거주 국가 1회 재확인 (#26)', () {
    test('확인 표시 없이 한국이 아닌 저장값만 재확인', () {
      expect(needsHomeCountryReconfirm(saved: '미국', confirmed: false), isTrue);
      expect(needsHomeCountryReconfirm(saved: '미국', confirmed: true), isFalse);
      expect(needsHomeCountryReconfirm(saved: '한국', confirmed: false), isFalse);
      expect(needsHomeCountryReconfirm(saved: null, confirmed: false), isFalse);
      expect(needsHomeCountryReconfirm(saved: '', confirmed: false), isFalse);
    });
  });
}
