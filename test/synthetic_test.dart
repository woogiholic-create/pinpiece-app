// 합성 사진/메타데이터 테스트 세트.
// 실제 사진에서 나온 오류(GPS 없음, 카톡 파일명, 날짜 경계 등)를
// 일부러 만든 입력으로 재현해, 고칠 때마다 자동으로 다시 확인한다.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

PhotoItem gpsItem(
  String name,
  double lat,
  double lng,
  DateTime? taken, {
  bool isVideo = false,
  String? albumId,
  bool manualPick = false,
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
    manualPick: manualPick,
  );
}

PhotoItem noGpsItem(
  String name,
  DateTime? taken, {
  bool isVideo = false,
  String? albumId,
  bool manualPick = false,
}) => PhotoItem(
  path: '/tmp/$name',
  name: name,
  takenAt: taken,
  isVideo: isVideo,
  albumId: albumId,
  manualPick: manualPick,
);

/// EXIF(GPS + 촬영일시)가 들어간 최소 JPEG 바이트를 만든다.
List<int> exifJpeg({
  double latDeg = 35,
  double latMin = 40,
  double latSec = 48,
  String latRef = 'N',
  double lngDeg = 139,
  double lngMin = 41,
  double lngSec = 24,
  String lngRef = 'E',
  String dateTime = '2026:06:01 09:30:00',
}) {
  final tiff = BytesBuilder();
  void u16(int v) => tiff.add([v & 0xff, (v >> 8) & 0xff]);
  void u32(int v) =>
      tiff.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff]);
  // 레이아웃: 헤더 8 / IFD0(2개 항목) / ExifIFD(1개) / GPSIFD(4개) / 데이터
  const ifd0 = 8;
  const exifIfd = ifd0 + 2 + 2 * 12 + 4; // 38
  const gpsIfd = exifIfd + 2 + 12 + 4; // 56
  const dataStart = gpsIfd + 2 + 4 * 12 + 4; // 110
  const dateOff = dataStart; // 20바이트
  const latOff = dateOff + 20; // rational 3개 = 24바이트
  const lngOff = latOff + 24;
  tiff.add('II'.codeUnits);
  u16(42);
  u32(ifd0);
  // IFD0
  u16(2);
  u16(0x8769);
  u16(4);
  u32(1);
  u32(exifIfd); // ExifIFD 포인터
  u16(0x8825);
  u16(4);
  u32(1);
  u32(gpsIfd); // GPSIFD 포인터
  u32(0);
  // ExifIFD
  u16(1);
  u16(0x9003);
  u16(2);
  u32(20);
  u32(dateOff); // DateTimeOriginal
  u32(0);
  // GPSIFD
  u16(4);
  u16(0x0001);
  u16(2);
  u32(2);
  tiff.add([latRef.codeUnitAt(0), 0, 0, 0]);
  u16(0x0002);
  u16(5);
  u32(3);
  u32(latOff);
  u16(0x0003);
  u16(2);
  u32(2);
  tiff.add([lngRef.codeUnitAt(0), 0, 0, 0]);
  u16(0x0004);
  u16(5);
  u32(3);
  u32(lngOff);
  u32(0);
  // 데이터
  tiff.add('$dateTime\x00'.codeUnits);
  void rational(double v) {
    u32((v * 100).round());
    u32(100);
  }

  rational(latDeg);
  rational(latMin);
  rational(latSec);
  rational(lngDeg);
  rational(lngMin);
  rational(lngSec);
  final tiffBytes = tiff.toBytes();
  final app1Len = 2 + 6 + tiffBytes.length;
  return [
    0xff, 0xd8, // SOI
    0xff, 0xe1, (app1Len >> 8) & 0xff, app1Len & 0xff, // APP1
    ...'Exif\x00\x00'.codeUnits,
    ...tiffBytes,
    0xff, 0xd9, // EOI
  ];
}

void main() {
  group('합성 EXIF 바이트', () {
    test('GPS+촬영일시 있는 JPEG', () async {
      final p = await photoItemFromBytes(exifJpeg(), 'IMG_0001.jpg');
      expect(p.hasGps, isTrue);
      expect(p.lat!, closeTo(35.68, 0.01));
      expect(p.lng!, closeTo(139.69, 0.01));
      expect(p.place!.city, '도쿄');
      expect(p.takenAt, DateTime(2026, 6, 1, 9, 30));
    });

    test('남반구·서반구 부호 (시드니/뉴욕)', () async {
      final syd = await photoItemFromBytes(
        exifJpeg(
          latDeg: 33,
          latMin: 51,
          latSec: 36,
          latRef: 'S',
          lngDeg: 151,
          lngMin: 12,
          lngSec: 36,
        ),
        'syd.jpg',
      );
      expect(syd.lat!, closeTo(-33.86, 0.01));
      expect(syd.place!.country, '호주');
      final nyc = await photoItemFromBytes(
        exifJpeg(
          latDeg: 40,
          latMin: 42,
          latSec: 46,
          lngDeg: 74,
          lngMin: 0,
          lngSec: 22,
          lngRef: 'W',
        ),
        'nyc.jpg',
      );
      expect(nyc.lng!, closeTo(-74.0, 0.01));
      expect(nyc.place!.country, '미국');
    });

    test('빈 파일·깨진 파일·스크린샷 PNG는 죽지 않고 위치 없음', () async {
      for (final bytes in <List<int>>[
        [],
        [0x00],
        List.generate(2048, (i) => (i * 37) % 256),
        [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3],
        [0xff, 0xd8, 0xff, 0xe1, 0x00], // 잘린 JPEG
      ]) {
        final p = await photoItemFromBytes(bytes, 'Screenshot_20261217.png');
        expect(p.hasGps, isFalse);
        expect(p.place, isNull);
        expect(p.takenAt, DateTime(2026, 12, 17)); // 파일명 날짜 폴백
      }
    });

    test('HEIC: 네이티브 메타데이터가 있으면 사용, 없으면 파일명 날짜', () async {
      final withNative = await photoItemFromBytes(
        [],
        'IMG_1234.HEIC',
        nativeLat: 52.52,
        nativeLng: 13.405,
        nativeDate: '2026:10:26 07:02:10',
      );
      expect(withNative.place!.city, '베를린');
      expect(withNative.takenAt, DateTime(2026, 10, 26, 7, 2, 10));
      final bare = await photoItemFromBytes([], 'IMG_20261026_070210.HEIC');
      expect(bare.hasGps, isFalse);
      expect(bare.takenAt, DateTime(2026, 10, 26));
    });

    test('영상: GPS 있음/없음, EXIF 바이트를 읽지 않음', () async {
      final v = await photoItemFromBytes(
        exifJpeg(), // 영상 바이트에 EXIF가 있어도 무시해야 함
        'VID_20260601.mp4',
        isVideo: true,
        durationMs: 42000,
        nativeLat: 35.68,
        nativeLng: 139.69,
        nativeDate: '2026:06:01 10:00:00',
      );
      expect(v.isVideo, isTrue);
      expect(v.place!.city, '도쿄');
      final vNoGps = await photoItemFromBytes(
        [],
        'VID_20260601.mp4',
        isVideo: true,
        fallbackDate: DateTime(2026, 6, 1),
      );
      expect(vNoGps.hasGps, isFalse);
      expect(vNoGps.takenAt, DateTime(2026, 6, 1));
    });

    test('깨진 GPS 값은 위치 없음 (범위 밖·NaN·0,0·한쪽만)', () async {
      for (final (lat, lng) in <(double?, double?)>[
        (999, 127),
        (37, 999),
        (double.nan, 127),
        (37, double.infinity),
        (0, 0),
        (37.5, null),
        (null, 127),
        (-91, 0),
      ]) {
        final p = await photoItemFromBytes(
          [],
          'x.jpg',
          nativeLat: lat,
          nativeLng: lng,
        );
        expect(p.hasGps, isFalse, reason: 'lat=$lat lng=$lng');
        expect(p.place, isNull);
      }
      // 적도/본초자오선은 유효한 위치
      final equator = await photoItemFromBytes(
        [],
        'x.jpg',
        nativeLat: 0,
        nativeLng: 127,
      );
      expect(equator.hasGps, isTrue);
    });

    test('파일명 날짜와 EXIF가 다르면 EXIF 촬영일 우선 (#19)', () async {
      final p = await photoItemFromBytes(
        exifJpeg(dateTime: '2026:06:01 09:30:00'),
        'IMG_20260602_101010.jpg',
      );
      expect(p.takenAt, DateTime(2026, 6, 1, 9, 30));
    });

    test('EXIF가 없으면 파일명 날짜 폴백 (#19)', () async {
      final p = await photoItemFromBytes(
        const [],
        'IMG_20260602_101010.jpg',
      );
      expect(p.takenAt, DateTime(2026, 6, 2));
    });
  });

  group('EXIF 날짜 파싱 경계', () {
    test('정상/윤년/자정/연말', () {
      expect(
        parseExifDate('2024:02:29 23:59:59'),
        DateTime(2024, 2, 29, 23, 59, 59),
      );
      expect(parseExifDate('2026:01:01 00:00:00'), DateTime(2026, 1, 1));
      expect(
        parseExifDate('2026:12:31 23:59:59'),
        DateTime(2026, 12, 31, 23, 59, 59),
      );
    });
    test('불가능한 날짜는 null (롤오버 금지)', () {
      expect(parseExifDate('2026:02:29 10:00:00'), isNull); // 2026 평년
      expect(parseExifDate('2026:02:30 10:00:00'), isNull);
      expect(parseExifDate('2026:13:01 10:00:00'), isNull);
      expect(parseExifDate('2026:06:01 25:00:00'), isNull);
      expect(parseExifDate('0000:00:00 00:00:00'), isNull);
      expect(parseExifDate('1970:01:01 00:00:00'), isNull); // 시계 미설정
      expect(parseExifDate(null), isNull);
      expect(parseExifDate(''), isNull);
      expect(parseExifDate('2026:06:01'), isNull);
      expect(parseExifDate('garbage-string-here!'), isNull);
    });
  });

  group('파일명 날짜 경계', () {
    test('여러 앱 형식', () {
      expect(
        dateFromFilename('IMG_20261127_101530.jpg'),
        DateTime(2026, 11, 27),
      );
      expect(
        dateFromFilename('PXL_20261127_101530123.jpg'),
        DateTime(2026, 11, 27),
      );
      expect(
        dateFromFilename('Screenshot_2026-12-17-10-15-30.png'),
        DateTime(2026, 12, 17),
      );
      expect(
        dateFromFilename('IMG-20261217-WA0001.jpg'),
        DateTime(2026, 12, 17),
      );
      expect(
        dateFromFilename('signal-2026-12-17-101530.jpg'),
        DateTime(2026, 12, 17),
      );
      expect(dateFromFilename('20261127101530.jpg'), DateTime(2026, 11, 27));
      expect(
        dateFromFilename('KakaoTalk_20261127_101530.jpg'),
        DateTime(2026, 11, 27),
      );
    });
    test('에포크 ms/초, 접두사 유무', () {
      expect(
        dateFromFilename('1793017967079.jpg')!.toUtc(),
        DateTime.utc(2026, 10, 26, 12, 32, 47, 79),
      );
      expect(
        dateFromFilename('KakaoTalk_1793017967079.jpg')!.toUtc(),
        DateTime.utc(2026, 10, 26, 12, 32, 47, 79),
      );
      expect(
        dateFromFilename('1793017967.jpg')!.toUtc(),
        DateTime.utc(2026, 10, 26, 12, 32, 47),
      );
    });
    test('날짜로 오인하면 안 되는 파일명', () {
      expect(dateFromFilename('IMG_0001.jpg'), isNull);
      expect(dateFromFilename('01012345678.jpg'), isNull); // 전화번호식
      expect(dateFromFilename('12345678.jpg'), isNull);
      expect(dateFromFilename('IMG_20260229.jpg'), isNull); // 평년 2/29
      expect(dateFromFilename('IMG_20241301.jpg'), isNull); // 13월
      expect(dateFromFilename('photo.jpg'), isNull);
      expect(dateFromFilename(''), isNull);
      expect(dateFromFilename('0000000000001.jpg'), isNull); // 1970 에포크
    });
    test('윤년 2/29, 연말연시', () {
      expect(dateFromFilename('IMG_20240229.jpg'), DateTime(2024, 2, 29));
      expect(dateFromFilename('IMG_20251231.jpg'), DateTime(2025, 12, 31));
      expect(dateFromFilename('IMG_20260101.jpg'), DateTime(2026, 1, 1));
    });
  });

  group('기간 판정 경계', () {
    final start = DateTime(2026, 1, 3);
    final end = DateTime(2026, 1, 10);
    test('시작일 자정 포함, 전날 23:59 제외', () {
      expect(isInPeriod(DateTime(2026, 1, 3), start, end), isTrue);
      expect(isInPeriod(DateTime(2026, 1, 2, 23, 59, 59), start, end), isFalse);
    });
    test('종료일 늦은 밤 포함 (23:59:59.999), 다음 날 자정 제외', () {
      expect(
        isInPeriod(DateTime(2026, 1, 10, 23, 59, 59, 999), start, end),
        isTrue,
      );
      expect(isInPeriod(DateTime(2026, 1, 11), start, end), isFalse);
    });
    test('날짜 없음/같은 날 기간/해 바뀌는 기간', () {
      expect(isInPeriod(null, start, end), isFalse);
      expect(isInPeriod(DateTime(2026, 1, 3, 12), start, start), isTrue);
      expect(
        isInPeriod(
          DateTime(2026, 1, 1, 12),
          DateTime(2025, 12, 28),
          DateTime(2026, 1, 3),
        ),
        isTrue,
      );
    });
  });

  group('앨범 단위 추정 경계값', () {
    List<PhotoItem> album(
      int dominantCount,
      int otherCount, {
      int spanDays = 3,
    }) {
      final items = <PhotoItem>[];
      for (var i = 0; i < dominantCount; i++) {
        items.add(
          gpsItem(
            'b$i.jpg',
            52.52,
            13.405,
            DateTime(2026, 10, 26).add(Duration(days: i % (spanDays + 1))),
            albumId: 'a',
          ),
        );
      }
      for (var i = 0; i < otherCount; i++) {
        items.add(
          gpsItem(
            't$i.jpg',
            35.68,
            139.69,
            DateTime(2026, 10, 27),
            albumId: 'a',
          ),
        );
      }
      items.add(noGpsItem('x.jpg', null, albumId: 'a'));
      return items;
    }

    test('79%는 일괄 추정 안 함, 80%/81%는 함', () {
      final a79 = album(79, 21);
      computeRecommendations(a79);
      expect(a79.last.recommendedFromAlbum, isFalse);
      final a80 = album(80, 20);
      computeRecommendations(a80);
      expect(a80.last.recommendedFromAlbum, isTrue);
      expect(a80.last.recommended!.country, '독일');
      final a81 = album(81, 19);
      computeRecommendations(a81);
      expect(a81.last.recommendedFromAlbum, isTrue);
    });

    test('GPS 기간 정확히 90일은 추정, 90일 초과는 안 함', () {
      final ok = [
        gpsItem('1.jpg', 52.52, 13.405, DateTime(2026, 1, 1), albumId: 'a'),
        gpsItem('2.jpg', 52.52, 13.405, DateTime(2026, 4, 1), albumId: 'a'),
        noGpsItem('x.jpg', null, albumId: 'a'),
      ];
      computeRecommendations(ok);
      expect(ok.last.recommendedFromAlbum, isTrue);
      final over = [
        gpsItem('1.jpg', 52.52, 13.405, DateTime(2026, 1, 1), albumId: 'a'),
        gpsItem(
          '2.jpg',
          52.52,
          13.405,
          DateTime(2026, 4, 1, 0, 0, 1),
          albumId: 'a',
        ),
        noGpsItem('x.jpg', null, albumId: 'a'),
      ];
      computeRecommendations(over);
      expect(over.last.recommendedFromAlbum, isFalse);
    });

    test('국내+해외 혼합 앨범: 해외가 80% 미만이면 일괄 추정 안 함', () {
      final items = [
        gpsItem('s1.jpg', 37.56, 126.97, DateTime(2026, 10, 26), albumId: 'a'),
        gpsItem('s2.jpg', 37.56, 126.97, DateTime(2026, 10, 26), albumId: 'a'),
        gpsItem('b1.jpg', 52.52, 13.405, DateTime(2026, 10, 27), albumId: 'a'),
        gpsItem('b2.jpg', 52.52, 13.405, DateTime(2026, 10, 27), albumId: 'a'),
        noGpsItem('x.jpg', null, albumId: 'a'),
      ];
      computeRecommendations(items);
      expect(items.last.recommendedFromAlbum, isFalse);
    });

    test('앨범에 GPS가 하나도 없으면 추정 없음, 죽지 않음', () {
      final items = [
        noGpsItem('a.jpg', DateTime(2026, 1, 1), albumId: 'a'),
        noGpsItem('b.jpg', null, albumId: 'a'),
      ];
      computeRecommendations(items);
      expect(items.every((p) => p.recommended == null), isTrue);
    });

    test('재계산 시 옛 추정 잔류 없음', () {
      final tokyo = gpsItem('t.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9));
      final x = noGpsItem('x.jpg', DateTime(2026, 6, 1, 12));
      computeRecommendations([tokyo, x]);
      expect(x.recommended, isNotNull);
      computeRecommendations([x]);
      expect(x.recommended, isNull);
      expect(x.recommendedFromAlbum, isFalse);
      expect(x.inferenceConfidence, isNull);
    });
  });

  group('시간 추정 경계값', () {
    test('한쪽만: 정확히 72시간은 추정(낮음), 72시간 초과는 안 함', () {
      final base = gpsItem('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9));
      final at72 = noGpsItem('x.jpg', DateTime(2026, 6, 4, 9));
      final over72 = noGpsItem('y.jpg', DateTime(2026, 6, 4, 9, 0, 1));
      computeRecommendations([base, at72, over72]);
      expect(at72.recommended!.city, '도쿄');
      expect(at72.inferenceConfidence, InferenceConfidence.low);
      expect(over72.recommended, isNull);
    });

    test('신뢰도 경계: 12시간 높음, 48시간 보통, 그 이상 낮음', () {
      final base = gpsItem('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9));
      final h12 = noGpsItem('a1.jpg', DateTime(2026, 6, 1, 21));
      final h48 = noGpsItem('a2.jpg', DateTime(2026, 6, 3, 9));
      final h49 = noGpsItem('a3.jpg', DateTime(2026, 6, 3, 10));
      computeRecommendations([base, h12, h48, h49]);
      expect(h12.inferenceConfidence, InferenceConfidence.high);
      expect(h48.inferenceConfidence, InferenceConfidence.medium);
      expect(h49.inferenceConfidence, InferenceConfidence.low);
    });

    test('앞뒤 같은 도시: 가까운 쪽 정확히 7일은 추정, 초과는 안 함', () {
      final a = gpsItem('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9));
      final b = gpsItem('b.jpg', 35.68, 139.69, DateTime(2026, 6, 20, 9));
      final at7 = noGpsItem('x.jpg', DateTime(2026, 6, 8, 9)); // a와 7일
      final over7 = noGpsItem('y.jpg', DateTime(2026, 6, 12, 9)); // 양쪽 8일+
      computeRecommendations([a, b, at7, over7]);
      expect(at7.recommended!.city, '도쿄');
      expect(over7.recommended, isNull);
    });

    test('이동 중 거리 차이 정확히 1시간이면 추정 안 함, 1시간 초과면 가까운 쪽', () {
      final tokyo = gpsItem('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 0));
      final osaka = gpsItem('b.jpg', 34.69, 135.50, DateTime(2026, 6, 2, 0));
      // 도쿄와 11.5시간, 오사카와 12.5시간 → 차이 1시간
      final tie = noGpsItem('x.jpg', DateTime(2026, 6, 1, 11, 30));
      // 도쿄와 11시간, 오사카와 13시간 → 차이 2시간
      final near = noGpsItem('y.jpg', DateTime(2026, 6, 1, 11));
      computeRecommendations([tokyo, osaka, tie, near]);
      expect(tie.recommended, isNull);
      expect(near.recommended!.city, '도쿄');
    });

    test('GPS 사진과 같은 시각인 무GPS 사진은 그 도시', () {
      final a = gpsItem('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9));
      final x = noGpsItem('x.jpg', DateTime(2026, 6, 1, 9));
      computeRecommendations([a, x]);
      expect(x.recommended!.city, '도쿄');
      expect(x.inferenceConfidence, InferenceConfidence.high);
    });

    test('날짜 없는 무GPS 사진은 시간 추정 불가 (파일명 도시만)', () {
      final a = gpsItem('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9));
      final x = noGpsItem('x.jpg', null);
      final y = noGpsItem('오사카.jpg', null);
      computeRecommendations([a, x, y]);
      expect(x.recommended, isNull);
      expect(y.recommended!.city, '오사카');
    });
  });

  group('여행 묶음 경계', () {
    test('간격 정확히 21일은 같은 여행, 21일 초과는 다른 여행', () {
      final same = [
        gpsItem('1.jpg', 52.52, 13.405, DateTime(2026, 1, 1)),
        gpsItem('2.jpg', 52.52, 13.405, DateTime(2026, 1, 22)),
      ];
      assignTrips(same);
      expect(same[0].segmentDate, same[1].segmentDate);
      final diff = [
        gpsItem('1.jpg', 52.52, 13.405, DateTime(2026, 1, 1)),
        gpsItem('2.jpg', 52.52, 13.405, DateTime(2026, 1, 22, 0, 0, 1)),
      ];
      assignTrips(diff);
      expect(diff[0].segmentDate, isNot(diff[1].segmentDate));
    });

    test('이어진 다국가 여행은 나라별 구간, 재방문은 날짜로 구분', () {
      final items = [
        gpsItem('a.jpg', 46.62, 8.04, DateTime(2026, 2, 25)), // 스위스
        gpsItem('b.jpg', 36.46, 25.37, DateTime(2026, 3, 2)), // 그리스
        gpsItem('c.jpg', 46.62, 8.04, DateTime(2026, 9, 10)), // 스위스 재방문
      ];
      assignTrips(items);
      expect(items[0].segmentDate, isNot(items[2].segmentDate));
      expect(items[1].segmentDate, isNotNull);
    });

    test('날짜 없는 GPS 사진·추정 사진도 구간을 따라감, 빈 목록 안전', () {
      assignTrips([]);
      final items = [
        gpsItem('a.jpg', 52.52, 13.405, DateTime(2026, 10, 26)),
        gpsItem('b.jpg', 52.52, 13.405, null),
      ];
      assignTrips(items);
      expect(items[1].segmentDate, items[0].segmentDate);
    });

    test('같은 시각 사진 순서가 달라도 결과 동일 (결정성)', () {
      List<PhotoItem> build(bool reversed) {
        final items = [
          gpsItem('a.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)),
          gpsItem('b.jpg', 34.69, 135.50, DateTime(2026, 6, 1, 9)),
          gpsItem('c.jpg', 35.68, 139.69, DateTime(2026, 6, 1, 9)),
        ];
        return reversed ? items.reversed.toList() : items;
      }

      final r1 = build(false);
      final r2 = build(true);
      assignTrips(r1);
      assignTrips(r2);
      String sig(List<PhotoItem> l) =>
          (l.map((p) => '${p.name}:${p.segmentDate}').toList()..sort()).join(
            ',',
          );
      expect(sig(r1), sig(r2));
    });
  });

  group('제외 사유·정리 대상 일관성', () {
    test('날짜 방식: 날짜 없는 사진은 사유 있게 제외', () {
      final p = noGpsItem('a.jpg', null);
      expect(isOrganizeTarget(p, dateOnly: true), isFalse);
      expect(
        excludedReason(
          p,
          inPeriod: true,
          includeDomestic: false,
          dateOnly: true,
        ),
        contains('촬영날짜 없음'),
      );
    });

    test('샘플(파일 없음)은 두 방식 모두 사유 있게 제외', () {
      final sample = PhotoItem(
        path: '',
        name: 's.jpg',
        takenAt: DateTime(2026, 1, 5),
      );
      expect(isOrganizeTarget(sample, dateOnly: true), isFalse);
      expect(isOrganizeTarget(sample, dateOnly: false), isFalse);
      expect(
        excludedReason(
          sample,
          inPeriod: true,
          includeDomestic: true,
          dateOnly: true,
        ),
        isNotNull,
      );
    });

    test('국내 직접 고른 사진은 정리 대상, 자동 수집 국내는 제외', () {
      final manual = gpsItem(
        'm.jpg',
        37.56,
        126.97,
        DateTime(2026, 5, 1),
        manualPick: true,
      );
      final auto = gpsItem('a.jpg', 37.56, 126.97, DateTime(2026, 5, 1));
      expect(
        excludedReason(manual, inPeriod: true, includeDomestic: false),
        isNull,
      );
      expect(
        isVisiblePhoto(manual, includeDomestic: false, dateOnly: false),
        isTrue,
      );
      expect(
        isVisiblePhoto(auto, includeDomestic: false, dateOnly: false),
        isFalse,
      );
      expect(
        isVisiblePhoto(auto, includeDomestic: true, dateOnly: false),
        isTrue,
      );
      expect(
        isVisiblePhoto(auto, includeDomestic: false, dateOnly: true),
        isTrue,
      );
    });

    test('중복 파일(같은 이름·같은 사진)도 각각 대상/제외가 정해짐', () {
      final items = [
        gpsItem('IMG_0001.jpg', 52.52, 13.405, DateTime(2026, 10, 26)),
        gpsItem('IMG_0001.jpg', 52.52, 13.405, DateTime(2026, 10, 26)),
      ];
      expect(items.every((p) => isOrganizeTarget(p, dateOnly: false)), isTrue);
    });
  });

  group('폴더명 정제·충돌', () {
    test('경로 탈출·구분자·예약 문자 차단', () {
      expect(sanitizeFolderSegment('../../etc'), isNot(contains('/')));
      expect(sanitizeFolderSegment('..'), '폴더');
      expect(
        sanitizeFolderSegment('a/b\\c:d*e?f"g<h>i|j'),
        'a_b_c_d_e_f_g_h_i_j',
      );
      expect(sanitizeFolderSegment(''), '폴더');
      expect(sanitizeFolderSegment('   '), '폴더');
      expect(sanitizeFolderSegment('.hidden.'), 'hidden');
      expect(sanitizeFolderSegment('베를린 여행'), '베를린 여행');
    });

    test('긴 이름은 80자에서 자름 (이모지 깨짐 없음)', () {
      final long = '가' * 200;
      expect(sanitizeFolderSegment(long).runes.length, 80);
      final emoji = '🇩🇪' * 100;
      expect(sanitizeFolderSegment(emoji).runes.length, lessThanOrEqualTo(80));
    });

    test('같은 이름 충돌 시 (1), (2)…', () {
      final existing = {'IMG_0001.jpg', 'IMG_0001 (1).jpg'};
      expect(
        uniqueFileName('IMG_0001.jpg', existing.contains),
        'IMG_0001 (2).jpg',
      );
      expect(uniqueFileName('new.jpg', existing.contains), 'new.jpg');
      expect(uniqueFileName('noext', {'noext'}.contains), 'noext (1)');
      // 숨김 파일명은 정제돼 'hidden'이 되고 충돌 시 비켜 간다
      expect(uniqueFileName('.hidden', {'hidden'}.contains), 'hidden (1)');
      expect(uniqueFileName('a/b.jpg', (_) => false), 'a_b.jpg');
    });

    test('목적지 조각: 특수문자 여행 폴더명도 한 조각으로 정제', () {
      final p = gpsItem('a.jpg', 52.52, 13.405, DateTime(2026, 10, 26));
      final segs = destSegmentsFor(
        p,
        dateOnly: false,
        inTravelPeriod: true,
        travelFolderName: '../../내 여행/베를린',
        nameParts: const [NamePart.date, NamePart.country],
        depth: DepthMode.countryOnly,
        folderLang: 'ko',
        fs: const AppStrings('ko'),
      );
      expect(segs.length, 2);
      expect(segs.every((s) => !s.contains('/') && s != '..'), isTrue);
    });

    test('목적지 조각: 날짜 방식/GPS 방식/도시 깊이', () {
      final p = gpsItem('a.jpg', 52.52, 13.405, DateTime(2026, 10, 26))
        ..segmentDate = '26.10';
      const fs = AppStrings('ko');
      expect(
        destSegmentsFor(
          p,
          dateOnly: true,
          periodStart: DateTime(2026, 10, 26),
          periodEnd: DateTime(2026, 10, 29),
          nameParts: const [NamePart.date, NamePart.country],
          depth: DepthMode.countryOnly,
          folderLang: 'ko',
          fs: fs,
        ),
        ['여행사진', '26.10.26-10.29'],
      );
      final gpsSegs = destSegmentsFor(
        p,
        dateOnly: false,
        nameParts: const [NamePart.date, NamePart.country],
        depth: DepthMode.countryCity,
        folderLang: 'ko',
        fs: fs,
      );
      expect(gpsSegs, ['여행사진', '26.10_독일', '베를린']);
      final noPlace = noGpsItem('x.jpg', DateTime(2026, 1, 1));
      final segs = destSegmentsFor(
        noPlace,
        dateOnly: false,
        nameParts: const [NamePart.date, NamePart.flag, NamePart.country],
        depth: DepthMode.countryOnly,
        folderLang: 'ko',
        fs: fs,
      );
      expect(segs.every((s) => s.isNotEmpty), isTrue);
    });
  });

  group('가장 가까운 도시 극단 좌표', () {
    test('극점·날짜변경선·바다 한가운데도 유한한 결과', () {
      for (final (lat, lng) in [
        (90.0, 0.0),
        (-90.0, 0.0),
        (0.0, 180.0),
        (0.0, -180.0),
        (0.0, -150.0), // 태평양 한가운데
        (37.56, 126.97),
      ]) {
        final near = nearestCity(lat, lng);
        expect(near.km.isFinite, isTrue, reason: '$lat,$lng');
        expect(near.km, greaterThanOrEqualTo(0));
      }
      expect(nearestCity(37.56, 126.97).city.city, '서울');
    });
  });

  group('영상 판별·길이 경계', () {
    test('확장자 경계', () {
      expect(isVideoName('a.MP4'), isTrue);
      expect(isVideoName('a.mp4.backup'), isFalse);
      expect(isVideoName('mp4'), isFalse);
      expect(isVideoName('a.3gp'), isTrue);
      expect(isVideoName(''), isFalse);
    });
    test('길이 경계', () {
      expect(durationLabel(499), '0:00');
      expect(durationLabel(59999), '1:00');
      expect(durationLabel(3599500), '1:00:00');
      expect(durationLabel(-1000), '');
    });
  });
}
