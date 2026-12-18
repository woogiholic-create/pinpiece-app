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
}) => UndoItem(
  name: name,
  copyUri: 'content://media/external/images/media/11',
  copyRel: copyRel,
  copySize: size,
  copySha256: sha,
  copyModifiedMs: modified,
  created: created,
  origUri: 'content://media/external/images/media/9',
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
}) => OrganizeJournal(
  runId: '$atMs-1',
  atMs: atMs,
  pkg: pkg,
  installTimeMs: install,
  sdk: 35,
  mode: mode,
  destKind: 'mediastore',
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
}
