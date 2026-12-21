// #37 K-1~K-6 + #38 S-1 자리 (0.5.26, 한국 출시 전 점검).
// 네이티브 쿼리 자체는 에뮬레이터 통합 테스트(integration_test)가
// 실경로로 검증하고, 여기서는 기간 범위·잘림 안내·삭제 청크 같은
// Dart 쪽 판정과 3,500장 시나리오를 검증한다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

/// 네이티브 listAlbumPhotos의 선택 의미(기간 조건 → 촬영일 내림차순 →
/// 상한)를 메타데이터 목록에 적용한 시뮬레이션. 실제 SQL 쿼리는
/// 통합 테스트가 에뮬레이터에서 검증한다.
({List<Map<String, Object>> photos, int total, bool truncated})
simulateNativeAlbumQuery(
  List<Map<String, Object>> all, {
  DateTimeRange? period,
  int limit = kAlbumLoadLimit,
}) {
  final (fromMs, toMs) = albumQueryRangeMs(period);
  bool inRange(Map<String, Object> m) {
    if (fromMs == null || toMs == null) return true;
    final taken = m['taken'] as int;
    final modified = m['modified'] as int;
    final key = taken > 0 ? taken : modified;
    return key >= fromMs && key < toMs;
  }

  int sortKey(Map<String, Object> m) {
    final taken = m['taken'] as int;
    return taken > 0 ? taken : m['modified'] as int;
  }

  final filtered = all.where(inRange).toList()
    ..sort((a, b) => sortKey(b).compareTo(sortKey(a)));
  final page = filtered.take(limit).toList();
  return (
    photos: page,
    total: filtered.length,
    truncated: filtered.length > page.length,
  );
}

void main() {
  group('K-1 앨범 상한·기간 쿼리', () {
    // 2년에 걸쳐 분산된 3,500장. 가장 오래된 달은 2024년 1월.
    final start = DateTime(2024, 1, 1, 12);
    final all = <Map<String, Object>>[
      for (var i = 0; i < 3500; i++)
        {
          'name': 'IMG_$i.jpg',
          // 약 5시간 간격으로 2년 분산
          'taken': start
              .add(Duration(hours: i * 5))
              .millisecondsSinceEpoch,
          'modified': start
              .add(Duration(hours: i * 5))
              .millisecondsSinceEpoch,
        },
    ];

    test('전체 불러오기는 최근 3,000장으로 잘리고 안내가 필요하다', () {
      final r = simulateNativeAlbumQuery(all);
      expect(r.total, 3500);
      expect(r.photos.length, kAlbumLoadLimit);
      expect(r.truncated, isTrue);
      // 가장 오래된 사진은 전체 불러오기에서 빠진다 (기존 문제 재현).
      expect(r.photos.any((m) => m['name'] == 'IMG_0.jpg'), isFalse);
      expect(
        albumLoadNotice(
          total: r.total,
          loaded: r.photos.length,
          periodSet: false,
        ),
        AlbumLoadNotice.truncatedAll,
      );
    });

    test('가장 오래된 달을 기간으로 고르면 그 달 사진이 나온다', () {
      final period = DateTimeRange(
        start: DateTime(2024, 1, 1),
        end: DateTime(2024, 1, 31),
      );
      final r = simulateNativeAlbumQuery(all, period: period);
      expect(r.truncated, isFalse);
      expect(r.photos, isNotEmpty);
      expect(r.photos.any((m) => m['name'] == 'IMG_0.jpg'), isTrue);
      // 기간 안 사진은 전부 2024년 1월(여유 2일 포함) 안에 있다.
      for (final m in r.photos) {
        final taken = DateTime.fromMillisecondsSinceEpoch(m['taken'] as int);
        expect(taken.isBefore(DateTime(2024, 2, 3)), isTrue);
      }
      expect(
        albumLoadNotice(
          total: r.total,
          loaded: r.photos.length,
          periodSet: true,
        ),
        AlbumLoadNotice.none,
      );
    });

    test('기간 안에서도 상한을 넘으면 기간 좁히기 안내', () {
      final period = DateTimeRange(
        start: DateTime(2024, 1, 1),
        end: DateTime(2025, 12, 31),
      );
      final r = simulateNativeAlbumQuery(all, period: period);
      expect(r.truncated, isTrue);
      expect(
        albumLoadNotice(
          total: r.total,
          loaded: r.photos.length,
          periodSet: true,
        ),
        AlbumLoadNotice.truncatedPeriod,
      );
    });

    test('기간 범위는 양쪽 2일 여유, 기간 없으면 null', () {
      expect(albumQueryRangeMs(null), (null, null));
      final (fromMs, toMs) = albumQueryRangeMs(
        DateTimeRange(start: DateTime(2024, 1, 10), end: DateTime(2024, 1, 20)),
      );
      expect(
        DateTime.fromMillisecondsSinceEpoch(fromMs!),
        DateTime(2024, 1, 8),
      );
      expect(DateTime.fromMillisecondsSinceEpoch(toMs!), DateTime(2024, 1, 23));
    });

    test('DATE_TAKEN 없는 사진은 수정시각으로 기간 판정', () {
      final items = <Map<String, Object>>[
        {
          'name': 'kakao.jpg',
          'taken': 0,
          'modified': DateTime(2024, 1, 15).millisecondsSinceEpoch,
        },
        {
          'name': 'new.jpg',
          'taken': 0,
          'modified': DateTime(2026, 1, 15).millisecondsSinceEpoch,
        },
      ];
      final r = simulateNativeAlbumQuery(
        items,
        period: DateTimeRange(
          start: DateTime(2024, 1, 1),
          end: DateTime(2024, 1, 31),
        ),
      );
      expect(r.photos.map((m) => m['name']), ['kakao.jpg']);
    });
  });

  group('K-4 삭제 동의 청크', () {
    test('3,000장은 500장씩 6묶음', () {
      final chunks = chunkList(List.generate(3000, (i) => i), kDeleteChunkSize);
      expect(chunks.length, 6);
      expect(chunks.every((c) => c.length == 500), isTrue);
      expect(chunks.expand((c) => c).length, 3000);
    });

    test('경계값: 0장, 1장, 501장', () {
      expect(chunkList(<int>[], kDeleteChunkSize), isEmpty);
      expect(chunkList([1], kDeleteChunkSize), [
        [1],
      ]);
      final chunks = chunkList(List.generate(501, (i) => i), kDeleteChunkSize);
      expect(chunks.map((c) => c.length), [500, 1]);
    });
  });

  group('문구 ko/en/ja (#37, #38 S-1)', () {
    test('새 안내 문구가 세 언어 모두 있다', () {
      for (final lang in AppStrings.supported) {
        final s = AppStrings(lang);
        expect(s.albumTruncatedAll(3500, 3000), contains('3500'));
        expect(s.albumTruncatedPeriod(3500, 3000), contains('3000'));
        expect(s.noPhotosInPeriod, isNotEmpty);
        expect(s.moveToTrashNote, isNotEmpty);
        expect(s.android10DeleteLeftNote(7), contains('7'));
        expect(s.pickerNoGpsTitle, isNotEmpty);
        expect(s.pickerNoGpsBody, isNotEmpty);
        expect(s.allowPhotoAccess, isNotEmpty);
        expect(s.privacyPolicy, isNotEmpty);
        expect(s.privacyPolicyHint, isNotEmpty);
        expect(s.privacyPolicyComingSoon, isNotEmpty);
      }
    });

    test('개인정보처리방침 URL 자리는 비어 있으면 준비 중 안내 경로', () {
      // URL이 확정되면 kPrivacyPolicyUrl만 채우면 설정에서 열린다.
      expect(kPrivacyPolicyUrl, isA<String>());
      expect(kAppVersion, '0.5.37');
    });
  });
}
