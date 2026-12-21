import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

void main() {
  test('재실행 시 이전 앨범 선택 개수를 복원하지 않는다', () {
    expect(initialAlbumSelectionForLaunch(['a', 'b']), isEmpty);
    expect(initialAlbumSelectionForLaunch(null), isEmpty);
  });

  test('기본 테마는 차콜(아이콘 색)이다', () {
    expect(kSkins.first.id, 'charcoal');
    expect(kSkins.first.accentDeep, const Color(0xFF111113));
  });
}
