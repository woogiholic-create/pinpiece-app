// P0 안전 묶음 테스트 (0.5.17): 중복 건너뜀, 대체 저장 없음,
// 삭제 동의 거부 시 원본 보존, 무료 카운트 중복 차감 방지.
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/organize_tx.dart';

void main() {
  group('다시 정리 중복 방지 판정', () {
    test('같은 이름+같은 크기면 이미 정리됨', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001.jpg',
          size: 12345,
          existing: [('IMG_0001.jpg', 12345), ('IMG_0002.jpg', 999)],
        ),
        isTrue,
      );
    });

    test('같은 이름이어도 크기가 다르면 다른 파일 — 건너뛰지 않음', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001.jpg',
          size: 12345,
          existing: [('IMG_0001.jpg', 999)],
        ),
        isFalse,
      );
    });

    test('크기를 모르면 같은 파일로 단정하지 않음 (복사 쪽으로 기움)', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001.jpg',
          size: 0,
          existing: [('IMG_0001.jpg', 0)],
        ),
        isFalse,
      );
    });

    test('리네이밍된 복사본 (1)도 같은 파일로 알아봄', () {
      expect(
        isAlreadyInDest(
          name: 'IMG_0001 (1).jpg',
          size: 12345,
          existing: [('IMG_0001 (1).jpg', 12345)],
        ),
        isTrue,
      );
    });
  });

  group('배치: 건너뜀과 실패 분리, 대체 저장 없음', () {
    test('이미 정리된 파일은 skipped, 새로 복사한 것만 done', () async {
      final result = await runOrganizeBatch<int>(
        [1, 2, 3],
        copyOne: (i) async => i == 2, // 2번만 이미 있음
      );
      expect(result.done, [1, 3]);
      expect(result.skipped, [2]);
      expect(result.failures, isEmpty);
      expect(result.remaining, 0);
    });

    test('지정 폴더 복사 실패는 실패로 남고 다른 곳에 저장하지 않음', () async {
      // copyOne이 실패를 던지면 배치는 그 파일을 done/skipped 어디에도
      // 넣지 않는다 — 조용한 대체 저장이 끼어들 자리가 없다.
      final attempted = <int>[];
      final result = await runOrganizeBatch<int>(
        [1, 2, 3],
        copyOne: (i) async {
          attempted.add(i);
          if (i == 2) throw StateError('지정 폴더에 쓸 수 없어요');
          return false;
        },
      );
      expect(attempted, [1, 2, 3]); // 각 파일 한 번씩만 시도
      expect(result.done, [1, 3]);
      expect(result.skipped, isEmpty);
      expect(result.failures.map((f) => f.$1), [2]);
    });

    test('전부 이미 정리됨이면 done 0, skipped 전부 (재실행 시나리오)', () async {
      final result = await runOrganizeBatch<int>([
        1,
        2,
      ], copyOne: (i) async => true);
      expect(result.done, isEmpty);
      expect(result.skipped, [1, 2]);
    });
  });

  group('원본 삭제 허용 조건', () {
    test('복사 검증 끝난 이동만 삭제 가능', () {
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: true,
          alreadyExists: false,
        ),
        isTrue,
      );
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: false,
          alreadyExists: true,
        ),
        isTrue,
      );
    });

    test('복사 실패 시 원본 절대 삭제 금지', () {
      expect(
        shouldDeleteOriginal(
          moveMode: true,
          copyVerified: false,
          alreadyExists: false,
        ),
        isFalse,
      );
    });

    test('복사 모드에서는 검증돼도 원본 유지', () {
      expect(
        shouldDeleteOriginal(
          moveMode: false,
          copyVerified: true,
          alreadyExists: false,
        ),
        isFalse,
      );
    });
  });

  group('삭제 동의 거부 분류', () {
    test('전부 삭제됨', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 3, consentRefused: false),
        DeleteConsentOutcome.allDeleted,
      );
    });

    test('동의 거부 — 하나도 안 지워짐, 원본 그대로', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 0, consentRefused: true),
        DeleteConsentOutcome.refused,
      );
    });

    test('일부만 삭제됨', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 1, consentRefused: true),
        DeleteConsentOutcome.partial,
      );
    });

    test('거부 아닌데 하나도 못 지움', () {
      expect(
        classifyDeleteResult(requested: 3, deleted: 0, consentRefused: false),
        DeleteConsentOutcome.noneDeleted,
      );
    });
  });

  group('무료 카운트 중복 차감 방지', () {
    test('같은 사진 재실행 시 다시 세지 않음', () {
      final first = countNewOrganizedKeys({}, ['a', 'b', 'c']);
      expect(first.newlyCounted, 3);
      final second = countNewOrganizedKeys(first.keys, ['a', 'b', 'c']);
      expect(second.newlyCounted, 0);
      final third = countNewOrganizedKeys(second.keys, ['c', 'd']);
      expect(third.newlyCounted, 1);
    });

    test('한 배치 안에 같은 사진이 두 번 있어도 한 번만 셈', () {
      final r = countNewOrganizedKeys({}, ['a', 'a', 'b']);
      expect(r.newlyCounted, 2);
    });

    test('고유 키: MediaStore URI 우선, 없으면 이름+시각+크기', () {
      expect(
        organizedIdentityKey(uri: 'content://media/123', name: 'a.jpg'),
        'uri:content://media/123',
      );
      final t = DateTime(2026, 1, 3, 12);
      expect(
        organizedIdentityKey(uri: '', name: 'a.jpg', takenAt: t, size: 100),
        organizedIdentityKey(uri: '', name: 'a.jpg', takenAt: t, size: 100),
      );
      expect(
        organizedIdentityKey(uri: '', name: 'a.jpg', takenAt: t, size: 100),
        isNot(
          organizedIdentityKey(uri: '', name: 'a.jpg', takenAt: t, size: 200),
        ),
      );
    });
  });
}
