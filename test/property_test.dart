// 무작위(시드 고정) 속성 테스트.
// 무작위 사진 1,000장 조합을 여러 시드로 분류시켜 불변식을 검증한다:
// 어떤 파일도 사유 없이 사라지지 않고, 미리보기 수 = 실행 시도 수이며,
// 같은 입력은 같은 결과를 낸다.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/cities.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

const _fs = AppStrings('ko');

/// 시드로 결정되는 무작위 사진 목록. GPS 있음/없음, 국내/해외, 영상,
/// 날짜 없음, 앨범 소속, 직접 고름을 섞는다.
List<PhotoItem> generate(int seed, int count) {
  final rnd = Random(seed);
  final items = <PhotoItem>[];
  final base = DateTime(2025, 1, 1);
  for (var i = 0; i < count; i++) {
    final kind = rnd.nextInt(10);
    final isVideo = rnd.nextInt(8) == 0;
    final ext = isVideo ? 'mp4' : (rnd.nextInt(6) == 0 ? 'HEIC' : 'jpg');
    // 이름 패턴: 일반 / 카톡 에포크 / 도시명 포함 / 중복 이름
    final name = switch (rnd.nextInt(5)) {
      0 => '${1700000000000 + rnd.nextInt(200000000)}.jpg',
      1 => 'IMG_${1000 + rnd.nextInt(50)}.$ext', // 중복 잦음
      2 => '${kCities[rnd.nextInt(kCities.length)].city} 사진.$ext',
      _ => 'photo_${seed}_$i.$ext',
    };
    final takenAt = rnd.nextInt(10) == 0
        ? null
        : base.add(
            Duration(
              days: rnd.nextInt(700),
              hours: rnd.nextInt(24),
              minutes: rnd.nextInt(60),
            ),
          );
    final albumId = switch (rnd.nextInt(4)) {
      0 => 'album-a',
      1 => 'album-b',
      _ => null,
    };
    if (kind < 6) {
      // GPS 있는 사진: 실제 도시 근처 또는 무작위 좌표
      final city = kCities[rnd.nextInt(kCities.length)];
      final lat = city.lat + (rnd.nextDouble() - 0.5) * 0.4;
      final lng = city.lng + (rnd.nextDouble() - 0.5) * 0.4;
      final near = nearestCity(lat, lng);
      items.add(
        PhotoItem(
          path: '/tmp/$seed/$i/$name',
          name: name,
          lat: lat,
          lng: lng,
          takenAt: takenAt,
          place: near.city,
          distanceKm: near.km,
          isVideo: isVideo,
          albumId: albumId,
          manualPick: rnd.nextInt(10) == 0,
        ),
      );
    } else {
      items.add(
        PhotoItem(
          path: '/tmp/$seed/$i/$name',
          name: name,
          takenAt: takenAt,
          isVideo: isVideo,
          albumId: albumId,
          manualPick: rnd.nextInt(10) == 0,
        ),
      );
    }
  }
  return items;
}

/// 앱과 같은 파이프라인: 추정 계산 → 앨범/자동 추정 적용 → 여행 묶음.
void runPipeline(List<PhotoItem> items) {
  computeRecommendations(items);
  for (final p in items) {
    if (p.place == null && p.recommended != null) {
      p.place = p.recommended;
      p.inferredPlace = true;
      p.recommended = null;
    }
  }
  assignTrips(items);
}

String signature(List<PhotoItem> items) => items
    .map(
      (p) =>
          '${p.name}|${p.place?.country}/${p.place?.city}|'
          '${p.segmentDate}|${p.inferredPlace}|${p.recommended?.city}',
    )
    .join('\n');

void main() {
  for (final seed in [1, 7, 42, 2026, 99999]) {
    group('시드 $seed · 1,000장', () {
      test('어떤 파일도 사유 없이 사라지지 않음 (두 방식 × 국내 포함 여부)', () {
        final items = generate(seed, 1000);
        runPipeline(items);
        final periodStart = DateTime(2025, 6, 1);
        final periodEnd = DateTime(2026, 6, 30);
        for (final dateOnly in [false, true]) {
          for (final includeDomestic in [false, true]) {
            var targets = 0;
            var excluded = 0;
            for (final p in items) {
              final inPeriod = isInPeriod(p.takenAt, periodStart, periodEnd);
              final visible =
                  inPeriod &&
                  isVisiblePhoto(
                    p,
                    includeDomestic: includeDomestic,
                    dateOnly: dateOnly,
                  );
              final isTarget =
                  visible && isOrganizeTarget(p, dateOnly: dateOnly);
              final reason = excludedReasonFor(
                p,
                inPeriod: inPeriod,
                includeDomestic: includeDomestic,
                dateOnly: dateOnly,
              );
              if (isTarget) {
                targets++;
                expect(
                  reason,
                  isNull,
                  reason: '정리 대상인데 제외 사유 있음: ${p.name} $reason',
                );
              } else {
                excluded++;
                // 목록에서 숨겨진 국내 사진은 국내 사유가 있어야 한다
                expect(
                  reason,
                  isNotNull,
                  reason:
                      '사유 없이 빠짐: ${p.name} dateOnly=$dateOnly '
                      'includeDomestic=$includeDomestic place=${p.place?.city} '
                      'takenAt=${p.takenAt}',
                );
              }
            }
            expect(targets + excluded, items.length);
            expect(targets, greaterThan(0));
          }
        }
      });

      test('미리보기 폴더 합계 = 정리 대상 수, 조각은 안전함', () {
        final items = generate(seed, 1000);
        runPipeline(items);
        for (final dateOnly in [false, true]) {
          final targets = items
              .where((p) => isOrganizeTarget(p, dateOnly: dateOnly))
              .where(
                (p) => isVisiblePhoto(
                  p,
                  includeDomestic: false,
                  dateOnly: dateOnly,
                ),
              )
              .toList();
          final byFolder = <String, int>{};
          for (final p in targets) {
            final segs = destSegmentsFor(
              p,
              dateOnly: dateOnly,
              periodStart: DateTime(2025, 6, 1),
              periodEnd: DateTime(2026, 6, 30),
              nameParts: const [NamePart.date, NamePart.flag, NamePart.country],
              depth: DepthMode.countryCity,
              folderLang: 'ko',
              fs: _fs,
            );
            expect(segs, isNotEmpty);
            for (final s in segs) {
              expect(s, isNotEmpty);
              expect(s.contains('/'), isFalse, reason: '조각에 구분자: $s');
              expect(s.contains('\\'), isFalse);
              expect(s, isNot('..'));
            }
            byFolder.update(segs.join('/'), (v) => v + 1, ifAbsent: () => 1);
          }
          final previewTotal = byFolder.values.fold(0, (a, b) => a + b);
          expect(previewTotal, targets.length);
        }
      });

      test('결정성: 같은 입력 두 번 = 같은 결과, 순서 섞어도 파일별 결과 동일', () {
        final a = generate(seed, 1000);
        final b = generate(seed, 1000);
        runPipeline(a);
        runPipeline(b);
        expect(signature(a), signature(b));

        // 입력 순서를 뒤집어도 각 파일의 분류 결과는 같아야 한다
        final c = generate(seed, 1000).reversed.toList();
        runPipeline(c);
        String byPath(List<PhotoItem> l) {
          final rows =
              l
                  .map(
                    (p) =>
                        '${p.path}|${p.place?.country}/${p.place?.city}|'
                        '${p.segmentDate}',
                  )
                  .toList()
                ..sort();
          return rows.join('\n');
        }

        expect(byPath(a), byPath(c));
      });

      test('추정된 사진은 항상 사유와 신뢰도를 가짐', () {
        final items = generate(seed, 1000);
        computeRecommendations(items);
        for (final p in items) {
          if (p.recommended != null) {
            expect(p.recommendReason, isNotNull, reason: p.name);
            expect(p.inferenceConfidence, isNotNull, reason: p.name);
          }
          if (p.recommendedFromAlbum) {
            expect(p.albumId, isNotNull, reason: p.name);
          }
        }
      });
    });
  }

  test('대량 5,000장 분류가 합리적 시간 안에 끝남', () {
    final items = generate(123, 5000);
    final sw = Stopwatch()..start();
    runPipeline(items);
    sw.stop();
    // CI 머신 편차를 감안한 느슨한 상한 (회귀 감지용)
    expect(sw.elapsed, lessThan(const Duration(seconds: 20)));
  });
}
