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
}
