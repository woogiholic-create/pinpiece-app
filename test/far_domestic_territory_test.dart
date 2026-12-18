// #33 먼 국내 여행 + 해외 영토 본국 동일 취급 (0.5.23, Park 결정).
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

PhotoItem gps(String name, double lat, double lng, DateTime taken) {
  final near = nearestCityCheck(lat, lng);
  final item = PhotoItem(
    path: '/tmp/$name',
    name: name,
    lat: lat,
    lng: lng,
    takenAt: taken,
    place: near.city,
    distanceKm: near.km,
  );
  item.borderNeedsReview = near.needsReview;
  item.borderFarFromCity = near.farFromCity;
  return item;
}

/// 거주지 일상 사진: 같은 도시에서 [days]일에 걸쳐 찍힌 사진들.
List<PhotoItem> homePhotos(
  String prefix,
  double lat,
  double lng,
  int days, {
  DateTime? start,
}) {
  final from = start ?? DateTime(2025, 1, 5, 12);
  return [
    for (var i = 0; i < days; i++)
      gps('$prefix$i.jpg', lat, lng, from.add(Duration(days: i * 20))),
  ];
}

void main() {
  setUp(() {
    homeCountry = kHomeCountry;
    farDomesticTripEnabled = true;
    tripEdgeRadiusKm = kTripEdgeRadiusKm;
    tripEdgeWindowHours = 24;
  });

  dateFolderTests();

  group('#33 먼 국내 여행 분류', () {
    test('뉴욕 거주: 호놀룰루 여행은 분류, 뉴욕 일상은 제외', () {
      homeCountry = '미국';
      final home = homePhotos('nyc', 40.7128, -74.0060, 10);
      final trip = [
        gps('hnl1.jpg', 21.3099, -157.8581, DateTime(2026, 1, 3, 10)),
        gps('hnl2.jpg', 21.3099, -157.8581, DateTime(2026, 1, 5, 10)),
      ];
      final items = [...home, ...trip];
      assignTrips(items);
      for (final p in trip) {
        expect(p.farDomesticTrip, isTrue, reason: p.name);
        expect(
          isVisiblePhoto(p, includeDomestic: false, dateOnly: false),
          isTrue,
        );
        expect(
          excludedReasonFor(p, inPeriod: true, includeDomestic: false),
          isNull,
        );
      }
      for (final p in home) {
        expect(p.farDomesticTrip, isFalse);
        expect(
          isVisiblePhoto(p, includeDomestic: false, dateOnly: false),
          isFalse,
        );
      }
    });

    test('도쿄 거주: 요코하마는 거리 미달로 제외, 오키나와는 분류', () {
      homeCountry = '일본';
      final home = homePhotos('tokyo', 35.6762, 139.6503, 10);
      final yokohama = gps(
        'yoko.jpg',
        35.4437,
        139.6380,
        DateTime(2026, 2, 1, 10),
      );
      final okinawa = gps(
        'oki.jpg',
        26.3344,
        127.8056,
        DateTime(2026, 2, 3, 10),
      );
      assignTrips([...home, yokohama, okinawa]);
      expect(yokohama.farDomesticTrip, isFalse);
      expect(
        excludedReasonFor(
          yokohama,
          inPeriod: true,
          includeDomestic: false,
        )?.code,
        ExcludedReasonCode.domestic,
      );
      expect(okinawa.farDomesticTrip, isTrue);
    });

    test('서울 거주: 제주·부산 여행 분류, 강릉 일상 이동은 제외', () {
      final home = homePhotos('seoul', 37.5665, 126.9780, 10);
      final jeju = gps('jeju.jpg', 33.4996, 126.5312, DateTime(2026, 3, 1));
      final busan = gps('busan.jpg', 35.1796, 129.0756, DateTime(2026, 3, 5));
      final gangneung = gps(
        'gang.jpg',
        37.7519,
        128.8761,
        DateTime(2026, 3, 9),
      );
      assignTrips([...home, jeju, busan, gangneung]);
      expect(jeju.farDomesticTrip, isTrue);
      expect(busan.farDomesticTrip, isTrue);
      expect(gangneung.farDomesticTrip, isFalse);
    });

    test('여행 앨범만 고른 경우: 제주 묶음은 분류, 제주 거주 일상은 제외', () {
      final trip = [
        for (var i = 0; i < 5; i++)
          gps('jeju$i.jpg', 33.4996, 126.5312, DateTime(2026, 3, 1 + i, 10)),
      ];
      assignTrips(trip);
      expect(trip.every((p) => p.farDomesticTrip), isTrue);

      // 제주에서 오래 찍힌 일상 사진은 거주지로 보고 제외한다.
      final resident = homePhotos('resident', 33.4996, 126.5312, 12);
      assignTrips(resident);
      expect(resident.any((p) => p.farDomesticTrip), isFalse);
    });

    test('설정 끄면 먼 국내 여행도 기존대로 제외', () {
      homeCountry = '미국';
      farDomesticTripEnabled = false;
      final home = homePhotos('nyc', 40.7128, -74.0060, 10);
      final trip = gps('hnl.jpg', 21.3099, -157.8581, DateTime(2026, 1, 3));
      assignTrips([...home, trip]);
      expect(trip.farDomesticTrip, isFalse);
    });

    test('먼 국내 여행의 출국 공항 사진도 여행에 붙는다', () {
      homeCountry = '일본';
      final home = homePhotos('tokyo', 35.6762, 139.6503, 10);
      // 하네다 공항 (도쿄) 출국 사진, 오키나와 첫 사진 5시간 전.
      final airport = gps(
        'hnd.jpg',
        35.5494,
        139.7798,
        DateTime(2026, 2, 3, 5),
      );
      final okinawa = gps(
        'oki.jpg',
        26.3344,
        127.8056,
        DateTime(2026, 2, 3, 10),
      );
      assignTrips([...home, airport, okinawa]);
      expect(okinawa.farDomesticTrip, isTrue);
      expect(airport.tripEdge, TripEdgeKind.departure);
      expect(airport.tripEdgePlace?.city, '오키나와');
    });
  });

  group('해외 영토는 본국과 같은 나라, 이름 표기는 영토 그대로', () {
    test('sovereignCountry 매핑', () {
      expect(sovereignCountry('괌'), '미국');
      expect(sovereignCountry('북마리아나제도'), '미국');
      expect(sovereignCountry('푸에르토리코'), '미국');
      expect(sovereignCountry('아루바'), '네덜란드');
      expect(sovereignCountry('버뮤다'), '영국');
      expect(sovereignCountry('홍콩'), '중국');
      expect(sovereignCountry('마카오'), '중국');
      expect(sovereignCountry('미국'), '미국');
      expect(sameSovereignCountry('괌', '미국'), isTrue);
      expect(sameSovereignCountry('괌', '일본'), isFalse);
    });

    test('거주국 미국: 괌·사이판·푸에르토리코는 국내 판정, 이름은 영토 표기', () {
      homeCountry = '미국';
      final guam = gps('guam.jpg', 13.4443, 144.7937, DateTime(2026, 1, 3));
      final saipan = gps('saipan.jpg', 15.1850, 145.7467, DateTime(2026, 1, 4));
      final sanJuan = gps(
        'sanjuan.jpg',
        18.4655,
        -66.1057,
        DateTime(2026, 1, 5),
      );
      expect(guam.place?.country, '괌');
      expect(saipan.place?.country, '북마리아나제도');
      expect(sanJuan.place?.country, '푸에르토리코');
      for (final p in [guam, saipan, sanJuan]) {
        expect(p.isDomestic, isTrue, reason: p.name);
      }
      // 폴더/표시 이름은 영토 이름 그대로.
      final fs = AppStrings('ko');
      expect(guam.countryOf('ko', fs), '괌');
      expect(sanJuan.countryOf('ko', fs), '푸에르토리코');
    });

    test('거주국 한국: 괌은 해외로 분류되고 이름은 괌', () {
      final guam = gps('guam.jpg', 13.4443, 144.7937, DateTime(2026, 1, 3));
      expect(guam.isDomestic, isFalse);
      expect(
        isVisiblePhoto(guam, includeDomestic: false, dateOnly: false),
        isTrue,
      );
      expect(guam.countryOf('ko', AppStrings('ko')), '괌');
    });

    test('뉴욕 거주 미국인 괌 여행: 국내지만 먼 여행으로 분류', () {
      homeCountry = '미국';
      final home = homePhotos('nyc', 40.7128, -74.0060, 10);
      final guam = gps('guam.jpg', 13.4443, 144.7937, DateTime(2026, 1, 3));
      assignTrips([...home, guam]);
      expect(guam.isDomestic, isTrue);
      expect(guam.farDomesticTrip, isTrue);
      expect(
        excludedReasonFor(guam, inPeriod: true, includeDomestic: false),
        isNull,
      );
    });

    test('괌 공항 사진은 거주국 미국 공항으로 판정', () {
      homeCountry = '미국';
      // 괌 국제공항 좌표.
      final airport = gps('gum.jpg', 13.4834, 144.7959, DateTime(2026, 1, 3));
      expect(isAirportPhoto(airport), isTrue);
    });
  });
}

void dateFolderTests() {
  group('#34 날짜 폴더 0 채움 정렬', () {
    test('여행 폴더 이름순 정렬 = 날짜순', () {
      final names = [
        dateRangeFolderName(DateTime(2026, 12, 1), DateTime(2026, 12, 5)),
        dateRangeFolderName(DateTime(2026, 2, 3), DateTime(2026, 2, 3)),
        dateRangeFolderName(DateTime(2026, 1, 3), DateTime(2026, 1, 10)),
        dateRangeFolderName(DateTime(2025, 12, 28), DateTime(2026, 1, 3)),
        dateRangeFolderName(DateTime(2026, 10, 26), DateTime(2026, 10, 29)),
      ]..sort();
      expect(names, [
        '25.12.28-26.01.03',
        '26.01.03-01.10',
        '26.02.03',
        '26.10.26-10.29',
        '26.12.01-12.05',
      ]);
    });

    test('여행 라벨·날짜 칩도 0 채움', () {
      homeCountry = '한국';
      final jan = gps('jan.jpg', 35.6762, 139.6503, DateTime(2026, 1, 3));
      final feb = gps('feb.jpg', 35.6762, 139.6503, DateTime(2026, 2, 3));
      final dec = gps('dec.jpg', 35.6762, 139.6503, DateTime(2026, 12, 3));
      assignTrips([dec, feb, jan]);
      expect(jan.tripLabel, '26.01');
      expect(jan.segmentDate, '26.01');
      expect(feb.segmentDate, '26.02');
      expect(dec.segmentDate, '26.12');
      final sorted = [dec.segmentDate!, feb.segmentDate!, jan.segmentDate!]
        ..sort();
      expect(sorted, ['26.01', '26.02', '26.12']);
    });
  });
}
