import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';
import 'package:travel_photo/strings.dart';

void main() {
  testWidgets('앨범 고르기 5열: 표지 정사각형 유지, 정리된 앨범은 테두리+범례', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final albums = <Map<String, dynamic>>[
      {
        'id': 'org',
        'name': '22.05_Switzerland',
        'count': 496,
        'videoCount': 9,
        'coverUri': '',
        'relativePath': 'Pictures/PinPiece/22.05_Switzerland',
      },
      for (var i = 0; i < 9; i++)
        {
          'id': 'a$i',
          'name': 'Album$i',
          'count': 100 + i,
          'videoCount': 0,
          'coverUri': '',
          'relativePath': 'DCIM/Album$i',
        },
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: AlbumPickerPage(
          albums: albums,
          initialSelected: const {},
          strings: const AppStrings('ko'),
        ),
      ),
    );
    await tester.pump();

    // 슬라이더를 가장 작은 크기(5열)로 이동
    final slider = find.byType(Slider);
    await tester.drag(slider, const Offset(-400, 0));
    await tester.pump();

    // 표지(ClipRRect)가 납작해지지 않고 정사각형 비율 유지
    final coverSize = tester.getSize(find.byType(ClipRRect).first);
    expect(coverSize.width, greaterThan(40));
    expect(coverSize.height / coverSize.width, closeTo(1.0, 0.05));

    // 체크 배지가 셀 크기에 맞게 축소 (반지름 13 고정 아님)
    final badge = tester.widget<CircleAvatar>(find.byType(CircleAvatar).first);
    expect(badge.radius, lessThan(13));

    // "정리된 앨범" 글자 표기 없음, 테두리와 범례로 표시
    expect(find.text('정리된 앨범'), findsNothing);
    expect(
      find.byKey(const ValueKey('organized-album-border-org')),
      findsOneWidget,
    );
    expect(find.text('테두리 표시 = 정리된 앨범'), findsOneWidget);
    final borderBox = tester.widget<Container>(
      find.byKey(const ValueKey('organized-album-border-org')),
    );
    final deco = borderBox.decoration! as BoxDecoration;
    expect((deco.border! as Border).top.color, kSkins[0].accentDeep);
    // 화면 읽기 라벨로도 정리된 앨범임을 알 수 있다 (A-1 #48)
    expect(find.bySemanticsLabel(RegExp(r'22\.05_Switzerland.*정리된 앨범')), findsOneWidget);
  });
}
