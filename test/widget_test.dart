import 'package:flutter_test/flutter_test.dart';
import 'package:travel_photo/main.dart';

void main() {
  testWidgets('PinPiece home renders', (WidgetTester tester) async {
    await tester.pumpWidget(const TravelPhotoApp());
    expect(find.text('PinPiece'), findsWidgets);
  });
}
