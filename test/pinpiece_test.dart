import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

PhotoItem gps(
  String name,
  double lat,
  double lng,
  DateTime taken, {
  bool isVideo = false,
  String? albumId,
}) {
  final near = nearestCity(lat, lng);
  return PhotoItem(
    path: '/tmp/$name',
    name: name,
    lat: lat,
    lng: lng,
    takenAt: taken,
    place: near.city,
    distanceKm: near.km,
    isVideo: isVideo,
    albumId: albumId,
  );
}

void main() {
  group('거주 국가 설정 (#17)', () {
    test('거주 국가를 일본으로 바꾸면 일본 사진이 국내로 분류', () {
      final tokyo = gps('tokyo.jpg', 35.68, 139.69, DateTime(2026, 1, 5));
      final seoul = gps('seoul.jpg', 37.56, 126.97, DateTime(2026, 1, 5));
      expect(homeCountry, kHomeCountry); // 기본 한국
      expect(seoul.isDomestic, isTrue);
      expect(tokyo.isDomestic, isFalse);
      homeCountry = '일본';
      try {
        expect(tokyo.isDomestic, isTrue);
        expect(seoul.isDomestic, isFalse);
        expect(homeCountryOptions, containsAll(['한국', '일본']));
      } finally {
        homeCountry = kHomeCountry;
      }
    });
  });

  group('영상 판별·길이', () {
    test('확장자로 영상 판별 (대문자 포함)', () {
      expect(isVideoName('VID_20261127.mp4'), isTrue);
      expect(isVideoName('clip.MOV'), isTrue);
      expect(isVideoName('photo.heic'), isFalse);
      expect(isVideoName('IMG_0001.JPG'), isFalse);
    });
    test('길이 표기', () {
      expect(durationLabel(42000), '0:42');
      expect(durationLabel(725000), '12:05');
      expect(durationLabel(3753000), '1:02:33');
      expect(durationLabel(null), '');
      expect(durationLabel(0), '');
    });
  });

  group('파일명 날짜 (카톡식 포함)', () {
    test('여러 형식', () {
      expect(
        dateFromFilename('IMG_20261127_101530.jpg'),
        DateTime(2026, 11, 27),
      );
      expect(
        dateFromFilename('KakaoTalk_20261127_101530.jpg'),
        DateTime(2026, 11, 27),
      );
      expect(dateFromFilename('2026-11-27 photo.jpg'), DateTime(2026, 11, 27));
      expect(dateFromFilename('photo.jpg'), isNull);
      expect(dateFromFilename('IMG_20261340.jpg'), isNull);
    });
    test('에포크 ms 파일명 (카톡 수신 사진)', () {
      // 1793017967079 = 2026-10-26 (UTC 12:32)
      final d = dateFromFilename('1793017967079.jpg');
      expect(d, isNotNull);
      expect(d!.toUtc(), DateTime.utc(2026, 10, 26, 12, 32, 47, 79));
      expect(dateFromFilename('1793347227752.jpg')!.toUtc().day, 30);
      // 짧은 숫자 파일명은 날짜로 오인하지 않음
      expect(dateFromFilename('12345678.jpg'), isNull);
    });
  });

  group('베를린 앨범 누락 재현 (2026-10-26~29)', () {
    // Park님 폴더 비교: 원본 135개 중 GPS 베를린 34개 + 위치 없음 78개 누락.
    // 위치 없는 파일은 에포크 파일명, 촬영시간이 여행과 어긋나거나(수신일)
    // 없어도, 직접 고른 앨범 안이면 같은 여행으로 추정돼야 한다.
    List<PhotoItem> berlinAlbum() {
      final items = <PhotoItem>[];
      for (var i = 0; i < 34; i++) {
        items.add(
          gps(
            '202610${26 + i % 4}_0702${(10 + i).toString().padLeft(2, '0')}.jpg',
            52.52,
            13.405,
            DateTime(2026, 10, 26 + i % 4, 7 + i % 12),
            albumId: 'berlin',
          ),
        );
      }
      for (var i = 0; i < 78; i++) {
        items.add(
          PhotoItem(
            path: '/tmp/${1793017967079 + i * 100000}.jpg',
            name: '${1793017967079 + i * 100000}.jpg',
            // 절반은 촬영시간이 수신일(12월)로 밀림, 절반은 없음
            takenAt: i.isEven ? DateTime(2026, 12, 10) : null,
            albumId: 'berlin',
          ),
        );
      }
      return items;
    }

    test('앨범 안 GPS 없는 78개 전부 같은 여행으로 추정', () {
      final items = berlinAlbum();
      computeRecommendations(items);
      final noGps = items.where((p) => !p.hasGps).toList();
      expect(noGps.length, 78);
      expect(noGps.where((p) => p.recommended != null).length, 78);
      expect(noGps.every((p) => p.recommendedFromAlbum), isTrue);
      expect(noGps.first.recommended!.city, '베를린');
    });

    test('GPS 베를린 34개는 한 폴더 날짜로 묶임', () {
      final items = berlinAlbum();
      computeRecommendations(items);
      for (final p in items.where((p) => p.recommended != null)) {
        p.place = p.recommended;
        p.inferredPlace = true;
      }
      assignTrips(items);
      expect(items.map((p) => p.segmentDate).toSet(), {'26.10'});
      expect(items.every((p) => p.place != null), isTrue);
      for (final p in items) {
        expect(
          excludedReasonFor(p, inPeriod: true, includeDomestic: false),
          isNull,
        );
      }
    });

    test('여러 나라·긴 기간 섞인 앨범은 일괄 추정 안 함', () {
      final items = [
        gps('a.jpg', 52.52, 13.405, DateTime(2026, 10, 26), albumId: 'camera'),
        gps('b.jpg', 37.53, 126.93, DateTime(2026, 5, 10), albumId: 'camera'),
        gps('c.jpg', -45.03, 168.66, DateTime(2026, 11, 30), albumId: 'camera'),
        PhotoItem(
          path: '/tmp/1793017967079.jpg',
          name: '1793017967079.jpg',
          takenAt: DateTime(2020, 1, 1),
          albumId: 'camera',
        ),
      ];
      computeRecommendations(items);
      expect(items.last.recommendedFromAlbum, isFalse);
    });
  });

  group('GPS 없는 항목 추정 분류', () {
    test('여행 기간 안 사진·영상은 추정, 먼 날짜는 추정 안 됨', () {
      final trip = [
        gps('a.jpg', -45.03, 168.66, DateTime(2026, 11, 30)), // 퀸스타운
        gps('b.jpg', -45.03, 168.66, DateTime(2026, 12, 1)),
      ];
      final kakao = PhotoItem(
        path: '/tmp/KakaoTalk_20261130.jpg',
        name: 'KakaoTalk_20261130.jpg',
        takenAt: DateTime(2026, 11, 30, 15),
      );
      final video = PhotoItem(
        path: '/tmp/VID_20261201.mp4',
        name: 'VID_20261201.mp4',
        takenAt: DateTime(2026, 12, 1, 10),
        isVideo: true,
        durationMs: 30000,
      );
      final far = PhotoItem(
        path: '/tmp/old.jpg',
        name: 'old.jpg',
        takenAt: DateTime(2020, 1, 1),
      );
      computeRecommendations([...trip, kakao, video, far]);
      expect(kakao.recommended, isNotNull);
      expect(video.recommended, isNotNull);
      expect(far.recommended, isNull);
    });
  });

  group('촬영시간 앞뒤 GPS 추정 강화', () {
    PhotoItem noGps(String name, DateTime taken, {String? albumId}) =>
        PhotoItem(
          path: '/tmp/$name',
          name: name,
          takenAt: taken,
          albumId: albumId,
        );
    // 도쿄 35.68,139.69 / 오사카 34.69,135.50
    test('앞뒤 같은 도시 사이 사진은 그 도시로 확정 (높음)', () {
      final items = [
        gps('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)),
        gps('b.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 18)),
        noGps('x.jpg', DateTime(2026, 6, 1, 13)),
      ];
      computeRecommendations(items);
      expect(items.last.recommended!.city, '도쿄');
      expect(items.last.inferenceConfidence, InferenceConfidence.high);
      expect(
        items.last.recommendReason?.kind,
        RecommendReasonKind.timeNeighborsSameCity,
      );
      expect(
        recommendReasonLabel(
          items.last.recommendReason!,
          const AppStrings('ko'),
        ),
        contains('앞뒤 GPS 사진이 모두 도쿄'),
      );
    });

    test('도시 이동 중에는 시간상 가까운 쪽 도시', () {
      final items = [
        gps('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)), // 도쿄
        gps('b.jpg', 34.69, 135.50, DateTime(2026, 6, 1, 21)), // 오사카
        noGps('near-osaka.jpg', DateTime(2026, 6, 1, 18)),
        noGps('near-tokyo.jpg', DateTime(2026, 6, 1, 10, 30)),
      ];
      computeRecommendations(items);
      expect(items[2].recommended!.city, '오사카');
      expect(items[3].recommended!.city, '도쿄');
      expect(items[2].recommendReason?.kind, RecommendReasonKind.timeMoving);
      expect(
        recommendReasonLabel(items[2].recommendReason!, const AppStrings('ko')),
        contains('이동 중'),
      );
    });

    test('이동 중 거의 같은 거리면 추정 안 함', () {
      final items = [
        gps('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)),
        gps('b.jpg', 34.69, 135.50, DateTime(2026, 6, 2, 9)),
        noGps('mid.jpg', DateTime(2026, 6, 1, 21)),
      ];
      computeRecommendations(items);
      expect(items.last.recommended, isNull);
    });

    test('간격이 크면 제외, 48~72시간은 신뢰도 낮음', () {
      final items = [
        gps('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)),
        noGps('low.jpg', DateTime(2026, 6, 3, 21)), // 60시간 뒤
        noGps('far.jpg', DateTime(2026, 6, 20, 9)), // 19일 뒤
      ];
      computeRecommendations(items);
      expect(items[1].recommended!.city, '도쿄');
      expect(items[1].inferenceConfidence, InferenceConfidence.low);
      expect(items[2].recommended, isNull);
    });

    test('같은 도시라도 앞뒤 간격이 너무 크면 사이 사진 제외', () {
      final items = [
        gps('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)),
        gps('b.jpg', 35.68, 139.69, DateTime(2026, 7, 1, 9)),
        noGps('mid.jpg', DateTime(2026, 6, 16, 9)),
        // 여행 중 GPS가 띄엄띄엄한 경우는 같은 도시로 추정 (낮음)
        gps('c.jpg', 34.69, 135.50, DateTime(2026, 8, 1, 9)),
        gps('d.jpg', 34.69, 135.50, DateTime(2026, 8, 9, 9)),
        noGps('sparse.jpg', DateTime(2026, 8, 5, 9)),
      ];
      computeRecommendations(items);
      expect(items[2].recommended, isNull);
      expect(items[5].recommended!.city, '오사카');
      expect(items[5].inferenceConfidence, InferenceConfidence.low);
    });

    test('앨범 안 여러 도시는 촬영시간으로 도시까지 정함', () {
      // 퀸스타운 -45.03,168.66 / 와나카 -44.70,169.13 (같은 나라)
      final items = [
        gps('a.jpg', -45.03, 168.66, DateTime(2026, 11, 30, 9), albumId: 'nz'),
        gps('b.jpg', -44.70, 169.13, DateTime(2026, 12, 1, 9), albumId: 'nz'),
        noGps('x.jpg', DateTime(2026, 12, 1, 7), albumId: 'nz'),
      ];
      computeRecommendations(items);
      expect(items.last.recommendedFromAlbum, isTrue);
      expect(items.last.recommended!.city, '와나카');
    });

    test('시간 추정이 안 되면 파일명 도시명으로 폴백', () {
      final items = [
        gps('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)),
        noGps('오사카 성.jpg', DateTime(2020, 1, 1)),
      ];
      computeRecommendations(items);
      expect(items.last.recommended!.city, '오사카');
      expect(items.last.inferenceConfidence, InferenceConfidence.medium);
    });
  });

  group('정리 제외 사유', () {
    test('위치 없음/국내/기간 밖/정상', () {
      final noGps = PhotoItem(path: '/tmp/x.jpg', name: 'x.jpg');
      expect(
        excludedReasonFor(noGps, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.noLocation,
      );
      final seoul = gps('seoul.jpg', 37.53, 126.93, DateTime(2026, 5, 10));
      expect(
        excludedReasonFor(seoul, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.domestic,
      );
      expect(
        excludedReasonFor(seoul, inPeriod: true, includeDomestic: true),
        isNull,
      );
      final overseas = gps('q.jpg', -45.03, 168.66, DateTime(2026, 11, 30));
      expect(
        excludedReasonFor(
          overseas,
          inPeriod: false,
          includeDomestic: false,
        )?.code,
        ExcludedReasonCode.outsidePeriod,
      );
      expect(
        excludedReasonFor(overseas, inPeriod: true, includeDomestic: false),
        isNull,
      );
      final overseasVideo = gps(
        'v.mp4',
        -45.03,
        168.66,
        DateTime(2026, 11, 30),
        isVideo: true,
      );
      expect(
        excludedReasonFor(
          overseasVideo,
          inPeriod: true,
          includeDomestic: false,
        ),
        isNull,
      );
    });
  });

  group('화면 크기별 렌더링 (폰/태블릿/폴더블)', () {
    for (final (label, size) in [
      ('phone', const Size(390, 844)),
      ('tablet', const Size(1280, 800)),
      ('foldable-open', const Size(717, 512)),
      ('foldable-closed', const Size(344, 882)),
    ]) {
      testWidgets(label, (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const TravelPhotoApp());
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('PinPiece'), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('대표 썸네일 선택 (지도 핀·스탬프 공통)', () {
    PhotoItem item(String name, {bool isVideo = false, String uri = ''}) =>
        PhotoItem(
          path: uri.isEmpty ? '/tmp/$name' : '',
          uri: uri,
          name: name,
          isVideo: isVideo,
        );
    String keyOf(PhotoItem p) =>
        p.uri.isNotEmpty ? p.uri : (p.path.isNotEmpty ? p.path : p.name);

    test('대표 지정 사진이 목록에 있으면 그 사진', () {
      final a = item('a.jpg');
      final b = item('b.jpg', uri: 'content://media/2');
      final picked = representativePhotoOf(
        [a, b],
        {'일본': 'content://media/2'},
        keyOf,
      );
      expect(picked, same(b));
    });

    test('대표 지정이 다른 도시 사진이면 이 도시 첫 사진', () {
      final tokyo = item('tokyo.jpg');
      final picked = representativePhotoOf(
        [tokyo],
        {'미국': '/tmp/lasvegas.jpg'},
        keyOf,
      );
      expect(picked, same(tokyo));
    });

    test('지정 없으면 영상보다 사진 우선, 표시 불가면 null', () {
      final v = item('v.mp4', isVideo: true);
      final p = item('p.jpg');
      expect(representativePhotoOf([v, p], {}, keyOf), same(p));
      expect(representativePhotoOf([v], {}, keyOf), same(v));
      final hidden = PhotoItem(path: '', name: 'x.jpg');
      expect(representativePhotoOf([hidden], {}, keyOf), isNull);
      expect(representativePhotoOf([], {}, keyOf), isNull);
    });
  });

  group('넓은 화면 목업 구성', () {
    testWidgets('태블릿: 상단 가운데 탭 + 하단 바 없음', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const TravelPhotoApp());
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('지도 앨범'), findsWidgets);
      expect(find.text('폴더 미리보기'), findsWidgets);
      expect(find.text('나라 스탬프'), findsWidgets);
      expect(find.text('사진 목록'), findsNothing);
      // 폰 하단 바 라벨은 없어야 함
      expect(find.text('홈'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('폴드 펼침(717)도 넓은 화면 탭', (tester) async {
      tester.view.physicalSize = const Size(717, 512);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const TravelPhotoApp());
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('지도 앨범'), findsWidgets);
      expect(find.text('홈'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('폰은 기존 하단 바', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const TravelPhotoApp());
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('홈'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
  group('여행 기간 폴더 방식 (0.5.15)', () {
    test('날짜 폴더 이름: 기간 범위 yy.mm.dd 표기', () {
      expect(
        dateRangeFolderName(DateTime(2026, 1, 3), DateTime(2026, 1, 10)),
        '26.01.03-01.10',
      );
      expect(
        dateRangeFolderName(DateTime(2026, 1, 3), DateTime(2026, 1, 3)),
        '26.01.03',
      );
      expect(
        dateRangeFolderName(DateTime(2025, 12, 28), DateTime(2026, 1, 3)),
        '25.12.28-26.01.03',
      );
    });

    test('날짜 방식: 무GPS·국내 사진도 정리 대상, 빠지지 않음', () {
      final noGps = PhotoItem(
        path: '/tmp/a.jpg',
        name: 'a.jpg',
        takenAt: DateTime(2026, 1, 5),
      );
      final domestic = gps('b.jpg', 37.56, 126.97, DateTime(2026, 1, 5));
      expect(domestic.isDomestic, isTrue);
      for (final p in [noGps, domestic]) {
        expect(isOrganizeTarget(p, dateOnly: true), isTrue);
        expect(
          excludedReasonFor(
            p,
            inPeriod: true,
            includeDomestic: false,
            dateOnly: true,
          ),
          isNull,
        );
      }
      // 기간 밖은 날짜 방식에서도 제외
      expect(
        excludedReasonFor(
          noGps,
          inPeriod: false,
          includeDomestic: false,
          dateOnly: true,
        ),
        isNotNull,
      );
    });

    test('GPS 방식: 기존 동작 유지 (무GPS 제외, 국내 제외)', () {
      final noGps = PhotoItem(
        path: '/tmp/a.jpg',
        name: 'a.jpg',
        takenAt: DateTime(2026, 1, 5),
      );
      final domestic = gps('b.jpg', 37.56, 126.97, DateTime(2026, 1, 5));
      final foreign = gps('c.jpg', 52.52, 13.405, DateTime(2026, 1, 5));
      expect(isOrganizeTarget(noGps, dateOnly: false), isFalse);
      expect(isOrganizeTarget(foreign, dateOnly: false), isTrue);
      expect(
        excludedReasonFor(noGps, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.noLocation,
      );
      expect(
        excludedReasonFor(
          domestic,
          inPeriod: true,
          includeDomestic: false,
        )?.code,
        ExcludedReasonCode.domestic,
      );
      expect(
        excludedReasonFor(foreign, inPeriod: true, includeDomestic: false),
        isNull,
      );
    });

    testWidgets('기간 설정 선택 시트: 두 선택지 표시·탭 전달', (tester) async {
      PeriodFolderMode? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PeriodFolderModeSheet(
              strings: const AppStrings('ko'),
              current: PeriodFolderMode.gps,
              folderName: '26.01.03-01.10',
              onPick: (m) => picked = m,
            ),
          ),
        ),
      );
      expect(find.text('이 기간 사진, 어떻게 폴더로 만들까요?'), findsOneWidget);
      expect(find.text('촬영날짜로 만들기'), findsOneWidget);
      expect(find.text('GPS 일치·추정으로 만들기'), findsOneWidget);
      expect(find.textContaining('26.01.03-01.10'), findsOneWidget);
      await tester.tap(find.text('촬영날짜로 만들기'));
      expect(picked, PeriodFolderMode.dateOnly);
      await tester.tap(find.text('GPS 일치·추정으로 만들기'));
      expect(picked, PeriodFolderMode.gps);
    });

    testWidgets('분류 진행 카드: 제목·진행률·취소 버튼', (tester) async {
      var cancelled = false;
      final progress = ValueNotifier<(int, int)>((30, 120));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ClassifyProgressCard(
              strings: const AppStrings('ko'),
              progress: progress,
              onCancel: () => cancelled = true,
            ),
          ),
        ),
      );
      expect(find.text('사진 분류 중이에요'), findsOneWidget);
      expect(find.text('30 / 120'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      await tester.tap(find.text('취소'));
      expect(cancelled, isTrue);
    });
  });
}
