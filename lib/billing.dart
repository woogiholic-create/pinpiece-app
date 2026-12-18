import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// 평생 이용권 상품 ID (Play Console에 같은 ID로 비소모성 상품 등록 필요).
const kLifetimeProductId = 'pinpiece_lifetime';

/// 무료 체험 한도: 처음 정리하는 고유 사진 2,000장 (Park 결정 2026-12-18).
const kFreeLimit = 2000;

// ---------------------------------------------------------------------------
// 순수 로직 (테스트 대상)
// ---------------------------------------------------------------------------

/// 정리 실행 게이트 판정 결과.
enum OrganizeGate {
  /// 실행 가능 (한도 안이거나 이용권 보유, 또는 새로 셀 사진이 없음).
  allowed,

  /// 실행 가능하지만 이번 실행으로 한도를 넘는다.
  /// 여행 하나를 중간에서 자르지 않기 위해 끝까지 허용하고,
  /// 다음 실행부터 결제 안내를 띄운다.
  allowedOverLimit,

  /// 실행을 막고 결제 창을 띄운다. 남은 장수가 0이거나, 한 번의
  /// 실행이 넘을 수 있는 상한(남은 장수 + [kFreeOverLimitAllowance])을
  /// 초과한 경우다. 부분 실행으로 여행을 자르지 않기 위해 실행
  /// 자체를 막는다.
  blockedPaywall,
}

/// 한 번의 실행에서 무료 한도를 넘겨 허용하는 최대 초과 장수.
/// 남은 1장으로 2만 장을 무료 정리하는 허점을 막되, 여행 하나가
/// 한도를 조금 넘는 경우는 중간에서 자르지 않는다.
const kFreeOverLimitAllowance = 500;

/// 정리 실행 가능 여부 판정.
///
/// - 이용권 보유 시 항상 허용.
/// - 새로 셀 고유 사진이 0장(전부 이미 정리됨)이면 한도와 무관하게 허용.
/// - 남은 장수가 0이면 차단.
/// - 남은 장수가 있으면 남은 장수 + 500장까지는 이번 실행을 끝까지
///   허용 (한도를 넘겨도 여행 중간에서 자르지 않음).
/// - 그 상한을 넘는 대량 실행은 실행 전에 차단하고 결제 안내.
OrganizeGate decideOrganizeGate({
  required bool lifetimeOwned,
  required int organizedCount,
  required int newUniqueCount,
  int freeLimit = kFreeLimit,
}) {
  if (lifetimeOwned) return OrganizeGate.allowed;
  if (newUniqueCount <= 0) return OrganizeGate.allowed;
  final remaining = freeLimit - organizedCount;
  if (remaining <= 0) return OrganizeGate.blockedPaywall;
  if (newUniqueCount > remaining + kFreeOverLimitAllowance) {
    return OrganizeGate.blockedPaywall;
  }
  if (newUniqueCount > remaining) return OrganizeGate.allowedOverLimit;
  return OrganizeGate.allowed;
}

/// 여행(폴더) 단위 부분 정리 계획 (N-3, R-4).
///
/// 무료 한도를 넘는 대량 실행에서, 여행을 중간에서 자르지 않고
/// 오래된 여행부터 채운다: 누적 새로 셀 장수가 남은 장수 +
/// [kFreeOverLimitAllowance]를 넘지 않는 여행을 포함하되, 한도를
/// 넘는 큰 여행은 건너뛰고 뒤의 작은 여행을 계속 포함한다 (큰 여행
/// 하나가 뒤 여행까지 막지 않게). 새로 차감될 장수가 0인 여행
/// (이미 정리됨)은 남은 장수와 무관하게 항상 포함한다. 남은 장수가
/// 0이면 새로 셀 여행은 포함하지 않는다 (초과 허용분만으로 반복
/// 정리 방지).
({
  int includedTrips,
  int includedNew,
  int deferredTrips,
  int deferredNew,
  List<int> includedIndexes,
})
planTripQuota({
  required List<int> tripNewCounts,
  required int remaining,
  int allowance = kFreeOverLimitAllowance,
}) {
  final includedIndexes = <int>[];
  var includedNew = 0;
  var deferredTrips = 0;
  var deferredNew = 0;
  final cap = remaining + allowance;
  for (var i = 0; i < tripNewCounts.length; i++) {
    final n = tripNewCounts[i];
    if (n <= 0 || (remaining > 0 && includedNew + n <= cap)) {
      includedIndexes.add(i);
      includedNew += n;
    } else {
      deferredTrips++;
      deferredNew += n;
    }
  }
  return (
    includedTrips: includedIndexes.length,
    includedNew: includedNew,
    deferredTrips: deferredTrips,
    deferredNew: deferredNew,
    includedIndexes: includedIndexes,
  );
}

/// 남은 무료 장수 (음수면 0).
int freeRemainingCount(int organizedCount, {int freeLimit = kFreeLimit}) {
  final r = freeLimit - organizedCount;
  return r < 0 ? 0 : r;
}

/// 이용권 상태.
enum EntitlementPhase {
  /// 아직 스토어 조회 전 (로컬 캐시만 있는 상태).
  unknown,

  /// 스토어 조회 결과 이용권 없음.
  notOwned,

  /// 이용권 보유 (구매/복원 확인됨).
  owned,

  /// 결제 보류 중 (현금 결제 등 승인 대기). 아직 이용권 아님.
  pending,
}

/// 이용권 상태 전이 이벤트.
enum EntitlementEvent {
  /// 구매 완료.
  purchased,

  /// 복원/재조회에서 구매 내역 확인됨.
  restoredOwned,

  /// 복원/재조회가 성공했지만 구매 내역 없음 (환불·미구매).
  restoredNone,

  /// 결제 보류 시작.
  pendingStarted,

  /// 사용자가 결제 취소.
  canceled,

  /// 결제/조회 오류.
  error,

  /// 스토어 사용 불가 (오프라인, Play 없음 등).
  storeUnavailable,
}

/// 이용권 상태 전이.
///
/// 원칙: 스토어 조회가 "성공"한 결과만 이용권을 확정/해제한다.
/// 오류·스토어 불가 시에는 기존 상태(로컬 캐시 포함)를 유지해
/// 오프라인에서 결제 사용자를 잠그지 않는다.
/// 환불은 재조회 성공 + 내역 없음(restoredNone)으로 해제된다.
EntitlementPhase applyEntitlementEvent(
  EntitlementPhase current,
  EntitlementEvent event,
) {
  switch (event) {
    case EntitlementEvent.purchased:
    case EntitlementEvent.restoredOwned:
      return EntitlementPhase.owned;
    case EntitlementEvent.restoredNone:
      return EntitlementPhase.notOwned;
    case EntitlementEvent.pendingStarted:
      // 이미 보유 중이면 보류 이벤트가 이용권을 내리지 않는다.
      return current == EntitlementPhase.owned
          ? EntitlementPhase.owned
          : EntitlementPhase.pending;
    case EntitlementEvent.canceled:
    case EntitlementEvent.error:
    case EntitlementEvent.storeUnavailable:
      // 보류 중 취소/오류면 미보유로 돌아가고, 그 외에는 유지.
      return current == EntitlementPhase.pending
          ? EntitlementPhase.notOwned
          : current;
  }
}

/// 사진 고유 키를 짧은 해시 키로 줄인다 (Block Store 저장 용량 절약).
/// FNV-1a 64비트 → base36 13자. 충돌 확률은 사실상 무시 가능.
String shortOrganizedKey(String key) {
  // 이미 짧은 해시 키면 그대로 (마이그레이션 중복 방지).
  if (RegExp(r'^[0-9a-z]{13}$').hasMatch(key)) return key;
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(key)) {
    hash ^= byte;
    hash *= 0x100000001b3; // 64비트 오버플로 래핑이 FNV 정의와 같음
  }
  // Dart int는 부호 있는 64비트라 toUnsigned(64)도 음수가 될 수 있어
  // 상위/하위 32비트로 나눠 BigInt로 무부호 값을 만든다.
  final unsigned =
      (BigInt.from((hash >> 32) & 0xFFFFFFFF) << 32) |
      BigInt.from(hash & 0xFFFFFFFF);
  return unsigned.toRadixString(36).padLeft(13, '0');
}

/// 무료 카운터 스냅샷 (카운트 + 고유 키 집합).
class FreeCounterSnapshot {
  final int count;
  final Set<String> keys;
  const FreeCounterSnapshot(this.count, this.keys);

  static const empty = FreeCounterSnapshot(0, {});

  /// 두 스냅샷 병합: 키는 합집합, 카운트는 큰 쪽 값만 쓴다.
  ///
  /// 카운트를 키 개수로 끌어올리면 안 된다 (R-1): 사진 1장에 기본 키+
  /// 원본 URI 키+목적지 URI 키로 키가 2~3개 저장되므로, 키 개수를
  /// 카운트로 쓰면 앱을 다시 켤 때마다 정리 장수가 2~3배로 부풀어
  /// 무료 2,000장이 실제로는 700~1,000장에서 막힌다. 재설치 복원도
  /// Block Store에 함께 저장된 카운트 값을 그대로 믿는다.
  FreeCounterSnapshot merge(FreeCounterSnapshot other) {
    final union = {...keys, ...other.keys};
    final c = count > other.count ? count : other.count;
    return FreeCounterSnapshot(c, union);
  }
}

/// 시작 시 로컬 카운터와 Block Store 값을 병합한다 (N-8 마이그레이션).
///
/// Block Store에는 기본 키(이름+촬영시각+크기 해시)만 저장하고,
/// URI 키는 로컬 설정에만 둔다. 0.5.19 이하 저장분에는 URI 키 해시가
/// 섞여 있을 수 있는데, 해시만으로는 종류를 구분할 수 없다. 그래서
/// - 업그레이드(로컬 키 있음): 원격 키는 로컬 대조용으로만 합치고,
///   기본 키 집합([localIdentityKeys])에는 넣지 않는다. 다음 저장 때
///   Block Store에서 URI 키가 빠지며, 카운트는 그대로 유지돼 무료
///   한도 판정은 바뀌지 않는다.
/// - 재설치(로컬 키 없음): 원격 키를 기본 키로 이어받는다.
({int count, Set<String> keys, Set<String> identityKeys}) mergeCounterOnLoad({
  required int localCount,
  required Set<String> localKeys,
  required Set<String> localIdentityKeys,
  required FreeCounterSnapshot remote,
}) {
  final merged = FreeCounterSnapshot(localCount, localKeys).merge(remote);
  final identity = localKeys.isEmpty
      ? {...localIdentityKeys, ...remote.keys}
      : {...localIdentityKeys};
  return (count: merged.count, keys: merged.keys, identityKeys: identity);
}

/// Block Store에 저장할 스냅샷: 카운트 + 기본 키만 (URI 키 제외).
FreeCounterSnapshot blockStoreSnapshot({
  required int count,
  required Set<String> identityKeys,
}) => FreeCounterSnapshot(count, {...identityKeys});

/// Block Store 항목 키 접두사.
const kBlockStoreCountKey = 'pinpiece_free_count';
const kBlockStoreKeysPrefix = 'pinpiece_free_keys_';

/// Block Store 항목 하나의 최대 바이트 수.
/// Block Store 제한은 항목당 4KB(4,096바이트)이므로 그 아래로 잡는다.
/// (0.5.18의 6,000자는 제한을 초과해 저장이 실패할 수 있었다.)
const kBlockStoreChunkBytes = 4000;

/// Block Store 전체 항목 상한 (제한 16개 = 카운트 1 + 키 청크 15).
const kBlockStoreMaxEntries = 16;
const kBlockStoreMaxChunks = kBlockStoreMaxEntries - 1;

/// 청크에 들어가는 키 개수 상한 (13자 키 + 쉼표 기준).
/// 15청크 × 285개 = 4,275개까지 저장할 수 있다.
int get kBlockStoreMaxKeys {
  const keyBytes = 13; // shortOrganizedKey 길이
  final perChunk = (kBlockStoreChunkBytes + 1) ~/ (keyBytes + 1);
  return perChunk * kBlockStoreMaxChunks;
}

/// 스냅샷을 Block Store 항목 맵으로 인코딩한다.
/// 카운트는 별도 항목으로 먼저 저장돼, 키 항목이 일부 실패해도
/// 카운트만큼은 재설치 후 복원된다.
///
/// 키가 상한(4,275개)을 넘으면 오래된 키부터 버리고 최근 키만
/// 저장한다. 키 집합은 삽입 순서를 유지하므로 뒤쪽이 최근 키다.
/// 카운트 자체는 항상 저장되므로 무료 한도 판정은 유지되고,
/// 버려진 옛 사진을 다시 정리하면 새 사진으로 셀 수 있는 점만
/// 감수한다 (그 시점엔 보통 한도를 이미 넘겨 결제 안내가 뜬다).
Map<String, String> encodeCounterEntries(FreeCounterSnapshot snap) {
  final entries = <String, String>{kBlockStoreCountKey: '${snap.count}'};
  var keys = snap.keys.toList();
  if (keys.length > kBlockStoreMaxKeys) {
    keys = keys.sublist(keys.length - kBlockStoreMaxKeys);
  }
  var chunk = StringBuffer();
  var chunkBytes = 0;
  var index = 0;
  void flush() {
    if (chunk.isEmpty) return;
    entries['$kBlockStoreKeysPrefix$index'] = chunk.toString();
    index++;
    chunk = StringBuffer();
    chunkBytes = 0;
  }

  for (final k in keys) {
    final kBytes = utf8.encode(k).length;
    // 항목 하나에도 안 들어가는 비정상 키는 건너뛴다 (카운트는 유지).
    if (kBytes > kBlockStoreChunkBytes) continue;
    final sep = chunk.isEmpty ? 0 : 1;
    if (chunkBytes + sep + kBytes > kBlockStoreChunkBytes) flush();
    if (chunk.isNotEmpty) chunk.write(',');
    chunk.write(k);
    chunkBytes += (chunkBytes == 0 ? 0 : 1) + kBytes;
  }
  flush();
  return entries;
}

/// Block Store에서 읽은 항목 맵을 스냅샷으로 디코딩한다.
/// 깨진 값은 무시한다.
FreeCounterSnapshot decodeCounterEntries(Map<String, String> entries) {
  final count = int.tryParse(entries[kBlockStoreCountKey] ?? '') ?? 0;
  final keys = <String>{};
  for (final e in entries.entries) {
    if (!e.key.startsWith(kBlockStoreKeysPrefix)) continue;
    for (final k in e.value.split(',')) {
      final t = k.trim();
      if (t.isNotEmpty) keys.add(t);
    }
  }
  return FreeCounterSnapshot(count < 0 ? 0 : count, keys);
}

/// 읽어올 Block Store 항목 키 목록 (카운트 + 키 청크 최대 개수).
List<String> counterEntryKeysToRead({int maxChunks = kBlockStoreMaxChunks}) => [
  kBlockStoreCountKey,
  for (var i = 0; i < maxChunks; i++) '$kBlockStoreKeysPrefix$i',
];

// ---------------------------------------------------------------------------
// Block Store 연동 (Android 네이티브 채널)
// ---------------------------------------------------------------------------

/// Android Block Store로 무료 카운터를 저장/복원한다.
/// 불가 환경(Play 서비스 없음 등)에서는 available=false로 폴백한다.
class BlockStoreCounter {
  static const _channel = MethodChannel('pinpiece/blockstore');

  /// 마지막 작업 기준 사용 가능 여부 (null=아직 모름).
  bool? available;
  String? lastError;

  Future<FreeCounterSnapshot?> load() async {
    try {
      final res = await _channel.invokeMapMethod<String, String>('retrieve', {
        'keys': counterEntryKeysToRead(),
      });
      available = true;
      lastError = null;
      if (res == null || res.isEmpty) return null;
      return decodeCounterEntries(res);
    } catch (e) {
      available = false;
      lastError = '$e';
      return null;
    }
  }

  Future<bool> save(FreeCounterSnapshot snap) async {
    try {
      final entries = encodeCounterEntries(snap);
      await _channel.invokeMethod<void>('store', {'entries': entries});
      // 이전 저장이 남긴 잉여 청크(옛 6,000자 청크 등)를 지워
      // 다음 복원 때 버려진 키가 되살아나지 않게 한다.
      final usedChunks = entries.length - 1;
      if (usedChunks < kBlockStoreMaxChunks) {
        try {
          await _channel.invokeMethod<void>('delete', {
            'keys': [
              for (var i = usedChunks; i < kBlockStoreMaxChunks; i++)
                '$kBlockStoreKeysPrefix$i',
            ],
          });
        } catch (_) {
          // 잉여 청크 삭제 실패는 저장 성공을 뒤집지 않는다.
        }
      }
      available = true;
      lastError = null;
      return true;
    } catch (e) {
      available = false;
      lastError = '$e';
      return false;
    }
  }
}

// ---------------------------------------------------------------------------
// Play Billing 연동
// ---------------------------------------------------------------------------

/// 결제 UI에 전달할 알림 종류.
enum BillingNotice {
  purchased,
  restored,
  restoreNone,
  pending,
  canceled,
  failed,
  storeUnavailable,
  productNotFound,
}

/// Google Play Billing 평생 이용권 서비스.
///
/// - 앱 시작 시 [init]으로 구매 내역을 재조회해 이용권을 확정한다.
/// - 구매/복원 결과는 [onPhase] 콜백으로, 사용자 알림은 [onNotice]로 전한다.
/// - 상품이 Play Console에 등록되지 않았으면 가격은 null이고
///   구매 시 productNotFound 알림이 간다 (실결제 테스트 불가 상태).
class LifetimeBilling {
  LifetimeBilling({
    required this.onPhase,
    required this.onNotice,
    required this.onPrice,
    required this.log,
  });

  final void Function(EntitlementPhase phase) onPhase;
  final void Function(BillingNotice notice) onNotice;
  final void Function(String? price) onPrice;
  final void Function(String msg) log;

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  ProductDetails? _product;
  EntitlementPhase _phase = EntitlementPhase.unknown;
  bool _storeAvailable = false;

  EntitlementPhase get phase => _phase;
  bool get storeAvailable => _storeAvailable;
  String? get price => _product?.price;

  void _setPhase(EntitlementEvent event) {
    final next = applyEntitlementEvent(_phase, event);
    if (next != _phase) {
      _phase = next;
      onPhase(next);
    }
  }

  /// 로컬 캐시로 초기 상태를 잡는다 (스토어 조회 전 표시용).
  void seedCachedOwned(bool owned) {
    if (_phase == EntitlementPhase.unknown && owned) {
      _phase = EntitlementPhase.owned;
    }
  }

  Future<void> init() async {
    _sub ??= _iap.purchaseStream.listen(
      _onPurchaseUpdates,
      onError: (Object e) => log('결제 스트림 오류: $e'),
    );
    try {
      _storeAvailable = await _iap.isAvailable();
    } catch (e) {
      _storeAvailable = false;
      log('스토어 사용 가능 여부 확인 실패: $e');
    }
    if (!_storeAvailable) {
      _setPhase(EntitlementEvent.storeUnavailable);
      log('스토어 사용 불가 — 로컬 캐시 이용권 상태 유지');
      return;
    }
    await _loadProduct();
    await refreshEntitlement(notifyNone: false);
  }

  Future<void> _loadProduct() async {
    try {
      final res = await _iap.queryProductDetails({kLifetimeProductId});
      if (res.productDetails.isNotEmpty) {
        _product = res.productDetails.first;
        onPrice(_product!.price);
        log('평생 이용권 상품 조회 성공: ${_product!.price}');
      } else {
        _product = null;
        onPrice(null);
        log(
          '평생 이용권 상품 없음 (Play Console 등록 전일 수 있음): '
          'notFound=${res.notFoundIDs} error=${res.error}',
        );
      }
    } catch (e) {
      log('상품 조회 실패: $e');
    }
  }

  /// 구매 내역 재조회로 이용권 확정.
  /// 조회 성공 시 내역이 없으면 환불/미구매로 보고 이용권을 해제한다.
  /// 조회 실패 시에는 기존 상태를 유지한다.
  /// 반환: 조회 성공 여부.
  Future<bool> refreshEntitlement({bool notifyNone = true}) async {
    if (!_storeAvailable) {
      try {
        _storeAvailable = await _iap.isAvailable();
      } catch (_) {}
      if (!_storeAvailable) {
        onNotice(BillingNotice.storeUnavailable);
        return false;
      }
      await _loadProduct();
    }
    try {
      final addition = _iap
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final res = await addition.queryPastPurchases();
      if (res.error != null) {
        log('구매 내역 조회 오류: ${res.error}');
        _setPhase(EntitlementEvent.error);
        return false;
      }
      final mine = res.pastPurchases
          .where((p) => p.productID == kLifetimeProductId)
          .toList();
      final owned = mine.any((p) => p.status == PurchaseStatus.purchased);
      final pending = mine.any((p) => p.status == PurchaseStatus.pending);
      for (final p in mine) {
        if (p.pendingCompletePurchase) {
          await _iap.completePurchase(p);
        }
      }
      if (owned) {
        _setPhase(EntitlementEvent.restoredOwned);
      } else if (pending) {
        _setPhase(EntitlementEvent.pendingStarted);
      } else {
        _setPhase(EntitlementEvent.restoredNone);
        if (notifyNone) onNotice(BillingNotice.restoreNone);
      }
      log('구매 내역 재조회: owned=$owned pending=$pending');
      return true;
    } catch (e) {
      log('구매 내역 조회 실패: $e');
      _setPhase(EntitlementEvent.error);
      return false;
    }
  }

  /// 구매 복원 버튼.
  Future<void> restore() async {
    final ok = await refreshEntitlement(notifyNone: false);
    if (!ok) {
      onNotice(
        _storeAvailable ? BillingNotice.failed : BillingNotice.storeUnavailable,
      );
      return;
    }
    onNotice(
      _phase == EntitlementPhase.owned
          ? BillingNotice.restored
          : BillingNotice.restoreNone,
    );
  }

  /// 평생 이용권 구매 시작. 결과는 purchaseStream으로 온다.
  Future<void> buy() async {
    if (_phase == EntitlementPhase.owned) return;
    if (!_storeAvailable) {
      // 한 번 더 확인해본다 (오프라인에서 돌아온 경우).
      await init();
      if (!_storeAvailable) {
        onNotice(BillingNotice.storeUnavailable);
        return;
      }
    }
    if (_product == null) await _loadProduct();
    final product = _product;
    if (product == null) {
      onNotice(BillingNotice.productNotFound);
      return;
    }
    try {
      final started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started) onNotice(BillingNotice.failed);
    } catch (e) {
      log('구매 시작 실패: $e');
      onNotice(BillingNotice.failed);
    }
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != kLifetimeProductId) continue;
      switch (p.status) {
        case PurchaseStatus.pending:
          _setPhase(EntitlementEvent.pendingStarted);
          onNotice(BillingNotice.pending);
        case PurchaseStatus.purchased:
          _setPhase(EntitlementEvent.purchased);
          onNotice(BillingNotice.purchased);
        case PurchaseStatus.restored:
          _setPhase(EntitlementEvent.restoredOwned);
          onNotice(BillingNotice.restored);
        case PurchaseStatus.canceled:
          _setPhase(EntitlementEvent.canceled);
          onNotice(BillingNotice.canceled);
        case PurchaseStatus.error:
          log('결제 오류: ${p.error}');
          _setPhase(EntitlementEvent.error);
          onNotice(BillingNotice.failed);
      }
      if (p.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(p);
        } catch (e) {
          log('구매 완료 처리 실패: $e');
        }
      }
    }
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
