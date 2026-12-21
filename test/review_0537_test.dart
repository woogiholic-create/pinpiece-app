import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

void main() {
  test('재실행 시 이전 앨범 선택 개수를 복원하지 않는다', () {
    expect(initialAlbumSelectionForLaunch(['a', 'b']), isEmpty);
    expect(initialAlbumSelectionForLaunch(null), isEmpty);
  });

  test('기본 테마는 짙은 보라(아이콘 핀 색)이다', () {
    expect(kSkins.first.id, 'deepPurple');
    expect(kSkins.first.accent, const Color(0xFF6A4C82));
    expect(kSkins.first.accentDeep, const Color(0xFF4E3563));
    // 차콜은 설정에서 고를 수 있게 남아 있다
    expect(kSkins.any((s) => s.id == 'charcoal'), isTrue);
  });
}
