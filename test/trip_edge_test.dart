// 출국·귀국일 국내(공항) 사진 포함 + 정리 완료 버튼 판정 테스트 (0.5.21).
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/cities.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

PhotoItem gps(String name, double lat, double lng, DateTime taken) {
  final near = nearestCity(lat, lng);
  return PhotoItem(
    path: '/tmp/$name',
    name: name,
    lat: lat,
    lng: lng,
    takenAt: taken,
    place: near.city,
    distanceKm: near.km,
  );
}

// 인천공항 / 서울 / 도쿄 좌표.
PhotoItem incheon(String name, DateTime t) => gps(name, 37.4602, 126.4407, t);
PhotoItem seoul(String name, DateTime t) => gps(name, 37.5665, 126.978, t);
PhotoItem tokyo(String name, DateTime t) => gps(name, 35.6762, 139.6503, t);

void main() {
  setUp(() {
    homeCountry = kHomeCountry;
    tripEdgeRadiusKm = kTripEdgeRadiusKm;
    tripEdgeWindowHours = 24;
  });

  group('출국·귀국일 공항 사진 포함 (24시간 범위)', () {
    test('출국 12시간 전 공항 사진 포함, 여행 폴더로 정리', () {
      final airport = incheon('airport.jpg', DateTime(2026, 1, 3, 9));
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      final last = tokyo('tokyo2.jpg', DateTime(2026, 1, 5, 20));
      final items = [airport, first, last];
      assignTrips(items);
      expect(airport.tripEdge, TripEdgeKind.departure);
      expect(airport.tripEdgePlace?.country, '일본');
      expect(
        isVisiblePhoto(airport, includeDomestic: false, dateOnly: false),
        isTrue,
      );
      expect(
        excludedReasonFor(airport, inPeriod: true, includeDomestic: false),
        isNull,
      );
      // 목적지 폴더가 첫 해외 사진과 같다.
      List<String> segs(PhotoItem p) => destSegmentsFor(
        p,
        dateOnly: false,
        nameParts: const [NamePart.date, NamePart.flag, NamePart.country],
        depth: DepthMode.countryCity,
        folderLang: 'ko',
        fs: const AppStrings('ko'),
      );
      expect(segs(airport), segs(first));
    });

    test('귀국 후 14시간 공항 사진 포함', () {
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      final last = tokyo('tokyo2.jpg', DateTime(2026, 1, 5, 20));
      final airport = incheon('home.jpg', DateTime(2026, 1, 6, 10));
      assignTrips([first, last, airport]);
      expect(airport.tripEdge, TripEdgeKind.arrival);
      expect(airport.tripEdgePlace?.country, '일본');
      expect(
        isVisiblePhoto(airport, includeDomestic: false, dateOnly: false),
        isTrue,
      );
    });

    test('3일 전 일상 사진은 제외 유지', () {
      final daily = seoul('daily.jpg', DateTime(2025, 12, 31, 12));
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      assignTrips([daily, first]);
      expect(daily.tripEdge, isNull);
      expect(
        isVisiblePhoto(daily, includeDomestic: false, dateOnly: false),
        isFalse,
      );
      expect(
        excludedReasonFor(daily, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.domestic,
      );
    });

    test('경계: 정확히 24시간 전 포함, 24시간 초과 제외', () {
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      final exact = incheon('exact.jpg', DateTime(2026, 1, 2, 21));
      final over = incheon('over.jpg', DateTime(2026, 1, 2, 20, 59));
      assignTrips([exact, over, first]);
      expect(exact.tripEdge, TripEdgeKind.departure);
      expect(over.tripEdge, isNull);
    });

    test('귀국 30시간 후 국내 사진은 제외', () {
      final last = tokyo('tokyo2.jpg', DateTime(2026, 1, 5, 20));
      final daily = seoul('daily.jpg', DateTime(2026, 1, 7, 2));
      assignTrips([last, daily]);
      expect(daily.tripEdge, isNull);
    });

    test('여행 중간 국내 사진은 표시하지 않음', () {
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      final middle = seoul('middle.jpg', DateTime(2026, 1, 4, 12));
      final last = tokyo('tokyo2.jpg', DateTime(2026, 1, 5, 20));
      assignTrips([first, middle, last]);
      expect(middle.tripEdge, isNull);
    });

    test('해외 사진이 없으면 국내 사진은 그대로 제외', () {
      final a = incheon('a.jpg', DateTime(2026, 1, 3, 9));
      final b = seoul('b.jpg', DateTime(2026, 1, 3, 12));
      assignTrips([a, b]);
      expect(a.tripEdge, isNull);
      expect(b.tripEdge, isNull);
    });

    test('재계산 시 옛 표시가 지워짐', () {
      final airport = incheon('airport.jpg', DateTime(2026, 1, 3, 9));
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      assignTrips([airport, first]);
      expect(airport.tripEdge, TripEdgeKind.departure);
      // 해외 사진 없이 다시 계산하면 표시 해제.
      assignTrips([airport]);
      expect(airport.tripEdge, isNull);
      expect(airport.tripEdgePlace, isNull);
    });

    test('공항 밖 국내 사진은 시간 범위 안이어도 제외 유지 (집 사진 방지)', () {
      // 서울 집 사진: 출국 12시간 전이어도 공항 반경 밖이라 제외.
      final home = seoul('home.jpg', DateTime(2026, 1, 3, 9));
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      assignTrips([home, first]);
      expect(home.tripEdge, isNull);
      expect(
        isVisiblePhoto(home, includeDomestic: false, dateOnly: false),
        isFalse,
      );
    });

    test('공항 반경 경계: 4km 안 포함, 밖 제외', () {
      // 인천공항 중심(37.4602, 126.4407)에서 북쪽 약 3.9km / 4.1km.
      final inside = gps('in.jpg', 37.4952, 126.4407, DateTime(2026, 1, 3, 9));
      final outside = gps(
        'out.jpg',
        37.4972,
        126.4407,
        DateTime(2026, 1, 3, 9),
      );
      expect(nearestAirportKm(inside), lessThan(4));
      expect(nearestAirportKm(outside), greaterThan(4));
      expect(isAirportPhoto(inside), isTrue);
      expect(isAirportPhoto(outside), isFalse);
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      assignTrips([inside, outside, first]);
      expect(inside.tripEdge, TripEdgeKind.departure);
      expect(outside.tripEdge, isNull);
    });

    test('다른 공항(김포·제주) 사진도 포함', () {
      final gimpo = gps(
        'gimpo.jpg',
        37.5583,
        126.7906,
        DateTime(2026, 1, 3, 9),
      );
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      assignTrips([gimpo, first]);
      expect(gimpo.tripEdge, TripEdgeKind.departure);
      expect(kAirports.map((a) => a.code), contains('CJU'));
      expect(kAirports.length, greaterThanOrEqualTo(6));
    });

    test('설정값 변경: 반경·시간 범위를 줄이면 표시가 빠짐', () {
      final airport = gps('in.jpg', 37.4952, 126.4407, DateTime(2026, 1, 3, 9));
      final first = tokyo('tokyo1.jpg', DateTime(2026, 1, 3, 21));
      assignTrips([airport, first]);
      expect(airport.tripEdge, TripEdgeKind.departure);
      // 반경 1km로 줄이면 3.9km 지점은 공항 사진이 아니다.
      tripEdgeRadiusKm = 1;
      assignTrips([airport, first]);
      expect(airport.tripEdge, isNull);
      // 시간 범위 6시간으로 줄이면 12시간 전 사진은 빠진다.
      tripEdgeRadiusKm = kTripEdgeRadiusKm;
      tripEdgeWindowHours = 6;
      assignTrips([airport, first]);
      expect(airport.tripEdge, isNull);
    });

    test('미리보기 안내 문구 (ko/en/ja)', () {
      expect(
        const AppStrings('ko').tripEdgeIncludedNote(2, 1),
        contains('출국일 공항 사진 2장'),
      );
      expect(
        const AppStrings('ko').tripEdgeIncludedNote(2, 1),
        contains('귀국일 공항 사진 1장'),
      );
      expect(
        const AppStrings('en').tripEdgeIncludedNote(1, 0),
        contains('departure-day airport'),
      );
      expect(
        const AppStrings('ja').tripEdgeIncludedNote(0, 1),
        contains('帰国日の空港写真1枚'),
      );
    });
  });

  group('정리 완료 버튼 판정', () {
    PhotoItem photo(String name) => PhotoItem(
      path: '/tmp/$name',
      name: name,
      takenAt: DateTime(2026, 1, 3),
      place: const CityInfo('도쿄', '일본', 35.6762, 139.6503),
    );

    String keyOf(
      PhotoItem p, {
      String dest = '여행사진/26.1_일본',
      String mode = 'copy',
    }) => organizeTargetKey(
      p,
      destPath: dest,
      mode: mode,
      destChoice: 'appFolder',
    );

    test('전부 완료면 비활성 판정, 새 대상이 생기면 다시 활성', () {
      final a = photo('a.jpg');
      final b = photo('b.jpg');
      final completed = {keyOf(a), keyOf(b)};
      expect(allTargetsOrganized([keyOf(a), keyOf(b)], completed), isTrue);
      // 선택이 바뀌어 새 사진이 들어오면 다시 활성화.
      final c = photo('c.jpg');
      expect(
        allTargetsOrganized([keyOf(a), keyOf(b), keyOf(c)], completed),
        isFalse,
      );
      // 대상이 비면 완료로 보지 않음.
      expect(allTargetsOrganized([], completed), isFalse);
    });

    test('미리보기(폴더 구조·복사/이동)가 바뀌면 키가 달라짐', () {
      final a = photo('a.jpg');
      final completed = {keyOf(a)};
      expect(
        allTargetsOrganized([keyOf(a, dest: '여행사진/일본/도쿄')], completed),
        isFalse,
      );
      expect(allTargetsOrganized([keyOf(a, mode: 'move')], completed), isFalse);
    });
  });
}
