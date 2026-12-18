import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

void main() {
  testWidgets('PinPiece home renders', (WidgetTester tester) async {
    await tester.pumpWidget(const TravelPhotoApp());
    expect(find.text('PinPiece'), findsWidgets);
  });

  group('정리 실행 버튼 완료 상태', () {
    testWidgets('활성 상태에서는 눌리고, 완료 상태에서는 비활성 + 정리 완료 표시', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GradientActionButton(
              onPressed: () => taps++,
              icon: Icons.auto_awesome,
              label: '이대로 정리 실행 (3)',
            ),
          ),
        ),
      );
      await tester.tap(find.text('이대로 정리 실행 (3)'));
      expect(taps, 1);

      // 정리 완료 후: onPressed null + '정리 완료' 라벨, 눌러도 실행 안 됨.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GradientActionButton(
              onPressed: null,
              icon: Icons.check_circle_outline,
              label: '정리 완료 (3)',
            ),
          ),
        ),
      );
      expect(find.text('정리 완료 (3)'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      await tester.tap(find.text('정리 완료 (3)'));
      expect(taps, 1);
    });
  });
  stampDesignTests();
}

void stampDesignTests() {
  group('우표 모드 퍼포레이션 테두리 (0.5.28)', () {
    test('네 변 모두 반원 홈이 파여 있다', () {
      const size = Size(320, 420);
      final path = stampOutlinePath(size);
      // 가운데는 카드 안
      expect(path.contains(const Offset(160, 210)), isTrue);
      // 각 변을 따라 샘플링하면 홈(밖)과 톱니(안)가 번갈아 나온다
      bool hasInAndOut(Offset Function(double) at, double len) {
        var inside = 0, outside = 0;
        for (double d = 20; d < len - 20; d += 2) {
          if (path.contains(at(d))) {
            inside++;
          } else {
            outside++;
          }
        }
        return inside > 0 && outside > 0;
      }

      // 위쪽 변 y=2, 아래쪽 y=height-2, 왼쪽 x=2, 오른쪽 x=width-2
      expect(hasInAndOut((d) => Offset(d, 2), size.width), isTrue);
      expect(
        hasInAndOut((d) => Offset(d, size.height - 2), size.width),
        isTrue,
      );
      expect(hasInAndOut((d) => Offset(2, d), size.height), isTrue);
      expect(
        hasInAndOut((d) => Offset(size.width - 2, d), size.height),
        isTrue,
      );
    });

    testWidgets('우표 모드 카드에 소인과 물결선이 그려진다', (tester) async {
      styleNotifier.value = 0;
      addTearDown(() => styleNotifier.value = 0);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StampCard(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(width: 300, height: 300),
                  Positioned(
                    right: -16,
                    top: -16,
                    child: Postmark(text: '2024.12.17'),
                  ),
                  Positioned(left: -18, bottom: 26, child: PostmarkWaves()),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(StampCard), findsOneWidget);
      expect(find.byType(Postmark), findsOneWidget);
      expect(find.byType(PostmarkWaves), findsOneWidget);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    });

    testWidgets('깔끔한 스타일에서는 소인·물결선이 숨는다', (tester) async {
      styleNotifier.value = 1;
      addTearDown(() => styleNotifier.value = 0);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StampCard(
              child: Column(
                children: [Postmark(text: '2024.12.17'), PostmarkWaves()],
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.image_outlined), findsNothing);
    });
  });
}
