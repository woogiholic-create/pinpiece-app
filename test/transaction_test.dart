// 이동 트랜잭션 안전 테스트 (제롱 명세 검토 P0 반영).
// 복사→해시 검증→확정 중 중단돼도 중복/유실이 없어야 한다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/organize_tx.dart';

void main() {
  late Directory tmp;
  late Directory srcDir;
  late Directory destDir;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('pinpiece_tx_test');
    srcDir = await Directory('${tmp.path}/src').create();
    destDir = await Directory('${tmp.path}/dest').create();
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Future<File> makeSource(String name, List<int> bytes) async {
    final f = File('${srcDir.path}/$name');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  Future<List<String>> destNames() async =>
      (await destDir.list().toList())
          .map((e) => e.path.split('/').last)
          .toList()
        ..sort();

  group('SHA-256 자체 구현 검증 (표준 벡터)', () {
    test('빈 입력 / abc / 긴 입력 / 청크 분할', () {
      expect(
        sha256OfBytes([]),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256OfBytes(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        sha256OfBytes(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
      // 1MB를 잘게 나눠 넣어도 같은 해시
      final data = List.generate(1024 * 1024, (i) => i % 251);
      final whole = sha256OfBytes(data);
      final h = Sha256();
      for (var i = 0; i < data.length; i += 7777) {
        h.add(data.sublist(i, (i + 7777).clamp(0, data.length)));
      }
      expect(h.digestHex(), whole);
    });
  });

  group('검증 복사', () {
    test('정상 복사: 내용·해시 동일, 임시 파일 안 남음, 원본 그대로', () async {
      final bytes = List.generate(300000, (i) => (i * 31) % 256);
      final src = await makeSource('IMG_0001.jpg', bytes);
      final dest = await copyFileVerified(
        source: src,
        destDir: destDir,
        name: 'IMG_0001.jpg',
      );
      expect(await dest.readAsBytes(), bytes);
      expect(await sha256OfFile(dest), sha256OfBytes(bytes));
      expect(await destNames(), ['IMG_0001.jpg']);
      expect(await src.exists(), isTrue);
    });

    test('동일 파일명 충돌: 덮어쓰지 않고 (1), (2) 리네이밍', () async {
      final a = await makeSource('a/IMG_0001.jpg'.split('/').last, [1, 1, 1]);
      await File('${destDir.path}/IMG_0001.jpg').writeAsBytes([9, 9, 9]);
      final first = await copyFileVerified(
        source: a,
        destDir: destDir,
        name: 'IMG_0001.jpg',
      );
      expect(first.path.endsWith('IMG_0001 (1).jpg'), isTrue);
      // 기존 파일 내용 무손상
      expect(await File('${destDir.path}/IMG_0001.jpg').readAsBytes(), [
        9,
        9,
        9,
      ]);
      final second = await copyFileVerified(
        source: a,
        destDir: destDir,
        name: 'IMG_0001.jpg',
      );
      expect(second.path.endsWith('IMG_0001 (2).jpg'), isTrue);
      expect(await destNames(), [
        'IMG_0001 (1).jpg',
        'IMG_0001 (2).jpg',
        'IMG_0001.jpg',
      ]);
    });

    test('복사 중 중단(스트림 오류): 최종 파일 없음, 임시 파일 없음, 원본 그대로', () async {
      final src = await makeSource('IMG_0002.jpg', [1, 2, 3]);
      Stream<List<int>> broken() async* {
        yield List.filled(100000, 7);
        throw StateError('강제 종료 흉내');
      }

      await expectLater(
        copyStreamVerified(
          source: broken(),
          destDir: destDir,
          name: 'IMG_0002.jpg',
        ),
        throwsStateError,
      );
      expect(await destNames(), isEmpty);
      expect(await src.readAsBytes(), [1, 2, 3]);
    });

    test('해시 불일치면 확정하지 않음 (원본 삭제 금지 신호)', () async {
      await expectLater(
        copyStreamVerified(
          source: Stream.value([1, 2, 3]),
          destDir: destDir,
          name: 'x.jpg',
          expectedSha256: sha256OfBytes([9, 9, 9]),
        ),
        throwsA(isA<CopyVerifyException>()),
      );
      expect(await destNames(), isEmpty);
    });

    test('용량 부족 흉내: StorageFull, 부분 파일 안 남음', () async {
      final src = await makeSource('big.mp4', List.filled(500000, 3));
      await expectLater(
        copyFileVerified(
          source: src,
          destDir: destDir,
          name: 'big.mp4',
          maxBytes: 100000,
        ),
        throwsA(isA<StorageFullException>()),
      );
      expect(await destNames(), isEmpty);
      expect(await src.exists(), isTrue);
    });

    test('강제 종료 잔재 임시 파일만 정리, 최종 파일은 보존', () async {
      await File('${destDir.path}/.IMG_1.jpg$kTempSuffix').writeAsBytes([1]);
      final sub = await Directory('${destDir.path}/독일').create();
      await File('${sub.path}/.IMG_2.jpg$kTempSuffix').writeAsBytes([1]);
      await File('${destDir.path}/IMG_1.jpg').writeAsBytes([2]);
      final removed = await cleanupStaleTemps(destDir);
      expect(removed, 2);
      expect(await File('${destDir.path}/IMG_1.jpg').exists(), isTrue);
      expect(await destNames(), ['IMG_1.jpg', '독일']);
    });
  });

  group('배치 안전 중단', () {
    test('용량 부족이면 즉시 중단: 뒤 파일은 시도조차 안 함', () async {
      final attempted = <int>[];
      final result = await runOrganizeBatch<int>(
        [1, 2, 3, 4, 5],
        copyOne: (i) async {
          attempted.add(i);
          if (i == 3) throw const StorageFullException();
          return false;
        },
      );
      expect(attempted, [1, 2, 3]);
      expect(result.done, [1, 2]); // 삭제 대상은 검증 끝난 것만
      expect(result.storageFull, isTrue);
      expect(result.remaining, 2);
    });

    test('ENOSPC 문구 오류도 용량 부족으로 중단', () async {
      final result = await runOrganizeBatch<int>(
        [1, 2, 3],
        copyOne: (i) async {
          if (i == 2) {
            throw const FileSystemException('No space left on device');
          }
          return false;
        },
      );
      expect(result.done, [1]);
      expect(result.storageFull, isTrue);
    });

    test('일반 실패는 그 파일만 실패하고 계속 진행', () async {
      final result = await runOrganizeBatch<int>(
        [1, 2, 3],
        copyOne: (i) async {
          if (i == 2) throw StateError('읽기 실패');
          return false;
        },
      );
      expect(result.done, [1, 3]);
      expect(result.failures.length, 1);
      expect(result.storageFull, isFalse);
    });

    test('취소하면 그 자리에서 멈춤, 완료분만 done', () async {
      var cancel = false;
      final result = await runOrganizeBatch<int>(
        [1, 2, 3, 4],
        isCancelled: () => cancel,
        copyOne: (i) async {
          if (i == 2) cancel = true;
          return false;
        },
      );
      expect(result.done, [1, 2]);
      expect(result.cancelled, isTrue);
      expect(result.remaining, 2);
    });

    test('이동 시나리오: 검증 끝난 것만 원본 삭제 대상', () async {
      // 파일 3개 중 2번째가 용량 부족 → 1번째만 삭제 가능, 2·3 원본 보존
      final sources = <File>[];
      for (var i = 1; i <= 3; i++) {
        sources.add(
          await makeSource('IMG_000$i.jpg', List.filled(1000 * i, i)),
        );
      }
      final result = await runOrganizeBatch<File>(
        sources,
        copyOne: (f) async {
          await copyFileVerified(
            source: f,
            destDir: destDir,
            name: f.path.split('/').last,
            maxBytes: f.path.contains('0002') ? 10 : null,
          );
          return false;
        },
      );
      expect(result.done.length, 1);
      expect(result.storageFull, isTrue);
      // 삭제 단계는 done만 지운다고 가정
      for (final f in result.done) {
        await f.delete();
      }
      expect(await sources[0].exists(), isFalse);
      expect(await sources[1].exists(), isTrue);
      expect(await sources[2].exists(), isTrue);
      expect(await destNames(), ['IMG_0001.jpg']);
    });
  });

  group('용량 사전 확인', () {
    test('부족하면 시작 안 함, 모르면 통과, 여유분 고려', () {
      expect(hasEnoughSpace(availableBytes: 100, neededBytes: 1000), isFalse);
      expect(hasEnoughSpace(availableBytes: null, neededBytes: 1000), isTrue);
      expect(
        hasEnoughSpace(
          availableBytes: 100 * 1024 * 1024,
          neededBytes: 10 * 1024 * 1024,
        ),
        isTrue,
      );
      // 딱 맞는 용량은 여유분이 없어 부족으로 본다
      expect(hasEnoughSpace(availableBytes: 1000, neededBytes: 1000), isFalse);
    });

    test('용량 부족 오류 판별', () {
      expect(isStorageFullError(const StorageFullException()), isTrue);
      expect(
        isStorageFullError(
          const FileSystemException(
            'write failed',
            'x',
            OSError('No space left on device', 28),
          ),
        ),
        isTrue,
      );
      expect(isStorageFullError(StateError('다른 오류')), isFalse);
    });
  });
}
