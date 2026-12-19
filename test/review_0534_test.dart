import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

/// 0.5.34 검토 #46 E-1·E-2.
void main() {
  group('E-1 릴리스에 남는 여행모드 저장값', () {
    test('릴리스 기준 저장값이 켜져 있어도 여행모드가 보이지 않는다', () {
      // 릴리스: kDevMenuEnabled=false.
      expect(
        travelModeVisible(devMenuEnabled: false, savedEnabled: true),
        isFalse,
      );
      expect(
        travelModeVisible(devMenuEnabled: false, savedEnabled: false),
        isFalse,
      );
      // 개발 빌드에서는 저장값 그대로.
      expect(
        travelModeVisible(devMenuEnabled: true, savedEnabled: true),
        isTrue,
      );
      expect(
        travelModeVisible(devMenuEnabled: true, savedEnabled: false),
        isFalse,
      );
    });

    test('읽을 때와 탭 표시 조건에 kDevMenuEnabled가 걸려 있다', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src, contains('devMenuEnabled: kDevMenuEnabled'));
      expect(src, contains('if (kDevMenuEnabled && _travelModeEnabled)'));
    });
  });

  group('E-2 개인정보처리방침 원문', () {
    test('docs/privacy-policy.md에 필수 내용이 있다', () {
      final doc = File('docs/privacy-policy.md').readAsStringSync();
      expect(doc, contains('메모·설정'));
      expect(doc, contains('휴대폰 백업에 포함되지 않습니다'));
      expect(doc, contains('정리 폴더 이름(나라·날짜'));
      expect(doc, contains('OpenFreeMap'));
      expect(doc, contains('IP 주소와 요청한 지도 영역'));
      expect(doc, contains('Block Store'));
      expect(doc, contains('Google Play'));
      // 영어 본문도 있다.
      expect(doc, contains('Privacy Policy'));
      expect(doc, contains('not included in your phone backup'));
    });
  });
}
