/// 마지막 정리 되돌리기 기록(저널) 모델과 순수 판정 로직.
/// 설계: docs/review/undo-design.md
///
/// 원칙:
/// - 이번 정리가 새로 만든 복사본(created=true)만 지운다.
///   alreadyExists로 재사용한 파일은 절대 지우지 않는다.
/// - 이동 원본은 휴지통 복원이 1순위, 없을 때만 다시 복사한다.
/// - 원본 복원이 확인된 뒤에만 복사본을 지운다.
/// - 무료 장수는 돌려주지 않는다. 정리 키를 남겨 같은 사진 재정리
///   시 장수가 다시 깎이지 않게 한다 (무한 무료 정리 악용 방지).
library;

/// 원본 처리 결과.
enum OrigResult {
  /// 휴지통으로 보냄 (Android 11+ 동의). 복원 가능.
  trashed,

  /// 영구 삭제됨 (앱 소유·SAF·Android 10 이하 직접 삭제).
  deleted,

  /// 원본이 그대로 남아 있음 (복사 모드, 동의 거절, 삭제 실패).
  kept,

  /// 원본 삭제 직전에 기록해 둔 상태 (U-3). 삭제 동의 창이 떠 있는
  /// 동안 앱이 종료되면 이 상태로 남고, 되돌리기에서 원본을 조회해
  /// 휴지통이면 복원, 밖에 있으면 kept로 판단한다.
  unknown,
}

/// 되돌리기 항목 상태. 중간에 끊겨도 다시 누르면 남은 것만 처리한다.
enum UndoItemState {
  pending,
  done,
  skippedEdited,
  skippedMissing,
  skippedNoCreator,
  failed,
}

class UndoItem {
  UndoItem({
    required this.name,
    required this.copyUri,
    required this.copyRel,
    required this.copySize,
    required this.copySha256,
    required this.copyModifiedMs,
    required this.created,
    required this.origUri,
    required this.origRel,
    required this.origAlbumName,
    required this.origTakenMs,
    required this.isVideo,
    this.origResult = OrigResult.kept,
    this.undo = UndoItemState.pending,
    this.restoredAsNewFile = false,
    this.restoredUri,
  });

  final String name;

  /// 정리 복사본 (MediaStore URI 또는 SAF 문서 URI).
  final String copyUri;

  /// 복사본 위치. MediaStore면 RELATIVE_PATH, SAF면 지정 폴더 아래 경로.
  final String copyRel;
  final int copySize;
  final String copySha256;

  /// 복사 직후 DATE_MODIFIED(ms). 모르면 0 (해시로만 확인).
  final int copyModifiedMs;

  /// 이번 정리가 새로 만든 파일인지. false(alreadyExists 재사용)는
  /// 되돌리기에서 절대 지우지 않는다.
  final bool created;

  /// 원본 정보. origRel은 원래 RELATIVE_PATH (예: DCIM/Camera/).
  final String origUri;
  final String origRel;
  final String origAlbumName;
  final int origTakenMs;
  final bool isVideo;

  OrigResult origResult;
  UndoItemState undo;

  /// 휴지통 복원이 안 돼 새 파일로 다시 복사해 복원했는지 (안내용).
  bool restoredAsNewFile;

  /// 다시 복사(recopy)로 되살린 원본의 새 URI (N-1).
  /// 옛 [origUri]는 영구 삭제된 파일을 가리키므로, 이 값을 기록하지
  /// 않으면 복사본 삭제 판정에서 원본이 없는 것으로 나와 복사본이
  /// 영영 남고 항목이 실패로 남는다 (Android 10 이동 되돌리기 전부).
  String? restoredUri;

  /// 원본 존재 조회에 쓸 URI. 다시 복사한 원본이 있으면 그쪽이다.
  String get effectiveOrigUri =>
      (restoredUri != null && restoredUri!.isNotEmpty)
      ? restoredUri!
      : origUri;

  bool get _open =>
      undo == UndoItemState.pending || undo == UndoItemState.failed;

  /// 복사본 지우기 후보. 이 기록이 만든 파일일 때만 (U-2 분리).
  bool get needsCopyDelete => created && _open;

  /// 원본 되살리기 후보. created와 무관하다 (U-2): 이동 정리에서
  /// 이미 있던 복사본을 재사용했어도 원본은 휴지통에서 복원해야 한다.
  bool get needsOrigRestore => origResult != OrigResult.kept && _open;

  /// 실패한 항목도 다시 누르면 재시도 대상이다.
  bool get undoable => needsCopyDelete || needsOrigRestore;

  Map<String, dynamic> toJson() => {
    'name': name,
    'copy': {
      'uri': copyUri,
      'rel': copyRel,
      'size': copySize,
      'sha256': copySha256,
      'modified': copyModifiedMs,
      'created': created,
    },
    'orig': {
      'uri': origUri,
      'rel': origRel,
      'album': origAlbumName,
      'taken': origTakenMs,
      'result': origResult.name,
      'restoredUri': restoredUri,
    },
    'isVideo': isVideo,
    'undo': undo.name,
    'restoredAsNewFile': restoredAsNewFile,
  };

  static UndoItem fromJson(Map<String, dynamic> m) {
    final copy = Map<String, dynamic>.from(m['copy'] as Map? ?? {});
    final orig = Map<String, dynamic>.from(m['orig'] as Map? ?? {});
    return UndoItem(
      name: m['name']?.toString() ?? '',
      copyUri: copy['uri']?.toString() ?? '',
      copyRel: copy['rel']?.toString() ?? '',
      copySize: (copy['size'] as num?)?.toInt() ?? 0,
      copySha256: copy['sha256']?.toString() ?? '',
      copyModifiedMs: (copy['modified'] as num?)?.toInt() ?? 0,
      created: copy['created'] == true,
      origUri: orig['uri']?.toString() ?? '',
      origRel: orig['rel']?.toString() ?? '',
      origAlbumName: orig['album']?.toString() ?? '',
      origTakenMs: (orig['taken'] as num?)?.toInt() ?? 0,
      isVideo: m['isVideo'] == true,
      origResult: OrigResult.values.firstWhere(
        (e) => e.name == orig['result'],
        orElse: () => OrigResult.kept,
      ),
      undo: UndoItemState.values.firstWhere(
        (e) => e.name == m['undo'],
        orElse: () => UndoItemState.pending,
      ),
      restoredAsNewFile: m['restoredAsNewFile'] == true,
      restoredUri: orig['restoredUri']?.toString(),
    );
  }
}

enum JournalState { running, done, undoing, undone, partial }

class OrganizeJournal {
  OrganizeJournal({
    required this.runId,
    required this.atMs,
    required this.pkg,
    required this.installTimeMs,
    required this.sdk,
    required this.mode,
    required this.destKind,
    required this.destTreeUri,
    required this.items,
    this.state = JournalState.running,
    this.counted = 0,
  });

  final String runId;
  final int atMs;
  final String pkg;
  final int installTimeMs;
  final int sdk;

  /// 'copy' | 'move'
  final String mode;

  /// 'mediastore' | 'saf'
  final String destKind;
  final String destTreeUri;
  final List<UndoItem> items;
  JournalState state;

  /// 이 정리에서 새로 차감된 무료 장수 (되돌려도 반환하지 않음).
  int counted;

  bool get isMove => mode == 'move';

  /// 되돌릴 수 있는 항목 수 (새로 만든 복사본 중 아직 처리 안 된 것).
  int get pendingCount => items.where((e) => e.undoable).length;

  bool get hasPending => pendingCount > 0;

  /// 재설치·패키지 변경 뒤에는 기록을 숨긴다 (소유권이 사라짐).
  bool visibleFor({required String pkg, required int installTimeMs}) =>
      this.pkg == pkg &&
      (installTimeMs == 0 ||
          this.installTimeMs == 0 ||
          this.installTimeMs == installTimeMs);

  Map<String, dynamic> toJson() => {
    'v': 1,
    'runId': runId,
    'atMs': atMs,
    'pkg': pkg,
    'installTime': installTimeMs,
    'sdk': sdk,
    'mode': mode,
    'dest': destKind,
    'destTreeUri': destTreeUri,
    'state': state.name,
    'counted': counted,
    'items': items.map((e) => e.toJson()).toList(),
  };

  static OrganizeJournal fromJson(Map<String, dynamic> m) => OrganizeJournal(
    runId: m['runId']?.toString() ?? '',
    atMs: (m['atMs'] as num?)?.toInt() ?? 0,
    pkg: m['pkg']?.toString() ?? '',
    installTimeMs: (m['installTime'] as num?)?.toInt() ?? 0,
    sdk: (m['sdk'] as num?)?.toInt() ?? 0,
    mode: m['mode']?.toString() ?? 'copy',
    destKind: m['dest']?.toString() ?? 'mediastore',
    destTreeUri: m['destTreeUri']?.toString() ?? '',
    state: JournalState.values.firstWhere(
      (e) => e.name == m['state'],
      orElse: () => JournalState.done,
    ),
    counted: (m['counted'] as num?)?.toInt() ?? 0,
    items: ((m['items'] as List?) ?? [])
        .map((e) => UndoItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

/// 보관 정책: 최근 5회 또는 30일 중 먼저 오는 쪽 (휴지통 보관 기간).
List<OrganizeJournal> pruneJournals(
  List<OrganizeJournal> journals, {
  required int nowMs,
  int maxRuns = 5,
  int maxAgeMs = 30 * 24 * 60 * 60 * 1000,
}) {
  final sorted = [...journals]..sort((a, b) => b.atMs.compareTo(a.atMs));
  // U-4: 되돌릴 것이 없는 기록(전부 재사용·완료)은 보관 칸을 차지하지
  // 않게 제외한다. 같은 사진 재실행이 실제 기록을 밀어내지 않는다.
  return sorted
      .where((j) => nowMs - j.atMs <= maxAgeMs && j.hasPending)
      .take(maxRuns)
      .toList();
}

/// 스택 규칙: 가장 최근 정리 중 아직 되돌릴 항목이 남은 것만 대상.
/// 재설치·패키지 불일치 기록은 건너뛴다.
OrganizeJournal? latestUndoable(
  List<OrganizeJournal> journals, {
  required String pkg,
  required int installTimeMs,
}) {
  final sorted = [...journals]..sort((a, b) => b.atMs.compareTo(a.atMs));
  for (final j in sorted) {
    if (!j.visibleFor(pkg: pkg, installTimeMs: installTimeMs)) continue;
    if (j.hasPending) return j;
  }
  return null;
}

/// 복사본 확인 결과 (지우기 전 반드시 확인).
enum CopyCheck {
  /// 기록과 같은 파일. 지워도 된다.
  same,

  /// 파일이 없음 (사용자가 지웠거나 옮김). 건너뜀.
  missing,

  /// 크기·해시가 다름 (편집됨). 지우지 않고 남김.
  edited,

  /// 권한 부족·조회 오류로 파일이 있는지 알 수 없음.
  /// 없는 것으로 단정해 기록을 완료 처리하면 폴더가 그대로 남는데도
  /// 다시 복구할 수 없게 되므로, 실패로 남겨 재시도하게 한다.
  unknown,
}

/// 크기·수정일이 기록과 같으면 해시 없이 같은 파일로 본다.
/// 다르면 해시를 다시 계산해 비교한다 ([actualSha256]이 null이면
/// 아직 해시를 안 구한 상태라 edited로 단정하지 않는다).
CopyCheck checkCopy({
  required UndoItem item,
  required bool? exists,
  required int actualSize,
  required int actualModifiedMs,
  String? actualSha256,
}) {
  if (exists == null) return CopyCheck.unknown;
  if (!exists) return CopyCheck.missing;
  if (item.copySize > 0 && actualSize != item.copySize) {
    // 크기가 다르면 해시까지 볼 필요 없이 편집된 것이다.
    return CopyCheck.edited;
  }
  if (item.copyModifiedMs > 0 &&
      actualModifiedMs > 0 &&
      actualModifiedMs == item.copyModifiedMs) {
    return CopyCheck.same;
  }
  if (actualSha256 != null && item.copySha256.isNotEmpty) {
    return actualSha256 == item.copySha256
        ? CopyCheck.same
        : CopyCheck.edited;
  }
  // 수정일만 다르고 해시를 아직 모르면, 호출자가 해시를 구해 다시 판정한다.
  return CopyCheck.same;
}

/// 해시 확인이 필요한지 (크기는 같지만 수정일이 다를 때).
bool needsHashCheck({
  required UndoItem item,
  required int actualSize,
  required int actualModifiedMs,
}) {
  if (item.copySize > 0 && actualSize != item.copySize) return false;
  if (item.copyModifiedMs <= 0 || actualModifiedMs <= 0) {
    return item.copySha256.isNotEmpty;
  }
  return actualModifiedMs != item.copyModifiedMs &&
      item.copySha256.isNotEmpty;
}

/// 이동 원복에서 원본을 어떻게 되살릴지.
enum OrigRestorePlan {
  /// 원본이 남아 있어 복사본만 지우면 된다.
  copyOnly,

  /// 휴지통에서 복원 시도.
  trashRestore,

  /// 휴지통에 없거나 영구 삭제됨. 복사본을 원래 위치로 다시 복사.
  recopy,
}

OrigRestorePlan planOrigRestore({
  required UndoItem item,
  required bool origInTrash,
  required bool origExistsOutsideTrash,
}) {
  if (item.origResult == OrigResult.kept) return OrigRestorePlan.copyOnly;
  if (origExistsOutsideTrash) {
    // 사용자가 갤러리 휴지통에서 이미 직접 복원한 경우.
    return OrigRestorePlan.copyOnly;
  }
  if ((item.origResult == OrigResult.trashed ||
          item.origResult == OrigResult.unknown) &&
      origInTrash) {
    return OrigRestorePlan.trashRestore;
  }
  return OrigRestorePlan.recopy;
}

/// 다시 복사할 원래 위치 RELATIVE_PATH.
/// 원래 경로를 알면 그대로, 모르면 같은 이름 앨범(Pictures/앨범명)으로.
/// 반환: (경로, 원래 위치 그대로인지)
(String, bool) recopyRelPath(UndoItem item) {
  final rel = item.origRel.trim();
  if (rel.isNotEmpty) {
    return (rel.endsWith('/') ? rel.substring(0, rel.length - 1) : rel, true);
  }
  final album = item.origAlbumName.trim();
  if (album.isNotEmpty) return ('Pictures/$album', false);
  return ('Pictures', false);
}

/// 되돌리기 결과 집계.
class UndoSummary {
  int removedCopies = 0;
  int restoredOriginals = 0;
  int restoredAsNewFiles = 0;
  int skippedEdited = 0;
  int skippedMissing = 0;

  /// 원본이 휴지통 밖에 없어 남긴 복사본 (U-1).
  int keptNoOriginal = 0;

  /// 만든 기록이 보관 기간을 지나 없어 남긴 복사본 (#42).
  int keptNoCreator = 0;

  /// 권한·조회 오류로 확인이 안 돼 남긴 복사본 (재시도 가능).
  int keptUnknown = 0;

  /// 표지까지 지워 폴더가 비워진 수.
  int cleanedFolders = 0;
  int failed = 0;
  bool consentRefused = false;
  bool cancelled = false;

  int get total =>
      removedCopies + skippedEdited + skippedMissing + failed;
}

/// 앱 재시작 후에도 보여 줄 기록 목록 (최신순).
/// 저널 파일은 noBackupFilesDir에 저장되고 앱 시작 시 다시 읽으므로,
/// 앱을 껐다 켜도 최근 5회·30일 기록이 그대로 남는다.
List<OrganizeJournal> visibleJournals(
  List<OrganizeJournal> journals, {
  required String pkg,
  required int installTimeMs,
}) {
  final sorted = [...journals]..sort((a, b) => b.atMs.compareTo(a.atMs));
  return sorted
      .where((j) => j.visibleFor(pkg: pkg, installTimeMs: installTimeMs))
      .toList();
}

/// 이 기록을 지금 되돌릴 수 있는지. 스택 규칙상 가장 최근의
/// 미완료 정리만 가능하다. 오래된 기록은 최신 기록을 먼저
/// 되돌린 뒤에야 대상이 된다 (같은 파일이 여러 기록에 겹칠 때
/// 순서가 꼬이는 것을 막는다).
bool isUndoableNow(
  List<OrganizeJournal> journals,
  OrganizeJournal journal, {
  required String pkg,
  required int installTimeMs,
}) =>
    latestUndoable(journals, pkg: pkg, installTimeMs: installTimeMs)?.runId ==
    journal.runId;

/// 되돌릴 수 있는 항목을 폴더(copyRel)별로 센다. 폴더 선택 복구용.
Map<String, int> undoableFolderCounts(OrganizeJournal journal) {
  final counts = <String, int>{};
  for (final item in journal.items.where((e) => e.undoable)) {
    counts[item.copyRel] = (counts[item.copyRel] ?? 0) + 1;
  }
  return counts;
}

/// 선택한 폴더들의 되돌릴 항목만 고른다. [folders]가 null이면 전체.
/// 선택만으로는 기록 상태를 바꾸지 않는다 (확인 창 취소 시 무변경).
List<UndoItem> undoableItemsInFolders(
  OrganizeJournal journal,
  Set<String>? folders,
) => journal.items
    .where((e) => e.undoable && (folders == null || folders.contains(e.copyRel)))
    .toList();

/// 원본의 현재 상태 (되돌리기 조회 결과).
enum OrigState { present, inTrash, missing, unknown }

/// 복사본 파일 하나에 걸린 모든 기록 항목 (#42 파일 단위 판정).
/// 나중 정리가 앞 정리의 복사본을 재사용해도 같은 copyUri로 묶이므로,
/// 기록 순서(스택) 없이 폴더 단위 원복이 안전하다.
class FileUndoGroup {
  FileUndoGroup(this.copyUri, this.copyRel);
  final String copyUri;
  final String copyRel;
  final refs = <(OrganizeJournal, UndoItem)>[];

  bool get hasCreator => refs.any((r) => r.$2.created);
  UndoItem? get creator {
    for (final r in refs) {
      if (r.$2.created) return r.$2;
    }
    return null;
  }

  /// 복사본 확인(크기·해시)에 쓸 기준 항목.
  UndoItem get checkItem => creator ?? refs.first.$2;

  Iterable<UndoItem> get origRestores =>
      refs.map((r) => r.$2).where((i) => i.needsOrigRestore);
}

/// 선택 폴더(null이면 전체)의 복사본 파일별로 모든 기록 항목을 묶는다.
List<FileUndoGroup> planFileUndo(
  List<OrganizeJournal> visible,
  Set<String>? folders,
) {
  final byUri = <String, FileUndoGroup>{};
  for (final j in visible) {
    for (final i in j.items) {
      if (!i.undoable) continue;
      if (folders != null && !folders.contains(i.copyRel)) continue;
      byUri
          .putIfAbsent(i.copyUri, () => FileUndoGroup(i.copyUri, i.copyRel))
          .refs
          .add((j, i));
    }
  }
  return byUri.values.toList();
}

/// 복사본을 지워도 되는지 (원본 복원 단계가 끝난 뒤 호출).
enum CopyDecision {
  delete,
  keepNoOriginal,
  keepNoCreator,
  keepEdited,
  alreadyGone,
  keepUnknown,
}

CopyDecision decideCopy({
  required FileUndoGroup group,
  required List<OrigState> origStatesAfterRestore,
  required CopyCheck copyCheck,
}) {
  if (copyCheck == CopyCheck.unknown) return CopyDecision.keepUnknown;
  if (copyCheck == CopyCheck.missing) return CopyDecision.alreadyGone;
  if (!group.hasCreator) return CopyDecision.keepNoCreator;
  // U-1: 원본이 하나라도 휴지통 밖에 있을 때만 지운다.
  if (!origStatesAfterRestore.contains(OrigState.present)) {
    return CopyDecision.keepNoOriginal;
  }
  if (copyCheck == CopyCheck.edited) return CopyDecision.keepEdited;
  return CopyDecision.delete;
}

/// 폴더 목록 화면용: 폴더별 복구 가능 파일 수와 원본 복원 수.
Map<String, ({int files, int origRestores})> folderUndoCounts(
  List<OrganizeJournal> visible,
) {
  final counts = <String, ({int files, int origRestores})>{};
  for (final g in planFileUndo(visible, null)) {
    final prev = counts[g.copyRel] ?? (files: 0, origRestores: 0);
    counts[g.copyRel] = (
      files: prev.files + 1,
      origRestores: prev.origRestores + g.origRestores.length,
    );
  }
  return counts;
}

/// 원본 삭제 시도 뒤 기록할 결과. 본 정리와 다시 지우기가 같은
/// 규칙을 쓴다 (N-2): 지워지지 않은 항목(동의 거절 등)은 unknown이
/// 아니라 kept로 남겨, 확인 창의 원본 복원 수가 부풀지 않게 한다.
/// unknown은 삭제 직전 저장(U-3) 전용이다.
OrigResult origResultAfterDelete({
  required bool trashed,
  required bool deleted,
}) => trashed
    ? OrigResult.trashed
    : deleted
    ? OrigResult.deleted
    : OrigResult.kept;

/// 되돌리기 확인 창 숫자 (N-2).
/// - createdFiles: 실제로 지울 수 있는, 만든 기록이 있는 파일만.
///   만든 기록이 없는 파일(keepNoCreator)과 지난번 남긴 파일은 제외.
/// - restoreOriginals: 원래 앨범으로 돌릴 원본 수.
({int createdFiles, int restoreOriginals}) undoConfirmCounts(
  List<FileUndoGroup> groups,
) => (
  createdFiles: groups.where((g) => g.hasCreator).length,
  restoreOriginals: groups.fold<int>(
    0,
    (sum, g) => sum + g.origRestores.length,
  ),
);

/// "지운 사진은 휴지통에 30일 보관" 안내가 맞는 경우인지 (N-2).
/// Android 11(sdk 30) 이상 + 전부 기본 사진 폴더(mediastore)일 때만.
/// Android 10·SAF 지정 폴더는 바로 지우므로 다른 문구를 쓴다.
bool undoTrashNoteApplies({
  required int sdk,
  required List<FileUndoGroup> groups,
}) =>
    sdk >= 30 &&
    groups.every(
      (g) => g.refs.every((r) => r.$1.destKind == 'mediastore'),
    );
