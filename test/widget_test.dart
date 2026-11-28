import 'package:flutter_test/flutter_test.dart';
import 'package:vetcare_innis/main.dart';

void main() {
  testWidgets('VetInnis muestra la pantalla de acceso', (WidgetTester tester) async {
    await tester.pumpWidget(const VetInnisApp());
    expect(find.text('Iniciar sesión'), findsWidgets);
  });
}
