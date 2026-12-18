import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/billing.dart';
import 'package:travel_photo/organize_tx.dart';

void main() {
  group('무료 한도 게이트 (2,000장)', () {
    test('한도 안이면 허용', () {
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 0,
          newUniqueCount: 500,
        ),
        OrganizeGate.allowed,
      );
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 1999,
          newUniqueCount: 1,
        ),
        OrganizeGate.allowed,
      );
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 1500,
          newUniqueCount: 500,
        ),
        OrganizeGate.allowed,
      );
    });

    test('여행 중간에서 자르지 않기: 남은 장수가 있으면 넘겨도 끝까지 허용', () {
      // 1,999장 사용, 새 여행 300장 → 이번 실행은 허용
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 1999,
          newUniqueCount: 300,
        ),
        OrganizeGate.allowedOverLimit,
      );
      // 첫 실행이 2,500장이어도 허용 (한 번의 여행을 자르지 않음)
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 0,
          newUniqueCount: 2500,
        ),
        OrganizeGate.allowedOverLimit,
      );
    });

    test('상한 초과 대량 실행은 실행 전에 차단 (남은 1장 + 2만 장)', () {
      // 남은 1장으로 20,000장 무료 정리 시도 → 차단
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 1999,
          newUniqueCount: 20000,
        ),
        OrganizeGate.blockedPaywall,
      );
      // 남은 1 + 500 = 501장까지는 여행을 자르지 않고 허용
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 1999,
          newUniqueCount: 501,
        ),
        OrganizeGate.allowedOverLimit,
      );
      // 502장부터는 차단
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 1999,
          newUniqueCount: 502,
        ),
        OrganizeGate.blockedPaywall,
      );
      // 첫 실행도 상한은 2,000 + 500 = 2,500장까지
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 0,
          newUniqueCount: 2501,
        ),
        OrganizeGate.blockedPaywall,
      );
      // 이용권 보유 시 상한 없음
      expect(
        decideOrganizeGate(
          lifetimeOwned: true,
          organizedCount: 1999,
          newUniqueCount: 20000,
        ),
        OrganizeGate.allowed,
      );
    });

    test('남은 장수 0이면 다음 실행부터 차단', () {
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 2000,
          newUniqueCount: 1,
        ),
        OrganizeGate.blockedPaywall,
      );
      // 한도를 넘겨 쓴 뒤(2,299장)도 차단
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 2299,
          newUniqueCount: 10,
        ),
        OrganizeGate.blockedPaywall,
      );
    });

    test('이미 정리한 사진만 재실행하면 차감 없이 허용', () {
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: 2000,
          newUniqueCount: 0,
        ),
        OrganizeGate.allowed,
      );
    });

    test('이용권 보유 시 무제한', () {
      expect(
        decideOrganizeGate(
          lifetimeOwned: true,
          organizedCount: 99999,
          newUniqueCount: 99999,
        ),
        OrganizeGate.allowed,
      );
    });

    test('남은 장수 계산은 음수가 되지 않음', () {
      expect(freeRemainingCount(0), 2000);
      expect(freeRemainingCount(1999), 1);
      expect(freeRemainingCount(2000), 0);
      expect(freeRemainingCount(2500), 0);
    });

    test('재실행 미차감: 같은 키는 새로 세지 않음', () {
      final first = countNewOrganizedKeys({}, ['a', 'b', 'c']);
      expect(first.newlyCounted, 3);
      final second = countNewOrganizedKeys(first.keys, ['a', 'b', 'c']);
      expect(second.newlyCounted, 0);
      final third = countNewOrganizedKeys(second.keys, ['c', 'd']);
      expect(third.newlyCounted, 1);
    });
  });

  group('이용권 상태 전이', () {
    test('구매/복원 확인 시 보유', () {
      expect(
        applyEntitlementEvent(
          EntitlementPhase.unknown,
          EntitlementEvent.purchased,
        ),
        EntitlementPhase.owned,
      );
      expect(
        applyEntitlementEvent(
          EntitlementPhase.notOwned,
          EntitlementEvent.restoredOwned,
        ),
        EntitlementPhase.owned,
      );
    });

    test('재조회 성공 + 내역 없음이면 해제 (환불)', () {
      expect(
        applyEntitlementEvent(
          EntitlementPhase.owned,
          EntitlementEvent.restoredNone,
        ),
        EntitlementPhase.notOwned,
      );
    });

    test('오류/스토어 불가 시 기존 상태 유지 (오프라인 잠금 방지)', () {
      for (final e in [
        EntitlementEvent.error,
        EntitlementEvent.storeUnavailable,
        EntitlementEvent.canceled,
      ]) {
        expect(
          applyEntitlementEvent(EntitlementPhase.owned, e),
          EntitlementPhase.owned,
        );
        expect(
          applyEntitlementEvent(EntitlementPhase.unknown, e),
          EntitlementPhase.unknown,
        );
      }
    });

    test('보류 → 승인/취소 전이', () {
      expect(
        applyEntitlementEvent(
          EntitlementPhase.notOwned,
          EntitlementEvent.pendingStarted,
        ),
        EntitlementPhase.pending,
      );
      expect(
        applyEntitlementEvent(
          EntitlementPhase.pending,
          EntitlementEvent.purchased,
        ),
        EntitlementPhase.owned,
      );
      expect(
        applyEntitlementEvent(
          EntitlementPhase.pending,
          EntitlementEvent.canceled,
        ),
        EntitlementPhase.notOwned,
      );
      // 보유 중 보류 이벤트가 이용권을 내리지 않음
      expect(
        applyEntitlementEvent(
          EntitlementPhase.owned,
          EntitlementEvent.pendingStarted,
        ),
        EntitlementPhase.owned,
      );
    });
  });

  group('짧은 고유 키', () {
    test('13자 base36, 결정적, 서로 다른 키는 다름', () {
      final a = shortOrganizedKey('uri:content://media/external/images/123');
      final b = shortOrganizedKey('uri:content://media/external/images/124');
      expect(a, hasLength(13));
      expect(RegExp(r'^[0-9a-z]{13}$').hasMatch(a), isTrue);
      expect(shortOrganizedKey('uri:content://media/external/images/123'), a);
      expect(b, isNot(a));
    });

    test('이미 짧은 키는 그대로 (마이그레이션 멱등)', () {
      final a = shortOrganizedKey('file:IMG_0001.jpg|123|456');
      expect(shortOrganizedKey(a), a);
    });

    test('대량 키 충돌 없음 (2,000개)', () {
      final keys = {
        for (var i = 0; i < 2000; i++)
          shortOrganizedKey('uri:content://media/external/images/$i'),
      };
      expect(keys, hasLength(2000));
    });
  });

  group('무료 카운터 Block Store 인코딩/병합', () {
    test('인코딩 → 디코딩 왕복', () {
      final snap = FreeCounterSnapshot(3, {
        shortOrganizedKey('a'),
        shortOrganizedKey('b'),
        shortOrganizedKey('c'),
      });
      final back = decodeCounterEntries(encodeCounterEntries(snap));
      expect(back.count, 3);
      expect(back.keys, snap.keys);
    });

    test('2,000개 키도 청크로 나뉘어 왕복', () {
      final keys = {for (var i = 0; i < 2000; i++) shortOrganizedKey('uri:$i')};
      final entries = encodeCounterEntries(FreeCounterSnapshot(2000, keys));
      expect(entries.length, greaterThan(2)); // 카운트 + 청크 여러 개
      expect(entries.length, lessThanOrEqualTo(kBlockStoreMaxEntries));
      for (final v in entries.values) {
        // Block Store 항목당 4KB 제한: 바이트 기준 4,000 이하
        expect(utf8.encode(v).length, lessThanOrEqualTo(kBlockStoreChunkBytes));
        expect(utf8.encode(v).length, lessThanOrEqualTo(4000));
      }
      final back = decodeCounterEntries(entries);
      expect(back.count, 2000);
      expect(back.keys, keys);
    });

    test('키가 많아도 항목 16개·청크 4,000바이트 이내, 오래된 키부터 버림', () {
      final keys = [
        for (var i = 0; i < 10000; i++) shortOrganizedKey('uri:$i'),
      ];
      final entries = encodeCounterEntries(
        FreeCounterSnapshot(10000, keys.toSet()),
      );
      expect(entries.length, lessThanOrEqualTo(16)); // 카운트 1 + 청크 최대 15
      for (final v in entries.values) {
        expect(utf8.encode(v).length, lessThanOrEqualTo(4000));
      }
      final back = decodeCounterEntries(entries);
      expect(back.count, 10000); // 카운트는 항상 유지
      expect(back.keys.length, kBlockStoreMaxKeys);
      // 최근 키는 남고 오래된 키는 버려진다
      expect(back.keys, contains(keys.last));
      expect(back.keys, isNot(contains(keys.first)));
      expect(counterEntryKeysToRead(), hasLength(16));
    });

    test('깨진 값은 무시', () {
      final back = decodeCounterEntries({
        kBlockStoreCountKey: '숫자아님',
        '${kBlockStoreKeysPrefix}0': 'abc,, def ,',
        'other': '무시',
      });
      expect(back.count, 0);
      expect(back.keys, {'abc', 'def'});
    });

    test('병합: 키 합집합, 카운트는 줄지 않음', () {
      final local = FreeCounterSnapshot(100, {'a', 'b'});
      final remote = FreeCounterSnapshot(2500, {'b', 'c'});
      final merged = local.merge(remote);
      expect(merged.keys, {'a', 'b', 'c'});
      expect(merged.count, 2500);
      // 키가 카운트보다 많아도 카운트는 키 개수로 끌어올리지 않는다
      // (R-1: 사진 1장에 키 2~3개가 저장돼 카운트가 부풀던 문제).
      final merged2 = FreeCounterSnapshot(1, {
        'a',
        'b',
        'c',
      }).merge(FreeCounterSnapshot.empty);
      expect(merged2.count, 1);
      expect(merged2.keys, {'a', 'b', 'c'});
    });

    test('재설치 시나리오: 로컬 비어 있어도 Block Store 값 복원', () {
      final before = FreeCounterSnapshot(2000, {
        for (var i = 0; i < 2000; i++) shortOrganizedKey('uri:$i'),
      });
      final stored = encodeCounterEntries(before);
      final restored = FreeCounterSnapshot.empty.merge(
        decodeCounterEntries(stored),
      );
      expect(restored.count, 2000);
      expect(restored.keys, before.keys);
      // 복원 후에는 남은 장수 0이라 새 정리 차단, 재실행은 허용
      expect(
        decideOrganizeGate(
          lifetimeOwned: false,
          organizedCount: restored.count,
          newUniqueCount: 1,
        ),
        OrganizeGate.blockedPaywall,
      );
    });
  });
}
