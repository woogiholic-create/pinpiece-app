/// 정리 결과 누적 라이브러리 (지도 앨범·나라 스탬프 표시용).
///
/// 뷰모드는 현재 선택(_photos)이 아니라 지금까지 정리한 모든 결과를
/// 보여 준다. 정리할 때마다 항목을 누적 저장하고, 앱 시작 시 정리
/// 폴더(Pictures/PinPiece 등)를 스캔해 기존 정리분까지 복원한다.
/// 스위스를 정리한 뒤 USA를 정리해도 스위스가 지도에서 사라지지 않는다.
library;

/// 정리된 사진 1장의 표시용 기록. 원본이 아니라 정리 복사본을 가리킨다.
class LibraryEntry {
  const LibraryEntry({
    required this.uri,
    required this.name,
    required this.country,
    required this.city,
    required this.lat,
    required this.lng,
    required this.takenMs,
    required this.isVideo,
    required this.folderRel,
    required this.source,
  });

  /// 정리 복사본 URI (MediaStore 또는 SAF 문서 URI).
  final String uri;
  final String name;

  /// 나라·도시 한국어 이름 (표시 변환은 names.dart가 담당).
  final String country;
  final String city;

  /// 지도 핀 좌표 (도시 좌표 또는 실제 GPS).
  final double lat;
  final double lng;

  /// 촬영 시각 ms. 모르면 0.
  final int takenMs;
  final bool isVideo;

  /// 정리 폴더 상대 경로 (예: Pictures/PinPiece/여행사진/26.01_스위스).
  final String folderRel;

  /// 'mediastore' | 'saf' — 스캔 대조 시 출처별로만 지운다.
  final String source;

  String get key => uri.isNotEmpty ? uri : '$folderRel/$name';

  Map<String, dynamic> toJson() => {
    'uri': uri,
    'name': name,
    'country': country,
    'city': city,
    'lat': lat,
    'lng': lng,
    'takenMs': takenMs,
    'isVideo': isVideo,
    'folderRel': folderRel,
    'source': source,
  };

  static LibraryEntry? fromJson(Map<String, dynamic> m) {
    final country = m['country']?.toString() ?? '';
    if (country.isEmpty) return null;
    return LibraryEntry(
      uri: m['uri']?.toString() ?? '',
      name: m['name']?.toString() ?? '',
      country: country,
      city: m['city']?.toString() ?? '',
      lat: (m['lat'] as num?)?.toDouble() ?? 0,
      lng: (m['lng'] as num?)?.toDouble() ?? 0,
      takenMs: (m['takenMs'] as num?)?.toInt() ?? 0,
      isVideo: m['isVideo'] == true,
      folderRel: m['folderRel']?.toString() ?? '',
      source: m['source']?.toString() ?? 'mediastore',
    );
  }
}

/// 누적 병합: 같은 복사본(key)은 새 기록으로 교체하고 나머지는 유지.
/// 같은 나라를 다시 정리해도 중복 없이 합쳐진다.
List<LibraryEntry> mergeLibrary(
  List<LibraryEntry> existing,
  List<LibraryEntry> added,
) {
  final byKey = <String, LibraryEntry>{};
  for (final e in existing) {
    byKey[e.key] = e;
  }
  for (final e in added) {
    byKey[e.key] = e;
  }
  final out = byKey.values.toList()
    ..sort((a, b) {
      final t = a.takenMs.compareTo(b.takenMs);
      return t != 0 ? t : a.name.compareTo(b.name);
    });
  return out;
}

/// 되돌리기로 삭제된 복사본을 라이브러리에서도 뺀다.
List<LibraryEntry> removeFromLibrary(
  List<LibraryEntry> entries,
  Set<String> removedUris,
) {
  if (removedUris.isEmpty) return entries;
  return entries.where((e) => !removedUris.contains(e.uri)).toList();
}

/// 스캔 결과 병합(L-1): 기존 항목이 이긴다. 스캔 항목은 기존에
/// 없는 새 파일만 추가하고, 같은 key의 기존 항목(정리 때 저장한
/// 사진별 도시·좌표)은 스캔의 폴더 대표 장소로 덮어쓰지 않는다.
/// [pruneMissing]이면 [source] 출처 항목 중 스캔에서 찾지 못한 것을
/// 사용자가 갤러리에서 지운 것으로 보고 뺀다. 스캔이 불완전할 수
/// 있는 상황(부분 사진 접근 등)에서는 pruneMissing을 끈다.
List<LibraryEntry> mergeScannedLibrary(
  List<LibraryEntry> existing,
  List<LibraryEntry> scanned, {
  required String source,
  required bool pruneMissing,
}) {
  final scannedKeys = scanned.map((e) => e.key).toSet();
  final kept = pruneMissing
      ? existing
            .where((e) => e.source != source || scannedKeys.contains(e.key))
            .toList()
      : List<LibraryEntry>.of(existing);
  final keptKeys = kept.map((e) => e.key).toSet();
  final added = scanned.where((e) => !keptKeys.contains(e.key)).toList();
  return mergeLibrary(kept, added);
}

/// 폴더 스캔 대조(전체 접근): 사라진 항목 제거 + 새 파일 추가.
List<LibraryEntry> reconcileLibraryWithScan(
  List<LibraryEntry> existing,
  List<LibraryEntry> scanned, {
  required String source,
}) => mergeScannedLibrary(
  existing,
  scanned,
  source: source,
  pruneMissing: true,
);
