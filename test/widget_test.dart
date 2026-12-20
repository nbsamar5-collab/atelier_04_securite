import 'package:flutter_test/flutter_test.dart';
import 'package:atelier_04_securite/main.dart';

void main() {
  testWidgets('Affiche l\'écran d\'audit sécurité', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const Atelier04App());
    expect(find.text('Atelier 04 · Sécurité & JWT'), findsOneWidget);
  });
}
