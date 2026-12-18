// 정리(이동/복사) 트랜잭션 안전 코어.
//
// 원칙: 원본은 "복사 → 해시 검증 → 최종 이름으로 확정"이 끝난 파일만
// 삭제 대상이 된다. 복사 중 중단/강제 종료/용량 부족이 나도
// - 최종 파일은 부분 파일로 남지 않고 (임시 파일에 쓰고 검증 후 rename)
// - 원본은 건드리지 않으며
// - 같은 이름 파일은 덮어쓰지 않는다 (자동 리네이밍).
import 'dart:io';

/// 폴더 이름 한 조각 정제: 경로 구분자·예약 문자·'..' 같은 값이
/// 실제 경로를 벗어나거나 하위 폴더를 만들지 않게 한다.
String sanitizeFolderSegment(String raw) {
  var v = raw.replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_').trim();
  v = v.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  if (v.isEmpty) return '폴더';
  final runes = v.runes.toList();
  if (runes.length > 80) v = String.fromCharCodes(runes.take(80)).trim();
  return v.isEmpty ? '폴더' : v;
}

/// 같은 이름 파일이 이미 있으면 '이름 (1).ext' 식으로 비켜 간다.
/// 기존 파일은 절대 덮어쓰지 않는다.
String uniqueFileName(String name, bool Function(String) exists) {
  final safe = sanitizeFolderSegment(name);
  if (!exists(safe)) return safe;
  final dot = safe.lastIndexOf('.');
  final stem = dot > 0 ? safe.substring(0, dot) : safe;
  final ext = dot > 0 ? safe.substring(dot) : '';
  var n = 1;
  while (exists('$stem (${n++})$ext')) {}
  return '$stem (${n - 1})$ext';
}

/// 저장소 용량 부족. 이 오류가 나면 배치를 안전하게 중단하고 안내한다
/// (파일마다 계속 실패시키지 않는다).
class StorageFullException implements Exception {
  final String message;
  const StorageFullException([this.message = '저장 공간이 부족해요']);
  @override
  String toString() => message;
}

/// 복사본 검증 실패 (해시/크기 불일치). 원본을 지우면 안 된다.
class CopyVerifyException implements Exception {
  final String message;
  const CopyVerifyException(this.message);
  @override
  String toString() => message;
}

bool isStorageFullError(Object e) {
  if (e is StorageFullException) return true;
  final s = e.toString().toLowerCase();
  return s.contains('no space left') ||
      s.contains('errno = 28') ||
      s.contains('enospc') ||
      s.contains('storage') && s.contains('full') ||
      s.contains('저장 공간이 부족');
}

/// 시작 전 용량 확인: 필요한 만큼 없으면 시작하지 않는다.
/// availableBytes를 모르면(null) 통과시키고 복사 중 오류로 잡는다.
bool hasEnoughSpace({required int? availableBytes, required int neededBytes}) {
  if (availableBytes == null) return true;
  // 여유 16MB는 남긴다 (임시 파일·시스템용)
  return availableBytes >= neededBytes + 16 * 1024 * 1024;
}

const kTempSuffix = '.pinpiece-tmp';

/// 이전 실행이 강제 종료돼 남은 임시 파일 정리 (최종 파일은 건드리지 않음).
Future<int> cleanupStaleTemps(Directory dir) async {
  var removed = 0;
  if (!await dir.exists()) return 0;
  await for (final e in dir.list(recursive: true, followLinks: false)) {
    if (e is File && e.path.endsWith(kTempSuffix)) {
      try {
        await e.delete();
        removed++;
      } catch (_) {}
    }
  }
  return removed;
}

/// 스트림을 임시 파일로 복사하며 SHA-256을 계산하고, 다시 읽어 검증한 뒤
/// 최종 이름(충돌 시 리네이밍)으로 확정(rename)한다.
/// 실패하면 임시 파일을 지우고 예외를 던진다 — 최종 파일도, 원본도 그대로다.
/// [maxBytes]는 테스트에서 용량 부족을 흉내 내기 위한 상한.
Future<File> copyStreamVerified({
  required Stream<List<int>> source,
  required Directory destDir,
  required String name,
  String? expectedSha256,
  int? maxBytes,
}) async {
  await destDir.create(recursive: true);
  final safeName = sanitizeFolderSegment(name);
  final temp = File('${destDir.path}/.$safeName$kTempSuffix');
  final hasher = Sha256();
  var written = 0;
  try {
    final sink = temp.openWrite();
    try {
      await for (final chunk in source) {
        written += chunk.length;
        if (maxBytes != null && written > maxBytes) {
          throw const StorageFullException();
        }
        hasher.add(chunk);
        sink.add(chunk);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  } catch (e) {
    await _deleteQuietly(temp);
    if (isStorageFullError(e)) throw const StorageFullException();
    rethrow;
  }
  final sourceHash = hasher.digestHex();
  if (expectedSha256 != null && expectedSha256 != sourceHash) {
    await _deleteQuietly(temp);
    throw const CopyVerifyException('복사본 검증 실패 (해시 불일치)');
  }
  // 디스크에 실제로 쓴 내용을 다시 읽어 검증한다.
  final verifyHash = await sha256OfFile(temp);
  final verifySize = await temp.length();
  if (verifyHash != sourceHash || verifySize != written) {
    await _deleteQuietly(temp);
    throw const CopyVerifyException('복사본 검증 실패 (다시 읽은 내용 불일치)');
  }
  final finalName = uniqueFileName(
    safeName,
    (n) => File('${destDir.path}/$n').existsSync(),
  );
  final dest = File('${destDir.path}/$finalName');
  try {
    return await temp.rename(dest.path);
  } on FileSystemException catch (e) {
    await _deleteQuietly(temp);
    if (isStorageFullError(e)) throw const StorageFullException();
    rethrow;
  }
}

/// 파일 → 폴더 검증 복사 (copyStreamVerified 래퍼).
Future<File> copyFileVerified({
  required File source,
  required Directory destDir,
  required String name,
  int? maxBytes,
}) => copyStreamVerified(
  source: source.openRead(),
  destDir: destDir,
  name: name,
  maxBytes: maxBytes,
);

Future<void> _deleteQuietly(File f) async {
  try {
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

Future<String> sha256OfFile(File f) async {
  final h = Sha256();
  await for (final chunk in f.openRead()) {
    h.add(chunk);
  }
  return h.digestHex();
}

String sha256OfBytes(List<int> bytes) => (Sha256()..add(bytes)).digestHex();

/// 목적지 폴더에 같은 파일이 이미 있는지 판정 (이름+크기).
/// 크기를 모르면(<=0) 같은 파일이라고 단정하지 않는다 — 건너뛰는 쪽이
/// 아니라 복사하는 쪽으로 기울어야 사진이 사라지지 않는다.
/// 네이티브 경로는 여기에 해시 대조까지 더해 확정한다.
bool isAlreadyInDest({
  required String name,
  required int size,
  required Iterable<(String, int)> existing,
}) {
  if (size <= 0) return false;
  final safe = sanitizeFolderSegment(name);
  return existing.any((e) => e.$1 == safe && e.$2 == size);
}

/// 무료 한도 카운트용 사진 고유 키 (0.5.19부터 이름+촬영시각+크기 우선).
///
/// MediaStore URI는 이동/복사 후 새 URI가 생겨 같은 사진이 새 사진으로
/// 취급되는 허점이 있었다. 이름+촬영시각+크기는 정리 후에도 유지되므로
/// 이를 기본 키로 쓴다. 촬영시각이나 크기를 모르면 URI 키로 폴백한다.
String organizedIdentityKey({
  required String uri,
  required String name,
  DateTime? takenAt,
  int size = 0,
}) {
  if (takenAt != null && size > 0) {
    return 'file:$name|${takenAt.millisecondsSinceEpoch}|$size';
  }
  if (uri.isNotEmpty) return 'uri:$uri';
  return 'file:$name|${takenAt?.millisecondsSinceEpoch ?? 0}|$size';
}

/// Block Store에 저장할 기본 키 (이름+촬영시각+크기). 촬영시각이나
/// 크기를 몰라 URI 폴백이 되는 사진은 null — URI 키는 로컬 설정에만
/// 저장하고 Block Store에는 넣지 않는다 (N-8). URI는 재설치 후
/// 의미가 없어 Block Store 용량만 차지한다.
String? blockStoreIdentityKey({
  required String name,
  DateTime? takenAt,
  int size = 0,
}) {
  if (takenAt == null || size <= 0) return null;
  return 'file:$name|${takenAt.millisecondsSinceEpoch}|$size';
}

/// 0.5.18 이하에서 저장된 URI 기반 키 (마이그레이션 대조용).
/// 옛 키는 해시로 저장돼 되돌릴 수 없으므로, 대조할 때 옛 키도 함께
/// 만들어 "둘 중 하나라도 아는 키면 이미 센 사진"으로 판정한다.
String legacyOrganizedUriKey(String uri) => 'uri:$uri';

/// 한 사진의 대조용 키 묶음 (기본 키 + 옛 URI 키).
/// 정리 완료 시 목적지 URI를 알면 [destUri] 키도 함께 저장해,
/// 정리된 복사본을 다시 정리할 때도 같은 사진으로 알아본다.
List<String> organizedKeysFor({
  required String uri,
  required String name,
  DateTime? takenAt,
  int size = 0,
  String destUri = '',
}) {
  final keys = <String>{
    organizedIdentityKey(uri: uri, name: name, takenAt: takenAt, size: size),
  };
  if (uri.isNotEmpty) keys.add(legacyOrganizedUriKey(uri));
  if (destUri.isNotEmpty) keys.add(legacyOrganizedUriKey(destUri));
  return keys.toList();
}

/// 키 묶음 단위 카운트: 묶음 중 하나라도 아는 키가 있으면 이미 센
/// 사진으로 보고 새로 세지 않는다 (옛 URI 키 마이그레이션 대응).
/// 묶음의 키는 전부 저장해 다음 대조가 어느 쪽으로 와도 알아본다.
/// 반환: (새로 센 개수, 갱신된 키 집합)
({int newlyCounted, Set<String> keys}) countNewOrganizedKeyGroups(
  Set<String> known,
  Iterable<Iterable<String>> groups,
) {
  final keys = Set<String>.of(known);
  var newly = 0;
  for (final group in groups) {
    final list = group.toList();
    if (list.isEmpty) continue;
    if (!list.any(keys.contains)) newly++;
    keys.addAll(list);
  }
  return (newlyCounted: newly, keys: keys);
}

/// 이번에 정리된 사진 중 처음 정리되는 것만 센다 (재실행 중복 차감 방지).
/// 반환: (새로 센 개수, 갱신된 키 집합)
({int newlyCounted, Set<String> keys}) countNewOrganizedKeys(
  Set<String> known,
  Iterable<String> doneKeys,
) {
  final keys = Set<String>.of(known);
  var newly = 0;
  for (final k in doneKeys) {
    if (keys.add(k)) newly++;
  }
  return (newlyCounted: newly, keys: keys);
}

/// 원본 삭제(이동 모드) 허용 조건.
/// 복사본 해시 검증이 끝났거나, 목적지에 같은 파일이 이미 있음이
/// 확인된 경우에만 원본을 지울 수 있다. 복사 실패 시에는 절대 지우지 않는다.
///
/// [sameFile]은 목적지의 기존 파일이 원본 그 자체인 경우다 (PinPiece
/// 폴더를 원본으로 같은 폴더에 다시 이동 정리). 이때 지우면 유일한
/// 정리본이 사라지므로 어떤 경우에도 삭제 대상에서 제외한다.
bool shouldDeleteOriginal({
  required bool moveMode,
  required bool copyVerified,
  required bool alreadyExists,
  bool sameFile = false,
}) => moveMode && !sameFile && (copyVerified || alreadyExists);

/// 두 URI 문자열이 같은 파일을 가리키는지 (문자열 동일성 기준).
/// 네이티브가 sameFile을 판정해 주는 것이 기본이고, 이건 Dart 쪽
/// 이중 안전장치다. 빈 URI는 같은 파일로 보지 않는다.
bool isSameUri(String a, String b) => a.isNotEmpty && a == b;

/// 삭제 동의 결과 분류. 거부와 부분 실패를 구분해 다음 행동을 안내한다.
enum DeleteConsentOutcome { allDeleted, refused, partial, noneDeleted }

DeleteConsentOutcome classifyDeleteResult({
  required int requested,
  required int deleted,
  required bool consentRefused,
}) {
  if (requested <= 0 || deleted >= requested) {
    return DeleteConsentOutcome.allDeleted;
  }
  if (consentRefused && deleted == 0) return DeleteConsentOutcome.refused;
  if (deleted > 0) return DeleteConsentOutcome.partial;
  return DeleteConsentOutcome.noneDeleted;
}

/// 배치 실행 결과. done(새로 복사)과 skipped(이미 정리됨)만
/// 원본 삭제(이동 모드) 대상이 된다. failures는 원본을 절대 건드리지 않는다.
class OrganizeBatchResult<T> {
  final List<T> done = [];
  final List<T> skipped = [];
  final List<(T, Object)> failures = [];
  bool cancelled = false;
  bool storageFull = false;
  int get processed => done.length + skipped.length + failures.length;
  int get remaining => _total - processed;
  final int _total;
  OrganizeBatchResult(this._total);
}

/// 정리 배치: 파일마다 복사·검증하고, 취소/용량 부족이면 안전하게 멈춘다.
/// 용량 부족은 파일마다 반복 실패시키지 않고 즉시 중단한다.
/// [copyOne]이 던진 StorageFullException/ENOSPC를 중단 신호로 본다.
/// [copyOne] 반환값 true는 "목적지에 같은 파일이 이미 있어 건너뜀"이다.
/// 저장 위치를 조용히 바꾸는 대체 경로는 두지 않는다 — 실패는 실패로 남는다.
Future<OrganizeBatchResult<T>> runOrganizeBatch<T>(
  List<T> items, {
  required Future<bool> Function(T item) copyOne,
  bool Function()? isCancelled,
  void Function(int done, int total)? onProgress,
}) async {
  final result = OrganizeBatchResult<T>(items.length);
  for (final item in items) {
    if (isCancelled?.call() ?? false) {
      result.cancelled = true;
      break;
    }
    try {
      final alreadyExists = await copyOne(item);
      if (alreadyExists) {
        result.skipped.add(item);
      } else {
        result.done.add(item);
      }
      onProgress?.call(
        result.done.length + result.skipped.length,
        items.length,
      );
    } catch (e) {
      if (isStorageFullError(e)) {
        result.storageFull = true;
        result.failures.add((item, const StorageFullException()));
        break;
      }
      result.failures.add((item, e));
    }
  }
  return result;
}

/// 순수 Dart SHA-256 (의존성 추가 없이 해시 검증용). FIPS 180-4.
class Sha256 {
  static const _k = [
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];
  final _h = [
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];
  final _buffer = <int>[];
  var _total = 0;

  void add(List<int> data) {
    _total += data.length;
    _buffer.addAll(data);
    while (_buffer.length >= 64) {
      _block(_buffer.sublist(0, 64));
      _buffer.removeRange(0, 64);
    }
  }

  String digestHex() {
    final bitLen = _total * 8;
    final tail = List<int>.of(_buffer)..add(0x80);
    while (tail.length % 64 != 56) {
      tail.add(0);
    }
    for (var i = 7; i >= 0; i--) {
      tail.add((bitLen >> (8 * i)) & 0xff);
    }
    for (var i = 0; i < tail.length; i += 64) {
      _block(tail.sublist(i, i + 64));
    }
    return _h.map((v) => v.toRadixString(16).padLeft(8, '0')).join();
  }

  static int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;

  void _block(List<int> b) {
    final w = List<int>.filled(64, 0);
    for (var i = 0; i < 16; i++) {
      w[i] =
          (b[i * 4] << 24) |
          (b[i * 4 + 1] << 16) |
          (b[i * 4 + 2] << 8) |
          b[i * 4 + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = _h[0], bb = _h[1], c = _h[2], d = _h[3];
    var e = _h[4], f = _h[5], g = _h[6], h = _h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ (~e & g);
      final t1 = (h + s1 + ch + _k[i] + w[i]) & 0xffffffff;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & bb) ^ (a & c) ^ (bb & c);
      final t2 = (s0 + maj) & 0xffffffff;
      h = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = bb;
      bb = a;
      a = (t1 + t2) & 0xffffffff;
    }
    _h[0] = (_h[0] + a) & 0xffffffff;
    _h[1] = (_h[1] + bb) & 0xffffffff;
    _h[2] = (_h[2] + c) & 0xffffffff;
    _h[3] = (_h[3] + d) & 0xffffffff;
    _h[4] = (_h[4] + e) & 0xffffffff;
    _h[5] = (_h[5] + f) & 0xffffffff;
    _h[6] = (_h[6] + g) & 0xffffffff;
    _h[7] = (_h[7] + h) & 0xffffffff;
  }
}
