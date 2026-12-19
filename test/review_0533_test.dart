import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

/// 0.5.33 재검토 #45 D-1·D-2.
void main() {
  group('D-1 개발자 메뉴 릴리스 숨김', () {
    test('릴리스에서는 개발자 메뉴가 보이지 않는다', () {
      expect(devMenuVisible(releaseMode: true, devFlag: false), isFalse);
      expect(devMenuVisible(releaseMode: true, devFlag: true), isTrue);
      expect(devMenuVisible(releaseMode: false, devFlag: false), isTrue);
    });

    test('설정 화면 소스에 표시 조건이 걸려 있다', () {
      final src = File('lib/main.dart').readAsStringSync();
      // 개발자 메뉴 ExpansionTile은 kDevMenuEnabled 조건 안에 있다.
      expect(src, contains('if (kDevMenuEnabled)'));
      expect(src, contains("bool.fromEnvironment('PINPIECE_DEV')"));
      // 무료 카운터 수단은 릴리스에서 호출 자체가 막힌다.
      expect(
        src,
        contains(
          'Future<void> _devFixFreeCounter({required bool fullReset}) async {\n'
          '    if (!kDevMenuEnabled) return;',
        ),
      );
      // 로그 복사는 일반 메뉴로 옮겨졌고 마스킹을 거친다.
      expect(src, contains('sanitizeLogForSharing('));
      expect(src, isNot(contains('로그 복사 (전달용)')));
    });
  });

  group('D-1 로그 마스킹', () {
    test('파일 이름·경로·URI·좌표를 가린다', () {
      const raw =
          '정리 실패 IMG_1234.jpg: /storage/emulated/0/DCIM/IMG_1234.jpg\n'
          '삭제 예외 content://media/external/images/media/42: 오류\n'
          '위치 37.566500, 126.978000 표지 _표지.png 실패';
      final out = sanitizeLogForSharing(raw);
      expect(out, isNot(contains('IMG_1234')));
      expect(out, isNot(contains('/storage/')));
      expect(out, isNot(contains('content://')));
      expect(out, isNot(contains('37.566500')));
      expect(out, isNot(contains('_표지.png')));
      expect(out, contains('정리 실패'));
    });

    test('날짜와 장수는 그대로 남는다', () {
      const raw = '2026-12-19T17:00:00 사진 120장 불러옴';
      expect(sanitizeLogForSharing(raw), raw);
    });
  });

  group('D-2 개인정보처리방침 빈 URL', () {
    test('URL이 비어 있으면 설정 항목을 숨긴다', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src, contains('if (kPrivacyPolicyUrl.isNotEmpty)'));
      expect(src, isNot(contains('privacyPolicyComingSoon')));
    });
  });
}
