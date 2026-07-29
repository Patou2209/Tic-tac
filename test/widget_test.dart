import 'package:flutter_test/flutter_test.dart';
import 'package:tictac_app/main.dart';

void main() {
  testWidgets('TicTac app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const TicTacApp());
    expect(find.text('Tic'), findsWidgets);
  });
}
