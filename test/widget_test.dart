import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetcare_innis/logic/app_state.dart';
import 'package:vetcare_innis/models/models.dart';
import 'package:vetcare_innis/screens/splash_screen.dart';

void main() {
  test('Perro y Gato son pequeñas; el resto de especies del selector son exóticos', () {
    expect(categoryForSpecies('Perro'), PetCategory.pequenas);
    expect(categoryForSpecies('Gato'), PetCategory.pequenas);
    for (final String s in kSpecies.where((String s) => s != 'Perro' && s != 'Gato')) {
      expect(categoryForSpecies(s), PetCategory.exoticos, reason: s);
    }
  });

  test('cada especie del selector ofrece razas con "Mestizo / No sé" y "Otra"', () {
    for (final String s in kSpecies) {
      final List<String> options = breedOptionsFor(s);
      expect(options, contains(kBreedUnknown), reason: s);
      expect(options, contains(kBreedOther), reason: s);
    }
  });

  test('la ruta del chofer siempre sale de la clínica', () {
    final String url = MapLinks.googleFromClinic('Calle 1', 21.15, -100.93);
    expect(url, contains('origin=$kClinicLatitude,$kClinicLongitude'));
    expect(url, contains('destination=21.150000,-100.930000'));
  });

  test('sin configurar Supabase el arranque avisa en lugar de fallar', () async {
    final AppState state = AppState();
    await state.bootstrap();
    expect(state.booted, isTrue);
    expect(state.bootError, isNotNull);
    expect(state.role, isNull);
    state.dispose();
  });

  testWidgets('la pantalla de carga muestra el avance en porcentaje', (WidgetTester tester) async {
    final ValueNotifier<double> progress = ValueNotifier<double>(0.5);
    await tester.pumpWidget(MaterialApp(home: SplashScreen(progress: progress)));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('50%'), findsOneWidget);
    progress.dispose();
  });
}
