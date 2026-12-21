import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

void main() {
  test('정리 완료 판정', () {
    expect(
      isOrganizeFullyComplete(
        cancelled: false,
        failed: 0,
        deleteFailed: 0,
        coverFailed: 0,
      ),
      isTrue,
    );
    expect(
      isOrganizeFullyComplete(
        cancelled: true,
        failed: 0,
        deleteFailed: 0,
        coverFailed: 0,
      ),
      isFalse,
    );
    expect(
      isOrganizeFullyComplete(
        cancelled: false,
        failed: 1,
        deleteFailed: 0,
        coverFailed: 0,
      ),
      isFalse,
    );
  });

  testWidgets('사라진 앨범 ID만 남아 있으면 선택 0개·버튼 비활성', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AlbumPickerPage(
          albums: const [
            {
              'id': 'a1',
              'name': 'Album1',
              'count': 10,
              'videoCount': 0,
              'coverUri': '',
              'relativePath': 'DCIM/Album1',
            },
          ],
          // 정리 완료 후 사라진 앨범 ID가 남은 상황
          initialSelected: const {'gone-album'},
          strings: const AppStrings('ko'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('앨범 0개로 정리하기'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('선택 없음으로 열면 버튼 비활성, 고르면 활성화', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AlbumPickerPage(
          albums: const [
            {
              'id': 'a1',
              'name': 'Album1',
              'count': 10,
              'videoCount': 0,
              'coverUri': '',
              'relativePath': 'DCIM/Album1',
            },
          ],
          initialSelected: const {},
          strings: const AppStrings('ko'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('앨범 0개로 정리하기'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('Album1'));
    await tester.pump();
    expect(find.text('앨범 1개로 정리하기'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });
}
