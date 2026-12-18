// 해외 사용자 점검 #27~#32 회귀 테스트 (0.5.22).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/cities.dart';
import 'package:travel_photo/flags.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/names.dart';
import 'package:travel_photo/strings.dart';

PhotoItem gps(
  String name,
  double lat,
  double lng,
  DateTime taken, {
  Duration? utcOffset,
}) {
  final near = nearestCityCheck(lat, lng);
  final item = PhotoItem(
    path: '/tmp/$name',
    name: name,
    lat: lat,
    lng: lng,
    takenAt: taken,
    utcOffset: utcOffset,
    place: near.city,
    distanceKm: near.km,
  );
  item.borderNeedsReview = near.needsReview;
  item.borderFarFromCity = near.farFromCity;
  if (near.secondKm - near.km <= kBorderAmbiguityKm) {
    item.borderOtherPlace = near.secondCity;
  }
  return item;
}

void main() {
  setUp(() {
    homeCountry = kHomeCountry;
    tripEdgeRadiusKm = kTripEdgeRadiusKm;
    tripEdgeWindowHours = 24;
  });

  group('#30 신규 사용자 언어', () {
    test('신규 사용자는 기기 언어, 지원 밖 언어는 영어', () {
      expect(
        resolveUiLang(
          saved: null,
          hasSettingsFile: false,
          deviceLanguageCode: 'en',
        ),
        'en',
      );
      expect(
        resolveUiLang(
          saved: null,
          hasSettingsFile: false,
          deviceLanguageCode: 'ja',
        ),
        'ja',
      );
      expect(
        resolveUiLang(
          saved: null,
          hasSettingsFile: false,
          deviceLanguageCode: 'fr',
        ),
        'en',
      );
      expect(
        resolveUiLang(
          saved: null,
          hasSettingsFile: false,
          deviceLanguageCode: 'ko',
        ),
        'ko',
      );
    });

    test('기존 사용자는 저장값이 없으면 한국어 유지, 저장값 우선', () {
      expect(
        resolveUiLang(
          saved: null,
          hasSettingsFile: true,
          deviceLanguageCode: 'en',
        ),
        'ko',
      );
      expect(
        resolveUiLang(
          saved: 'ja',
          hasSettingsFile: true,
          deviceLanguageCode: 'en',
        ),
        'ja',
      );
    });

    test('MaterialApp locale/delegate 연결 (소스 스캔)', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src, contains('GlobalMaterialLocalizations.delegate'));
      expect(src, contains('GlobalWidgetsLocalizations.delegate'));
      expect(src, contains('GlobalCupertinoLocalizations.delegate'));
      expect(src, contains('locale: Locale(uiLangNotifier.value)'));
    });
  });

  group('#29/#35 먼 도시 국내 사진은 자동 포함하지 않음', () {
    test('거주국 미국: 하와이 먼 도시는 빠지는 목록 확인 필요, 포함 버튼으로 대상', () async {
      homeCountry = '미국';
      final item = await photoItemFromBytes(
        const [],
        'hawaii.jpg',
        nativeLat: 19.9,
        nativeLng: -155.6,
        nativeDate: '2026:01:03 10:00:00',
      );
      expect(item.place?.country, '미국');
      expect(item.borderFarFromCity, isTrue);
      expect(item.borderNeedsReview, isTrue);
      // #35: 자동 포함하면 목록 도시 없는 거주자의 집 사진까지
      // 여행 폴더로 가고 무료 장수가 차감되므로, 빠지는 목록에
      // 확인 필요로 보여 주고 포함 버튼(manualPick)으로 넣는다.
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isFalse,
      );
      expect(
        excludedReasonFor(item, inPeriod: true, includeDomestic: false)?.code,
        ExcludedReasonCode.domesticFarCity,
      );
      item.manualPick = true; // "여행 사진으로 포함" 버튼
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isTrue,
      );
      expect(
        excludedReasonFor(item, inPeriod: true, includeDomestic: false),
        isNull,
      );
    });

    test('거주국 미국: 뉴욕 시내는 기존대로 국내 제외', () {
      homeCountry = '미국';
      final item = gps('nyc.jpg', 40.7128, -74.0060, DateTime(2026, 1, 3));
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

    test('거주국 한국: 서울은 기존대로 국내 제외', () {
      final item = gps('seoul.jpg', 37.5665, 126.978, DateTime(2026, 1, 3));
      expect(
        isVisiblePhoto(item, includeDomestic: false, dateOnly: false),
        isFalse,
      );
    });
  });

  group('#28 국경·섬 도시 보강', () {
    final fixtures = <(String, double, double, String, String)>[
      ('디트로이트', 42.3314, -83.0458, '미국', '디트로이트'),
      ('버펄로', 42.8864, -78.8784, '미국', '버펄로'),
      ('티후아나', 32.5149, -117.0382, '멕시코', '티후아나'),
      ('시우다드후아레스', 31.7386, -106.4869, '멕시코', '시우다드후아레스'),
      ('나소', 25.0443, -77.3504, '바하마', '나소'),
      ('푼타카나', 18.5820, -68.4055, '도미니카공화국', '푼타카나'),
      ('산후안', 18.4655, -66.1057, '푸에르토리코', '산후안'),
      ('이시가키', 24.3407, 124.1556, '일본', '이시가키'),
      ('미야코지마', 24.8055, 125.2811, '일본', '미야코지마'),
      ('쓰시마 히타카쓰', 34.6536, 129.4789, '일본', '쓰시마'),
      ('벌링턴', 44.4759, -73.2121, '미국', '벌링턴'),
      ('키웨스트', 24.5551, -81.7800, '미국', '키웨스트'),
      ('위니펙', 49.8951, -97.1384, '캐나다', '위니펙'),
      ('몬테고베이', 18.4762, -77.8939, '자메이카', '몬테고베이'),
      ('산호세', 9.9281, -84.0907, '코스타리카', '산호세'),
      ('파나마시티', 8.9824, -79.5199, '파나마', '파나마시티'),
      ('오라녜스타드', 12.5092, -70.0086, '아루바', '오라녜스타드'),
      ('해밀턴(버뮤다)', 32.2949, -64.7830, '버뮤다', '해밀턴'),
      ('요나구니', 24.4670, 123.0046, '일본', '요나구니'),
      ('카보산루카스', 22.8905, -109.9167, '멕시코', '카보산루카스'),
      ('블레인 WA', 48.9936, -122.7473, '미국', '벨링햄'),
      ('글레이셔 NP', 48.7596, -113.7870, '미국', '칼리스펠'),
    ];
    for (final (label, lat, lng, country, city) in fixtures) {
      test('$label → $country $city', () {
        final near = nearestCity(lat, lng);
        expect(near.city.country, country);
        expect(near.city.city, city);
      });
    }

    test('쓰시마 사진은 거주국 한국에서 국내가 아님', () {
      final item = gps('tsushima.jpg', 34.6536, 129.4789, DateTime(2026, 1, 3));
      expect(item.place?.country, '일본');
      expect(item.isDomestic, isFalse);
    });
  });

  group('#27 전 세계 공항 + UTC 비교', () {
    test('공항 목록: 미국·일본 최소 목록과 한국 공항 포함', () {
      final codes = kAirports.map((a) => a.code).toSet();
      for (final code in [
        'JFK',
        'EWR',
        'LGA',
        'LAX',
        'SFO',
        'SEA',
        'ORD',
        'DFW',
        'IAH',
        'ATL',
        'MIA',
        'BOS',
        'IAD',
        'DEN',
        'LAS',
        'HNL',
        'ANC',
        'DTW',
        'MSP',
        'PHX',
        'NRT',
        'HND',
        'KIX',
        'ITM',
        'NGO',
        'FUK',
        'CTS',
        'OKA',
        'SDJ',
        'HIJ',
        'KOJ',
        'ICN',
        'GMP',
        'PUS',
        'CJU',
      ]) {
        expect(codes, contains(code), reason: code);
      }
      expect(kAirports.length, greaterThanOrEqualTo(150));
    });

    test('OffsetTimeOriginal 파싱', () {
      expect(parseUtcOffset('+09:00'), const Duration(hours: 9));
      expect(parseUtcOffset('-08:00'), const Duration(hours: -8));
      expect(parseUtcOffset('+05:45'), const Duration(hours: 5, minutes: 45));
      expect(parseUtcOffset('09:00'), isNull);
      expect(parseUtcOffset('+15:00'), isNull);
      expect(parseUtcOffset(null), isNull);
    });

    test('LAX 출국 → 나리타: 벽시계 30시간이어도 UTC 13시간이라 포함', () {
      homeCountry = '미국';
      final lax = gps(
        'lax.jpg',
        33.9416,
        -118.4085,
        DateTime(2026, 12, 1, 10),
        utcOffset: const Duration(hours: -8),
      );
      final narita = gps(
        'nrt.jpg',
        35.7720,
        140.3929,
        DateTime(2026, 12, 2, 16),
        utcOffset: const Duration(hours: 9),
      );
      assignTrips([lax, narita]);
      expect(lax.tripEdge, TripEdgeKind.departure);
      expect(lax.tripEdgePlace?.country, '일본');
    });

    test('하네다 출국 → 호놀룰루: 벽시계로 뒤여도 UTC로 앞이라 포함', () {
      homeCountry = '일본';
      final haneda = gps(
        'hnd.jpg',
        35.5494,
        139.7798,
        DateTime(2026, 12, 1, 20),
        utcOffset: const Duration(hours: 9),
      );
      final honolulu = gps(
        'hnl.jpg',
        21.3099,
        -157.8581,
        DateTime(2026, 12, 1, 10),
        utcOffset: const Duration(hours: -10),
      );
      assignTrips([haneda, honolulu]);
      expect(haneda.tripEdge, TripEdgeKind.departure);
      expect(haneda.tripEdgePlace?.country, '미국');
    });

    test('귀국: 마지막 해외 사진 뒤 공항 사진 포함 (날짜선 반대 방향)', () {
      homeCountry = '일본';
      final honolulu = gps(
        'hnl.jpg',
        21.3099,
        -157.8581,
        DateTime(2026, 12, 10, 10),
        utcOffset: const Duration(hours: -10),
      );
      final haneda = gps(
        'hnd.jpg',
        35.5494,
        139.7798,
        DateTime(2026, 12, 11, 16, 30),
        utcOffset: const Duration(hours: 9),
      );
      assignTrips([honolulu, haneda]);
      expect(haneda.tripEdge, TripEdgeKind.arrival);
    });

    test('국내선 환승: DEN·LAX 공항 사진 모두 출국일 포함', () {
      homeCountry = '미국';
      final den = gps(
        'den.jpg',
        39.8561,
        -104.6737,
        DateTime(2026, 12, 1, 6),
        utcOffset: const Duration(hours: -7),
      );
      final lax = gps(
        'lax.jpg',
        33.9416,
        -118.4085,
        DateTime(2026, 12, 1, 9),
        utcOffset: const Duration(hours: -8),
      );
      final narita = gps(
        'nrt.jpg',
        35.7720,
        140.3929,
        DateTime(2026, 12, 2, 15),
        utcOffset: const Duration(hours: 9),
      );
      assignTrips([den, lax, narita]);
      expect(den.tripEdge, TripEdgeKind.departure);
      expect(lax.tripEdge, TripEdgeKind.departure);
    });

    test('해외 사진 없는 국내 여행에는 적용 안 함', () {
      homeCountry = '미국';
      final lax = gps(
        'lax.jpg',
        33.9416,
        -118.4085,
        DateTime(2026, 12, 1, 10),
        utcOffset: const Duration(hours: -8),
      );
      final jfk = gps(
        'jfk.jpg',
        40.6413,
        -73.7781,
        DateTime(2026, 12, 1, 18),
        utcOffset: const Duration(hours: -5),
      );
      assignTrips([lax, jfk]);
      expect(lax.tripEdge, isNull);
      expect(jfk.tripEdge, isNull);
    });

    test('오프셋이 없으면 공항·도시 시간대로 UTC 변환', () {
      homeCountry = '미국';
      final lax = gps('lax.jpg', 33.9416, -118.4085, DateTime(2026, 12, 1, 10));
      final narita = gps(
        'nrt.jpg',
        35.7720,
        140.3929,
        DateTime(2026, 12, 2, 16),
      );
      expect(photoUtcInstant(lax), DateTime.utc(2026, 12, 1, 18));
      expect(photoUtcInstant(narita), DateTime.utc(2026, 12, 2, 7));
      assignTrips([lax, narita]);
      expect(lax.tripEdge, TripEdgeKind.departure);
    });

    test('타일 출국일/귀국일 라벨 ko/en/ja', () {
      expect(const AppStrings('ko').departureDay, '출국일');
      expect(const AppStrings('en').departureDay, 'Departure day');
      expect(const AppStrings('ja').departureDay, '出国日');
      expect(const AppStrings('ko').returnDay, '귀국일');
      expect(const AppStrings('en').returnDay, 'Return day');
      expect(const AppStrings('ja').returnDay, '帰国日');
    });
  });

  group('#31 거주 국가 매핑·정렬·목록에 없음', () {
    test('데이터셋 나라 전체 ISO 매핑', () {
      expect(homeCountryForLocaleCode('MX'), '멕시코');
      expect(homeCountryForLocaleCode('CH'), '스위스');
      expect(homeCountryForLocaleCode('IN'), '인도');
      expect(homeCountryForLocaleCode('BR'), '브라질');
      expect(homeCountryForLocaleCode('NL'), '네덜란드');
      expect(homeCountryForLocaleCode('SA'), isNull);
      expect(homeCountryForLocaleCode(null), isNull);
    });

    test('신규 사용자 지역이 데이터에 없으면 빈 값(직접 선택)', () {
      expect(
        resolveHomeCountry(
          saved: null,
          hasSettingsFile: false,
          localeDefault: homeCountryForLocaleCode('SA'),
        ),
        '',
      );
      expect(
        resolveHomeCountry(
          saved: '',
          hasSettingsFile: true,
          localeDefault: '미국',
        ),
        '',
      );
    });

    test('목록에 없음이면 모든 나라가 해외', () {
      homeCountry = '';
      final seoul = gps('seoul.jpg', 37.5665, 126.978, DateTime(2026, 1, 3));
      expect(seoul.isDomestic, isFalse);
      expect(
        isVisiblePhoto(seoul, includeDomestic: false, dateOnly: false),
        isTrue,
      );
    });

    test('영어 목록은 알파벳순, 기기 지역 나라가 맨 위', () {
      final en = homeCountryOptionsFor('en');
      final names = en.map((c) => countryNameIn(c, 'en')).toList();
      final sorted = [...names]..sort();
      expect(names, sorted);
      expect(names.first, 'Argentina');
      final withDevice = homeCountryOptionsFor('en', deviceCountry: '미국');
      expect(withDevice.first, '미국');
      expect(withDevice.toSet().length, withDevice.length);
    });

    test('일본어 목록은 일본어 표기순', () {
      final ja = homeCountryOptionsFor('ja');
      final names = ja.map((c) => countryNameIn(c, 'ja')).toList();
      final sorted = [...names]..sort();
      expect(names, sorted);
    });
  });

  group('#32 문구·이름 완전성', () {
    test('모든 도시·나라에 영어/일본어 이름과 국기 코드가 있음', () {
      final hangul = RegExp(r'[가-힣]');
      for (final c in kCities) {
        expect(
          hangul.hasMatch(cityNameIn(c.city, 'en')),
          isFalse,
          reason: '${c.city} en',
        );
        expect(
          hangul.hasMatch(cityNameIn(c.city, 'ja')),
          isFalse,
          reason: '${c.city} ja',
        );
      }
      for (final country in kCities.map((c) => c.country).toSet()) {
        expect(
          hangul.hasMatch(countryNameIn(country, 'en')),
          isFalse,
          reason: '$country en',
        );
        expect(
          hangul.hasMatch(countryNameIn(country, 'ja')),
          isFalse,
          reason: '$country ja',
        );
        expect(kCountryIso[country], isNotNull, reason: '$country iso');
      }
    });

    test('AppStrings 모든 항목에 ko/en/ja가 있음 (소스 스캔)', () {
      final src = File('lib/strings.dart').readAsStringSync();
      int count(String lang) => RegExp("'$lang':").allMatches(src).length;
      expect(count('en'), count('ko'));
      expect(count('ja'), count('ko'));
    });

    test('제외 이유 영어/일본어 문구에 한글이 없음', () {
      final hangul = RegExp(r'[가-힣]');
      for (final code in ExcludedReasonCode.values) {
        final reason = ExcludedReason(
          code,
          inferredCity: const CityInfo('도쿄', '일본', 35.6762, 139.6503),
          lowConfidence: true,
        );
        expect(
          hangul.hasMatch(excludedReasonLabel(reason, const AppStrings('en'))),
          isFalse,
          reason: '$code en',
        );
        expect(
          hangul.hasMatch(excludedReasonLabel(reason, const AppStrings('ja'))),
          isFalse,
          reason: '$code ja',
        );
      }
    });

    test('추정 이유 영어/일본어 문구에 한글이 없음', () {
      final hangul = RegExp(r'[가-힣]');
      const tokyo = CityInfo('도쿄', '일본', 35.6762, 139.6503);
      const osaka = CityInfo('오사카', '일본', 34.6937, 135.5023);
      final reasons = [
        const RecommendReason(
          RecommendReasonKind.sameAlbumTrip,
          fromAlbum: true,
        ),
        const RecommendReason(
          RecommendReasonKind.timeNeighborsSameCity,
          city: tokyo,
          gap: Duration(hours: 3),
        ),
        const RecommendReason(
          RecommendReasonKind.timeMoving,
          fromCity: tokyo,
          toCity: osaka,
          chosenCity: osaka,
          gap: Duration(hours: 3),
          fromAlbum: true,
        ),
        const RecommendReason(
          RecommendReasonKind.timeNearest,
          city: tokyo,
          gap: Duration(days: 2),
        ),
        const RecommendReason(RecommendReasonKind.filenameCity, city: tokyo),
      ];
      for (final reason in reasons) {
        expect(
          hangul.hasMatch(recommendReasonLabel(reason, const AppStrings('en'))),
          isFalse,
          reason: '${reason.kind} en',
        );
        expect(
          hangul.hasMatch(recommendReasonLabel(reason, const AppStrings('ja'))),
          isFalse,
          reason: '${reason.kind} ja',
        );
      }
    });
  });
}
