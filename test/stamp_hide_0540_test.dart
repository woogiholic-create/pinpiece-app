import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/cities.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

PhotoItem photo(String country, String city) => PhotoItem(
  path: '/tmp/$country.jpg',
  name: '$country.jpg',
  place: CityInfo(city, country, 0, 0),
);

void main() {
  test('지운 스탬프는 지도·스탬프 표시에서만 빠지고 원본 목록은 유지', () {
    final photos = [photo('미국', '워싱턴'), photo('스위스', '제네바')];
    final hidden = {'미국'};
    final visible = stampVisiblePhotos(photos, hidden);
    expect(visible.map(stampKeyOf), ['스위스']);
    // 원본(폴더 미리보기·정리 폴더 기준)은 그대로
    expect(photos.length, 2);
    // 다시 추가하면 복원
    hidden.remove('미국');
    expect(stampVisiblePhotos(photos, hidden).length, 2);
  });

  test('스탬프 키는 표시 언어와 무관한 나라명, 공항 합류 사진은 여행 나라', () {
    final p = photo('한국', '인천')
      ..tripEdgePlace = const CityInfo('워싱턴', '미국', 0, 0);
    expect(stampKeyOf(p), '미국');
  });

  test('hidden 상태는 settings.json에 저장되고 백업에서 제외됨', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains("'hiddenStamps': _hiddenStamps.toList()"));
    expect(main, contains("m['hiddenStamps']"));
    for (final f in [
      'android/app/src/main/res/xml/backup_rules.xml',
      'android/app/src/main/res/xml/data_extraction_rules.xml',
    ]) {
      expect(File(f).readAsStringSync(), contains('settings.json'));
    }
  });

  test('삭제 확인·폴더 유지 안내 문구 ko/en/ja', () {
    for (final lang in ['ko', 'en', 'ja']) {
      final s = AppStrings(lang);
      expect(s.stampDelete, isNotEmpty);
      expect(s.stampDeleteBody('X'), contains('X'));
      expect(s.stampManager, isNotEmpty);
      expect(s.stampRestoreAll, isNotEmpty);
    }
    expect(const AppStrings('ko').stampDeleteBody('미국'), contains('폴더'));
  });
}
