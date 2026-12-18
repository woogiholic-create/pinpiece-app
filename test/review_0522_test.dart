// #35 V-1: 먼 도시 국내 사진 자동 포함 제거 + 도시 보강 +
// 거주지 GPS 중앙값 거리 (0.5.24, 미국·일본 출시 전 필수).
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/cities.dart';
import 'package:travel_photo/main.dart';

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

/// 같은 좌표에서 [days]일(20일 간격)에 걸쳐 찍힌 일상 사진.
List<PhotoItem> homePhotos(String prefix, double lat, double lng, int days) {
  final from = DateTime(2025, 1, 5, 12);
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

  group('#35 먼 도시 국내 사진은 빠지는 목록 확인 필요', () {
    test('거주국 미국: 캔자스시티 사진은 국내 제외(확인 필요 묶음)', () {
      homeCountry = '미국';
      // 도시 보강 뒤 캔자스시티 자체가 목록에 있어 먼 도시가 아니다.
      final item = gps('kc.jpg', 39.0997, -94.5786, DateTime(2026, 1, 3));
      expect(item.place?.city, '캔자스시티');
      expect(item.borderFarFromCity, isFalse);
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isFalse,
      );
      expect(
        excludedReasonFor(item, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.domestic,
      );
    });

    test('거주국 일본: 니가타 사진은 국내 제외', () {
      homeCountry = '일본';
      final item = gps('niigata.jpg', 37.9162, 139.0364, DateTime(2026, 1, 3));
      expect(item.place?.city, '니가타');
      expect(item.borderFarFromCity, isFalse);
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isFalse,
      );
      expect(
        excludedReasonFor(item, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.domestic,
      );
    });

    test('목록에 없는 먼 국내 사진: 자동 포함 안 함, 포함 버튼으로 대상', () {
      homeCountry = '미국';
      // 몬태나 시골(가장 가까운 도시 100km 초과로 남는 좌표).
      final item = gps('rural.jpg', 47.0, -110.0, DateTime(2026, 1, 3));
      expect(item.place?.country, '미국');
      expect(item.borderFarFromCity, isTrue);
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isFalse,
      );
      expect(
        excludedReasonFor(item, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.domesticFarCity,
      );
      item.manualPick = true; // 빠지는 목록의 "여행 사진으로 포함"
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isTrue,
      );
      expect(
        excludedReasonFor(item, inPeriod: true, includeDomestic: false),
        isNull,
      );
    });

    test('거주국 미국: 나소 사진은 해외(바하마)로 보임 (기존 동작 유지)', () {
      homeCountry = '미국';
      final item = gps('nassau.jpg', 25.0443, -77.3504, DateTime(2026, 1, 3));
      expect(item.place?.country, '바하마');
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isTrue,
      );
      expect(
        excludedReasonFor(item, inPeriod: true, includeDomestic: false),
        isNull,
      );
    });
  });

  group('#35 도시 보강', () {
    test('미국 인구 50만 이상 도시와 일본 현청 소재지가 목록에 있음', () {
      final names = kCities.map((c) => c.city).toSet();
      const us = [
        '필라델피아',
        '샌안토니오',
        '오스틴',
        '잭슨빌',
        '포트워스',
        '콜럼버스',
        '샬럿',
        '인디애나폴리스',
        '내슈빌',
        '오클라호마시티',
        '루이빌',
        '밀워키',
        '앨버커키',
        '투손',
        '메사',
        '새크라멘토',
        '캔자스시티',
        '콜로라도스프링스',
        '오마하',
        '롤리',
        '롱비치',
        '버지니아비치',
        '털사',
        '탬파',
        '알링턴',
        '뉴올리언스',
        '세인트루이스',
        '클리블랜드',
        '피츠버그',
        '신시내티',
        '멤피스',
        '리치먼드',
        '프레즈노',
        '리노',
        '보이시',
      ];
      const jpCapitals = [
        '모리오카',
        '아키타',
        '야마가타',
        '후쿠시마',
        '미토',
        '우쓰노미야',
        '마에바시',
        '사이타마',
        '지바',
        '니가타',
        '도야마',
        '후쿠이',
        '고후',
        '나가노',
        '기후',
        '시즈오카',
        '쓰',
        '오쓰',
        '와카야마',
        '돗토리',
        '마쓰에',
        '오카야마',
        '야마구치',
        '도쿠시마',
        '고치',
        '사가',
        '오이타',
        '미야자키',
      ];
      for (final n in [...us, ...jpCapitals]) {
        expect(names.contains(n), isTrue, reason: n);
      }
    });

    test('보강한 도시 좌표에서는 그 도시가 가장 가깝고 먼 도시가 아님', () {
      for (final c in kCities) {
        if (c.country != '미국' && c.country != '일본') continue;
        final near = nearestCityCheck(c.lat, c.lng);
        expect(near.farFromCity, isFalse, reason: c.city);
        expect(near.city.country, c.country, reason: c.city);
      }
    });
  });

  group('#35 거주지 GPS 중앙값 거리', () {
    test('캔자스시티 거주: 50km 나들이는 여행 아님, 호놀룰루는 여행', () {
      homeCountry = '미국';
      final home = homePhotos('kc', 39.0997, -94.5786, 40);
      // 집에서 북쪽 약 50km.
      final outing = gps('outing.jpg', 39.55, -94.5786, DateTime(2026, 2, 1));
      final honolulu = gps('hnl.jpg', 21.3099, -157.8581, DateTime(2026, 3, 1));
      final items = [...home, outing, honolulu];
      assignTrips(items);
      expect(outing.farDomesticTrip, isFalse);
      expect(honolulu.farDomesticTrip, isTrue);
      // 집 사진 자체도 여행으로 세지 않는다.
      expect(home.every((p) => !p.farDomesticTrip), isTrue);
    });

    test('목록에 없는 도시 거주: 집 라벨이 먼 도시여도 나들이는 여행 아님', () {
      homeCountry = '미국';
      // 몬태나 시골 거주(가장 가까운 목록 도시가 100km 초과).
      final home = homePhotos('rural', 47.0, -110.0, 40);
      final outing = gps('outing2.jpg', 47.45, -110.0, DateTime(2026, 2, 1));
      final items = [...home, outing];
      assignTrips(items);
      expect(outing.farDomesticTrip, isFalse);
      expect(home.every((p) => !p.farDomesticTrip), isTrue);
    });

    test('서울 거주: 부산 사진은 먼 국내 여행 (기존 동작 유지)', () {
      final home = homePhotos('seoul', 37.5665, 126.978, 10);
      final busan = gps('busan.jpg', 35.1796, 129.0756, DateTime(2026, 2, 1));
      final items = [...home, busan];
      assignTrips(items);
      expect(busan.farDomesticTrip, isTrue);
    });

    test('inferHomeBase: 집 좌표는 촬영 GPS 중앙값', () {
      homeCountry = '미국';
      final home = homePhotos('kc', 39.0997, -94.5786, 10);
      final base = inferHomeBase(home);
      expect(base, isNotNull);
      expect(base!.lat, closeTo(39.0997, 0.001));
      expect(base.lng, closeTo(-94.5786, 0.001));
    });
  });
}
