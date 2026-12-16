import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

PhotoItem gps(String name, double lat, double lng, DateTime taken,
    {bool isVideo = false}) {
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
  );
}

void main() {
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
      expect(dateFromFilename('IMG_20261127_101530.jpg'),
          DateTime(2026, 11, 27));
      expect(dateFromFilename('KakaoTalk_20261127_101530.jpg'),
          DateTime(2026, 11, 27));
      expect(dateFromFilename('2026-11-27 photo.jpg'), DateTime(2026, 11, 27));
      expect(dateFromFilename('photo.jpg'), isNull);
      expect(dateFromFilename('IMG_20261340.jpg'), isNull);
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

  group('정리 제외 사유', () {
    test('위치 없음/국내/기간 밖/정상', () {
      final noGps = PhotoItem(path: '/tmp/x.jpg', name: 'x.jpg');
      expect(
        excludedReason(noGps, inPeriod: true, includeDomestic: false),
        contains('위치 없음'),
      );
      final seoul = gps('seoul.jpg', 37.53, 126.93, DateTime(2026, 5, 10));
      expect(
        excludedReason(seoul, inPeriod: true, includeDomestic: false),
        contains('국내'),
      );
      expect(
        excludedReason(seoul, inPeriod: true, includeDomestic: true),
        isNull,
      );
      final overseas =
          gps('q.jpg', -45.03, 168.66, DateTime(2026, 11, 30));
      expect(
        excludedReason(overseas, inPeriod: false, includeDomestic: false),
        contains('기간 밖'),
      );
      expect(
        excludedReason(overseas, inPeriod: true, includeDomestic: false),
        isNull,
      );
      final overseasVideo = gps('v.mp4', -45.03, 168.66,
          DateTime(2026, 11, 30),
          isVideo: true);
      expect(
        excludedReason(overseasVideo,
            inPeriod: true, includeDomestic: false),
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
      expect(find.text('사진 목록'), findsWidgets);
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
}
