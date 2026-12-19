import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/library.dart';

LibraryEntry entry(
  String uri,
  String country,
  String city, {
  int takenMs = 0,
  String source = 'mediastore',
}) => LibraryEntry(
  uri: uri,
  name: '$uri.jpg',
  country: country,
  city: city,
  lat: 0,
  lng: 0,
  takenMs: takenMs,
  isVideo: false,
  folderRel: 'Pictures/PinPiece/여행사진/$country',
  source: source,
);

void main() {
  group('누적 라이브러리 (지도에서 이전 정리 결과 유지)', () {
    test('스위스 정리 후 USA를 정리해도 둘 다 남는다', () {
      var library = mergeLibrary(const [], [
        entry('ch1', '스위스', '취리히', takenMs: 100),
        entry('ch2', '스위스', '인터라켄', takenMs: 200),
      ]);
      library = mergeLibrary(library, [
        entry('us1', '미국', '뉴욕', takenMs: 300),
      ]);
      expect(library.map((e) => e.country).toSet(), {'스위스', '미국'});
      expect(library.length, 3);
    });

    test('같은 나라 재방문·추가 정리는 중복 없이 합쳐진다', () {
      var library = mergeLibrary(const [], [
        entry('ch1', '스위스', '취리히', takenMs: 100),
      ]);
      // 같은 복사본 재기록 + 새 사진 추가
      library = mergeLibrary(library, [
        entry('ch1', '스위스', '취리히', takenMs: 100),
        entry('ch3', '스위스', '체르마트', takenMs: 500),
      ]);
      expect(library.length, 2);
      expect(library.map((e) => e.uri), ['ch1', 'ch3']);
    });

    test('저장·복원(JSON) 후에도 누적 결과가 유지된다 (앱 재시작)', () {
      final library = mergeLibrary(const [], [
        entry('ch1', '스위스', '취리히', takenMs: 100),
        entry('us1', '미국', '뉴욕', takenMs: 300),
      ]);
      final restored = library
          .map((e) => LibraryEntry.fromJson(e.toJson()))
          .whereType<LibraryEntry>()
          .toList();
      expect(restored.length, 2);
      expect(restored.map((e) => e.country).toSet(), {'스위스', '미국'});
    });

    test('되돌리기로 지운 복사본만 빠지고 다른 나라는 남는다', () {
      final library = mergeLibrary(const [], [
        entry('ch1', '스위스', '취리히'),
        entry('us1', '미국', '뉴욕'),
      ]);
      final after = removeFromLibrary(library, {'us1'});
      expect(after.map((e) => e.country), ['스위스']);
    });

    test('폴더 스캔 대조: 갤러리에서 지운 항목은 빠지고 새 항목은 들어온다', () {
      final existing = mergeLibrary(const [], [
        entry('ch1', '스위스', '취리히'),
        entry('ch2', '스위스', '인터라켄'),
        entry('saf1', '일본', '도쿄', source: 'saf'),
      ]);
      // 스캔에서 ch2가 사라졌고 us1이 새로 발견됨. SAF 항목은 건드리지 않음.
      final after = reconcileLibraryWithScan(
        existing,
        [entry('ch1', '스위스', '취리히'), entry('us1', '미국', '뉴욕')],
        source: 'mediastore',
      );
      expect(after.map((e) => e.uri).toSet(), {'ch1', 'us1', 'saf1'});
    });

    test('L-1: 스캔 병합은 기존 도시 3개를 폴더 대표 도시로 덮지 않는다', () {
      final existing = mergeLibrary(const [], [
        entry('ch1', '스위스', '취리히'),
        entry('ch2', '스위스', '제네바'),
        entry('ch3', '스위스', '루체른'),
      ]);
      // 스캔은 폴더 대표 사진 도시(취리히) 하나로 전부 만들어 온다.
      final scanned = [
        entry('ch1', '스위스', '취리히'),
        entry('ch2', '스위스', '취리히'),
        entry('ch3', '스위스', '취리히'),
      ];
      final after = reconcileLibraryWithScan(
        existing,
        scanned,
        source: 'mediastore',
      );
      expect(after.map((e) => e.city).toSet(), {'취리히', '제네바', '루체른'});
      // 부분 접근 경로(제거 없음)도 기존 항목 우선.
      final partial = mergeScannedLibrary(
        existing,
        scanned,
        source: 'mediastore',
        pruneMissing: false,
      );
      expect(partial.map((e) => e.city).toSet(), {'취리히', '제네바', '루체른'});
    });

    test('L-1: 스캔 새 파일만 추가되고 사라진 파일만 빠진다', () {
      final existing = mergeLibrary(const [], [
        entry('ch1', '스위스', '제네바'),
        entry('gone', '스위스', '루체른'),
      ]);
      final after = reconcileLibraryWithScan(
        existing,
        [entry('ch1', '스위스', '취리히'), entry('new1', '스위스', '취리히')],
        source: 'mediastore',
      );
      expect(after.map((e) => e.uri).toSet(), {'ch1', 'new1'});
      expect(after.firstWhere((e) => e.uri == 'ch1').city, '제네바');
      expect(after.firstWhere((e) => e.uri == 'new1').city, '취리히');
    });

    test('L-1: 날짜 폴더 두 나라는 재시작 스캔 후에도 유지된다', () {
      final existing = mergeLibrary(const [], [
        entry('d1', '스위스', '취리히'),
        entry('d2', '프랑스', '파리'),
      ]);
      // 스캔이 첫 사진 나라로 전부 만들어 와도 기존 두 나라가 남는다.
      final after = reconcileLibraryWithScan(
        existing,
        [entry('d1', '스위스', '취리히'), entry('d2', '스위스', '취리히')],
        source: 'mediastore',
      );
      expect(after.map((e) => e.country).toSet(), {'스위스', '프랑스'});
    });
  });
}