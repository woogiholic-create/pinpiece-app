// #40 되돌리기: 기록 형식, 항목 판정, 스택, 보관 정책.
// 설계 문서 8장 단위 테스트 항목 대응.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/strings.dart';
import 'package:travel_photo/undo.dart';

UndoItem item({
  String name = 'IMG_1.jpg',
  bool created = true,
  OrigResult orig = OrigResult.kept,
  UndoItemState undo = UndoItemState.pending,
  int size = 1000,
  int modified = 5000,
  String sha = 'abc',
  String origRel = 'DCIM/Camera/',
  String album = 'Camera',
  String copyRel = 'Pictures/PinPiece/일본/오사카',
  String copyUri = 'content://media/external/images/media/11',
  String origUri = 'content://media/external/images/media/9',
  String? restoredUri,
}) => UndoItem(
  name: name,
  copyUri: copyUri,
  copyRel: copyRel,
  copySize: size,
  copySha256: sha,
  copyModifiedMs: modified,
  created: created,
  origUri: origUri,
  restoredUri: restoredUri,
  origRel: origRel,
  origAlbumName: album,
  origTakenMs: 1700000000000,
  isVideo: false,
  origResult: orig,
  undo: undo,
);

OrganizeJournal journal({
  int atMs = 1000,
  String mode = 'copy',
  List<UndoItem>? items,
  String pkg = 'app.travel.pinpiece',
  int install = 111,
  String destKind = 'mediastore',
}) => OrganizeJournal(
  runId: '$atMs-1',
  atMs: atMs,
  pkg: pkg,
  installTimeMs: install,
  sdk: 35,
  mode: mode,
  destKind: destKind,
  destTreeUri: '',
  items: items ?? [item()],
);

void main() {
  group('기록 형식', () {
    test('JSON 왕복으로 항목·상태가 유지된다', () {
      final j = journal(
        mode: 'move',
        items: [
          item(orig: OrigResult.trashed),
          item(name: 'b.jpg', created: false, undo: UndoItemState.done),
        ],
      );
      j.state = JournalState.done;
      j.counted = 1;
      final back = OrganizeJournal.fromJson(
        jsonDecode(jsonEncode(j.toJson())) as Map<String, dynamic>,
      );
      expect(back.mode, 'move');
      expect(back.state, JournalState.done);
      expect(back.counted, 1);
      expect(back.items.length, 2);
      expect(back.items[0].origResult, OrigResult.trashed);
      expect(back.items[1].created, isFalse);
      expect(back.items[1].undo, UndoItemState.done);
    });
  });

  group('되돌릴 항목 고르기 (설계 8장 단위)', () {
    test('created=false(alreadyExists 재사용)는 절대 대상이 아니다', () {
      final j = journal(items: [item(created: false)]);
      expect(j.pendingCount, 0);
      expect(j.hasPending, isFalse);
    });

    test('실패 항목은 재시도 대상, 완료·건너뜀은 제외', () {
      final j = journal(
        items: [
          item(undo: UndoItemState.failed),
          item(name: 'b.jpg', undo: UndoItemState.done),
          item(name: 'c.jpg', undo: UndoItemState.skippedEdited),
          item(name: 'd.jpg', undo: UndoItemState.skippedMissing),
        ],
      );
      expect(j.pendingCount, 1);
    });

    test('없는 파일은 건너뜀, 크기 다르면 편집으로 남김', () {
      expect(
        checkCopy(
          item: item(),
          exists: false,
          actualSize: 0,
          actualModifiedMs: 0,
        ),
        CopyCheck.missing,
      );
      expect(
        checkCopy(
          item: item(),
          exists: true,
          actualSize: 2000,
          actualModifiedMs: 5000,
        ),
        CopyCheck.edited,
      );
    });

    test('크기·수정일 같으면 같은 파일, 수정일만 다르면 해시로 판정', () {
      expect(
        checkCopy(
          item: item(),
          exists: true,
          actualSize: 1000,
          actualModifiedMs: 5000,
        ),
        CopyCheck.same,
      );
      expect(
        needsHashCheck(item: item(), actualSize: 1000, actualModifiedMs: 9000),
        isTrue,
      );
      expect(
        checkCopy(
          item: item(),
          exists: true,
          actualSize: 1000,
          actualModifiedMs: 9000,
          actualSha256: 'abc',
        ),
        CopyCheck.same,
      );
      expect(
        checkCopy(
          item: item(),
          exists: true,
          actualSize: 1000,
          actualModifiedMs: 9000,
          actualSha256: 'xyz',
        ),
        CopyCheck.edited,
      );
    });
  });

  group('이동 원복 계획', () {
    test('휴지통에 있으면 복원, 비워졌으면 다시 복사', () {
      final trashed = item(orig: OrigResult.trashed);
      expect(
        planOrigRestore(
          item: trashed,
          origInTrash: true,
          origExistsOutsideTrash: false,
        ),
        OrigRestorePlan.trashRestore,
      );
      expect(
        planOrigRestore(
          item: trashed,
          origInTrash: false,
          origExistsOutsideTrash: false,
        ),
        OrigRestorePlan.recopy,
      );
    });

    test('사용자가 이미 복원했거나 원본이 남아 있으면 복사본만 삭제', () {
      expect(
        planOrigRestore(
          item: item(orig: OrigResult.trashed),
          origInTrash: false,
          origExistsOutsideTrash: true,
        ),
        OrigRestorePlan.copyOnly,
      );
      expect(
        planOrigRestore(
          item: item(orig: OrigResult.kept),
          origInTrash: false,
          origExistsOutsideTrash: true,
        ),
        OrigRestorePlan.copyOnly,
      );
    });

    test('영구 삭제였던 원본은 다시 복사, 원래 경로 우선', () {
      expect(
        planOrigRestore(
          item: item(orig: OrigResult.deleted),
          origInTrash: false,
          origExistsOutsideTrash: false,
        ),
        OrigRestorePlan.recopy,
      );
      expect(recopyRelPath(item()), ('DCIM/Camera', true));
      expect(recopyRelPath(item(origRel: '')), ('Pictures/Camera', false));
      expect(
        recopyRelPath(item(origRel: '', album: '')),
        ('Pictures', false),
      );
    });
  });

  group('스택·보관·재설치', () {
    test('최신 정리부터만 되돌린다', () {
      final old = journal(atMs: 1000);
      final newer = journal(atMs: 2000);
      expect(
        latestUndoable([old, newer], pkg: 'app.travel.pinpiece', installTimeMs: 111),
        same(newer),
      );
      newer.items[0].undo = UndoItemState.done;
      expect(
        latestUndoable([old, newer], pkg: 'app.travel.pinpiece', installTimeMs: 111),
        same(old),
      );
    });

    test('재설치·패키지 다르면 숨긴다', () {
      final j = journal();
      expect(
        latestUndoable([j], pkg: 'app.travel.pinpiece', installTimeMs: 222),
        isNull,
      );
      expect(
        latestUndoable([j], pkg: 'app.pinpiece', installTimeMs: 111),
        isNull,
      );
    });

    test('최근 5회·30일 보관', () {
      final now = 100 * 24 * 60 * 60 * 1000;
      final list = [
        for (var i = 0; i < 7; i++) journal(atMs: now - i * 1000),
        journal(atMs: now - 31 * 24 * 60 * 60 * 1000),
      ];
      final kept = pruneJournals(list, nowMs: now);
      expect(kept.length, 5);
      expect(kept.first.atMs, now);
    });
  });

  group('문구 ko/en/ja', () {
    test('되돌리기 문구가 세 언어 모두 있다', () {
      for (final lang in AppStrings.supported) {
        final s = AppStrings(lang);
        expect(s.undoLast, isNotEmpty);
        expect(s.undoConfirmBody(10, 10, true), contains('10'));
        expect(s.undoConfirmBody(10, 0, false), contains('10'));
        expect(
          s.undoResultBody(
            removed: 8,
            restored: 8,
            restoredNew: 2,
            edited: 1,
            missing: 1,
            failed: 1,
          ),
          contains('8'),
        );
        expect(s.undoFreeNote, isNotEmpty);
        expect(s.undoHistory, isNotEmpty);
        expect(s.undoPickFolders, isNotEmpty);
        expect(s.undoLatestOnlyNote, isNotEmpty);
      }
    });
  });

  group('재시작 후 복구·폴더 선택 복구 (0.5.30)', () {
    test('저널을 파일로 저장했다 다시 읽어도 기록과 복구 대상이 남는다', () {
      // 앱 재시작 시뮬레이션: JSON 직렬화 → 새 객체로 복원.
      final swiss = journal(
        atMs: 1000,
        mode: 'move',
        items: [
          item(
            name: 'a.jpg',
            orig: OrigResult.trashed,
            copyRel: 'Pictures/PinPiece/스위스',
          ),
        ],
      );
      final usa = journal(
        atMs: 2000,
        items: [item(name: 'b.jpg', copyRel: 'Pictures/PinPiece/USA')],
      );
      final reloaded = [swiss, usa]
          .map(
            (j) => OrganizeJournal.fromJson(
              jsonDecode(jsonEncode(j.toJson())) as Map<String, dynamic>,
            ),
          )
          .toList();
      final visible = visibleJournals(
        reloaded,
        pkg: 'app.travel.pinpiece',
        installTimeMs: 111,
      );
      expect(visible.length, 2);
      expect(visible.first.runId, usa.runId);
      // 최신(USA)만 지금 복구 가능, 스위스는 차례 대기.
      expect(
        isUndoableNow(
          reloaded,
          visible.first,
          pkg: 'app.travel.pinpiece',
          installTimeMs: 111,
        ),
        isTrue,
      );
      expect(
        isUndoableNow(
          reloaded,
          visible.last,
          pkg: 'app.travel.pinpiece',
          installTimeMs: 111,
        ),
        isFalse,
      );
      // USA 복구 완료 후에는 스위스가 대상이 된다.
      visible.first.items[0].undo = UndoItemState.done;
      expect(
        isUndoableNow(
          reloaded,
          visible.last,
          pkg: 'app.travel.pinpiece',
          installTimeMs: 111,
        ),
        isTrue,
      );
    });

    test('폴더를 골라 그 폴더 항목만 복구 대상으로 삼는다', () {
      final j = journal(
        items: [
          item(name: 'a.jpg', copyRel: 'Pictures/PinPiece/스위스'),
          item(name: 'b.jpg', copyRel: 'Pictures/PinPiece/스위스'),
          item(name: 'c.jpg', copyRel: 'Pictures/PinPiece/USA'),
          item(
            name: 'd.jpg',
            copyRel: 'Pictures/PinPiece/USA',
            created: false,
          ),
        ],
      );
      expect(undoableFolderCounts(j), {
        'Pictures/PinPiece/스위스': 2,
        'Pictures/PinPiece/USA': 1,
      });
      final picked = undoableItemsInFolders(j, {'Pictures/PinPiece/스위스'});
      expect(picked.map((e) => e.name), ['a.jpg', 'b.jpg']);
      expect(undoableItemsInFolders(j, null).length, 3);
    });

    test('폴더 선택·확인 취소는 기록 상태를 바꾸지 않는다', () {
      final j = journal(
        items: [
          item(name: 'a.jpg', copyRel: 'Pictures/PinPiece/스위스'),
          item(name: 'b.jpg', copyRel: 'Pictures/PinPiece/USA'),
        ],
      );
      // 선택만 하고 취소한 상황: 조회 함수들은 상태를 건드리지 않는다.
      undoableFolderCounts(j);
      undoableItemsInFolders(j, {'Pictures/PinPiece/스위스'});
      expect(j.items.every((e) => e.undo == UndoItemState.pending), isTrue);
      expect(j.state, JournalState.running);
      expect(j.pendingCount, 2);
    });

    test('폴더 일부만 복구하면 나머지는 다음 복구 대상으로 남는다', () {
      final j = journal(
        items: [
          item(name: 'a.jpg', copyRel: 'Pictures/PinPiece/스위스'),
          item(name: 'b.jpg', copyRel: 'Pictures/PinPiece/USA'),
        ],
      );
      for (final e in undoableItemsInFolders(j, {
        'Pictures/PinPiece/스위스',
      })) {
        e.undo = UndoItemState.done;
      }
      expect(j.hasPending, isTrue);
      expect(undoableFolderCounts(j), {'Pictures/PinPiece/USA': 1});
    });
  });

  group('#41·#42 파일 단위 판정', () {
    test('U-2: 재사용(created=false) 이동 항목도 원본 복원 대상', () {
      final j = journal(
        mode: 'move',
        items: [item(created: false, orig: OrigResult.trashed)],
      );
      expect(j.items[0].needsCopyDelete, isFalse);
      expect(j.items[0].needsOrigRestore, isTrue);
      expect(j.pendingCount, 1);
    });

    test('U-3: unknown 원본은 휴지통이면 복원, 밖에 있으면 복사본만 삭제', () {
      final u = item(orig: OrigResult.unknown);
      expect(
        planOrigRestore(
          item: u,
          origInTrash: true,
          origExistsOutsideTrash: false,
        ),
        OrigRestorePlan.trashRestore,
      );
      expect(
        planOrigRestore(
          item: u,
          origInTrash: false,
          origExistsOutsideTrash: true,
        ),
        OrigRestorePlan.copyOnly,
      );
      expect(
        planOrigRestore(
          item: u,
          origInTrash: false,
          origExistsOutsideTrash: false,
        ),
        OrigRestorePlan.recopy,
      );
    });

    test('U-4: 되돌릴 것 없는 기록은 보관 칸을 차지하지 않는다', () {
      final now = 100 * 24 * 60 * 60 * 1000;
      final empty = [
        for (var i = 0; i < 6; i++)
          journal(atMs: now - i, items: [item(created: false)]),
      ];
      final real = journal(atMs: now - 1000);
      final kept = pruneJournals([...empty, real], nowMs: now);
      expect(kept.map((j) => j.runId), [real.runId]);
    });

    test('복사 A + 같은 사진 이동 B는 한 그룹, B가 원본 복원 대상', () {
      final a = journal(atMs: 1000, items: [item(name: 'a.jpg')]);
      final b = journal(
        atMs: 2000,
        mode: 'move',
        items: [item(name: 'a.jpg', created: false, orig: OrigResult.trashed)],
      );
      final groups = planFileUndo([a, b], null);
      expect(groups.length, 1);
      expect(groups[0].hasCreator, isTrue);
      expect(groups[0].origRestores.length, 1);
      expect(groups[0].refs.length, 2);
    });

    test('U-1: 원본이 휴지통에만 있으면 복사본을 남기고, 밖에 있으면 지운다', () {
      final a = journal(items: [item()]);
      final g = planFileUndo([a], null).single;
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.inTrash],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.keepNoOriginal,
      );
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.missing],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.keepNoOriginal,
      );
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.present],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.delete,
      );
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.present],
          copyCheck: CopyCheck.edited,
        ),
        CopyDecision.keepEdited,
      );
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.present],
          copyCheck: CopyCheck.missing,
        ),
        CopyDecision.alreadyGone,
      );
    });

    test('조회 오류(권한 부족)는 없음이 아니다: keepUnknown으로 재시도 가능', () {
      final a = journal(items: [item()]);
      final g = planFileUndo([a], null).single;
      // 복사본 조회 자체가 실패하면 alreadyGone(완료)이 아니라 남긴다.
      expect(
        checkCopy(
          item: item(),
          exists: null,
          actualSize: 0,
          actualModifiedMs: 0,
        ),
        CopyCheck.unknown,
      );
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.present],
          copyCheck: CopyCheck.unknown,
        ),
        CopyDecision.keepUnknown,
      );
      // 원본 조회 실패(unknown)면 복사본을 지우지 않는다.
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.unknown],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.keepNoOriginal,
      );
    });

    test('만든 기록이 없으면 복사본을 남긴다 (keepNoCreator)', () {
      final b = journal(
        mode: 'move',
        items: [item(created: false, orig: OrigResult.trashed)],
      );
      final g = planFileUndo([b], null).single;
      expect(g.hasCreator, isFalse);
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.present],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.keepNoCreator,
      );
    });

    test('폴더 필터: 선택 안 한 폴더 항목은 그룹에 없고, 오래된 폴더만 골라도 된다', () {
      final old = journal(
        atMs: 1000,
        items: [item(name: 'a.jpg', copyRel: 'Pictures/PinPiece/스위스')],
      );
      final newer = journal(
        atMs: 2000,
        items: [
          item(
            name: 'b.jpg',
            copyRel: 'Pictures/PinPiece/USA',
            copyUri: 'content://media/external/images/media/22',
          ),
        ],
      );
      final groups = planFileUndo([old, newer], {'Pictures/PinPiece/스위스'});
      expect(groups.length, 1);
      expect(groups.single.copyRel, 'Pictures/PinPiece/스위스');
      expect(folderUndoCounts([old, newer]), {
        'Pictures/PinPiece/스위스': (files: 1, origRestores: 0),
        'Pictures/PinPiece/USA': (files: 1, origRestores: 0),
      });
    });

    test('통합 순서: 복사 → 같은 사진 이동 → 오래된 폴더 복구 판정', () {
      // 복사 기록 A(created, 원본 kept) 뒤 이동 기록 B(재사용, 원본 trashed).
      final a = journal(
        atMs: 1000,
        items: [item(copyRel: 'Pictures/PinPiece/스위스')],
      );
      final b = journal(
        atMs: 2000,
        mode: 'move',
        items: [
          item(
            created: false,
            orig: OrigResult.trashed,
            copyRel: 'Pictures/PinPiece/스위스',
          ),
        ],
      );
      final g = planFileUndo([a, b], {'Pictures/PinPiece/스위스'}).single;
      // 원본 복원 전(휴지통)에는 복사본을 지우면 안 된다.
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.present, OrigState.inTrash],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.delete,
      );
      // A의 원본은 밖에 있으므로 present가 있어 삭제 가능하지만,
      // 실제 실행은 B 원본 복원을 먼저 한다 (origRestores에 B 포함).
      expect(g.origRestores.single.origResult, OrigResult.trashed);
    });
  });

  group('#43 N-1 다시 복사한 원본 URI 기록', () {
    test('deleted 항목 recopy 후 restoredUri 조회 present → decideCopy delete', () {
      // Android 10 이동 정리: 원본 영구 삭제(deleted)라 되돌리기는
      // 복사본에서 원본을 새 파일로 다시 만든다 (recopy).
      final it = item(orig: OrigResult.deleted);
      final j = journal(mode: 'move', items: [it]);
      final g = planFileUndo([j], null).single;
      expect(
        planOrigRestore(
          item: it,
          origInTrash: false,
          origExistsOutsideTrash: false,
        ),
        OrigRestorePlan.recopy,
      );
      // recopy 전: 옛 origUri 조회는 missing이라 복사본을 남긴다.
      expect(it.effectiveOrigUri, it.origUri);
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.missing],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.keepNoOriginal,
      );
      // recopy 성공: main.dart가 새 URI를 기록한다.
      it.restoredUri = 'content://media/external/images/media/99';
      it.origResult = OrigResult.kept;
      it.restoredAsNewFile = true;
      // 조회 대상이 새 원본으로 바뀌어 present → 복사본 삭제 가능.
      expect(it.effectiveOrigUri, 'content://media/external/images/media/99');
      expect(
        decideCopy(
          group: g,
          origStatesAfterRestore: [OrigState.present],
          copyCheck: CopyCheck.same,
        ),
        CopyDecision.delete,
      );
    });

    test('저널 JSON 왕복에 restoredUri가 남는다', () {
      final j = journal(
        mode: 'move',
        items: [
          item(
            restoredUri: 'content://media/external/images/media/99',
          ),
          item(name: 'b.jpg'),
        ],
      );
      j.items[0].restoredAsNewFile = true;
      final back = OrganizeJournal.fromJson(
        jsonDecode(jsonEncode(j.toJson())) as Map<String, dynamic>,
      );
      expect(
        back.items[0].restoredUri,
        'content://media/external/images/media/99',
      );
      expect(back.items[0].effectiveOrigUri, back.items[0].restoredUri);
      expect(back.items[0].restoredAsNewFile, isTrue);
      expect(back.items[1].restoredUri, isNull);
      expect(back.items[1].effectiveOrigUri, back.items[1].origUri);
    });

    test('restoredUri가 빈 문자열이면 옛 origUri로 조회한다', () {
      final it = item(restoredUri: '');
      expect(it.effectiveOrigUri, it.origUri);
    });
  });

  group('#43 N-2 확인 창 숫자·문구·다시 지우기', () {
    test('다시 지우기 거절(미삭제)은 unknown이 아니라 kept', () {
      expect(
        origResultAfterDelete(trashed: false, deleted: false),
        OrigResult.kept,
      );
      expect(
        origResultAfterDelete(trashed: true, deleted: true),
        OrigResult.trashed,
      );
      expect(
        origResultAfterDelete(trashed: false, deleted: true),
        OrigResult.deleted,
      );
    });

    test('확인 창 만든 사진 수는 hasCreator 그룹만 센다', () {
      final created = journal(atMs: 1000, items: [item(name: 'a.jpg')]);
      // 만든 기록이 없는 파일 (재사용만 있고 원본 복원 대상).
      final noCreator = journal(
        atMs: 2000,
        mode: 'move',
        items: [
          item(
            name: 'b.jpg',
            created: false,
            orig: OrigResult.trashed,
            copyUri: 'content://media/external/images/media/22',
          ),
        ],
      );
      final groups = planFileUndo([created, noCreator], null);
      expect(groups.length, 2);
      final counts = undoConfirmCounts(groups);
      expect(counts.createdFiles, 1);
      expect(counts.restoreOriginals, 1);
    });

    test('휴지통 30일 문구는 sdk≥30이고 전부 mediastore일 때만', () {
      final ms = planFileUndo([journal()], null);
      final saf = planFileUndo([journal(destKind: 'saf')], null);
      expect(undoTrashNoteApplies(sdk: 35, groups: ms), isTrue);
      expect(undoTrashNoteApplies(sdk: 30, groups: ms), isTrue);
      expect(undoTrashNoteApplies(sdk: 29, groups: ms), isFalse);
      expect(undoTrashNoteApplies(sdk: 35, groups: saf), isFalse);
      expect(undoTrashNoteApplies(sdk: 35, groups: [...ms, ...saf]), isFalse);
    });

    test('확인 창 문구: trash30 여부에 따라 마지막 문장이 바뀐다', () {
      final ko = AppStrings('ko');
      expect(
        ko.undoFolderConfirmBody('스위스', 3, 2, trash30: true),
        contains('휴지통에 30일 보관'),
      );
      final noTrash = ko.undoFolderConfirmBody('스위스', 3, 2, trash30: false);
      expect(noTrash, contains('지운 사진은 되살릴 수 없어요. 원본이 있는 것만 지워요.'));
      expect(noTrash, isNot(contains('30일')));
      for (final lang in AppStrings.supported) {
        final s = AppStrings(lang);
        expect(s.undoFolderConfirmBody('X', 1, 1, trash30: true), isNotEmpty);
        expect(s.undoFolderConfirmBody('X', 1, 1, trash30: false), isNotEmpty);
      }
    });
  });
}
