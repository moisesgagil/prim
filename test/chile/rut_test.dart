import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/localization/app_locale.dart';
import 'package:primware/country/chile/rut.dart';
import 'package:primware/country/chile/rut_field.dart';
import 'package:shared_preferences/shared_preferences.dart';

String? messageFor(String input, Map<String, dynamic> texts) => rutErrorMessage(
  Rut.validate(input),
  requiredMessage: texts[AppLocale.requiredField] as String,
  invalidMessage: texts[AppLocale.invalidRut] as String,
  wrongCheckDigitTemplate: texts[AppLocale.rutWrongCheckDigit] as String,
);

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  final localization = FlutterLocalization.instance;
  await localization.ensureInitialized();
  localization.init(mapLocales: [const MapLocale('es', AppLocale.es), const MapLocale('en', AppLocale.en)], initLanguageCode: 'es');

  group('normalize', () {
    test('normaliza puntos, espacios, guion y k minúscula', () {
      expect(Rut.normalize('12.345.678-5'), '12345678-5');
      expect(Rut.normalize(' 123456785 '), '12345678-5');
      expect(Rut.normalize('11.111.111-1'), '11111111-1');
      expect(Rut.normalize('10.000.013-k'), '10000013-K');
      expect(Rut.normalize('1.000.005-K'), '1000005-K');
    });

    test('rechaza dígito verificador incorrecto o formato inválido', () {
      expect(Rut.normalize('12.345.678-9'), isNull);
      expect(Rut.normalize('abc'), isNull);
      expect(Rut.normalize(''), isNull);
      expect(Rut.normalize(null), isNull);
      expect(Rut.normalize('12345-6'), isNull); // menos de 6 dígitos en el cuerpo
      expect(Rut.normalize('123456789-0'), isNull); // más de 8 dígitos en el cuerpo
      expect(Rut.normalize('12345678-'), isNull); // falta el dígito verificador
    });

    test('RUT genérico de consumidor final es válido', () {
      expect(Rut.normalize(Rut.genericConsumer), Rut.genericConsumer);
    });
  });

  group('format (con puntos, solo para mostrar)', () {
    test('agrega puntos de miles al cuerpo', () {
      expect(Rut.format('27703588-K'), '27.703.588-K');
      expect(Rut.format('27703588k'), '27.703.588-K');
      expect(Rut.format('1000005-K'), '1.000.005-K');
      expect(Rut.format('12.345.678-5'), '12.345.678-5');
    });

    test('devuelve null si el RUT es inválido', () {
      expect(Rut.format('27.703.588-2'), isNull);
      expect(Rut.format(''), isNull);
    });

    test('lo que se guarda sigue sin puntos', () {
      expect(Rut.normalize(Rut.format('27703588-K')), '27703588-K');
    });
  });

  group('validate', () {
    test('cuerpo válido con DV incorrecto sugiere el DV correcto', () {
      final result = Rut.validate('27.703.588-2');
      expect(result.status, RutStatus.wrongCheckDigit);
      expect(result.expectedCheckDigit, 'K');
    });

    test('distingue vacío, formato inválido y válido', () {
      expect(Rut.validate('').status, RutStatus.empty);
      expect(Rut.validate('   ').status, RutStatus.empty);
      expect(Rut.validate('12345').status, RutStatus.invalid);
      expect(Rut.validate('27.703.588-K').status, RutStatus.valid);
    });
  });

  group('mensaje de error', () {
    test('sugiere el DV correcto (es y en)', () {
      expect(messageFor('27.703.588-2', AppLocale.es), 'RUT inválido: el dígito verificador debería ser K');
      expect(messageFor('27.703.588-2', AppLocale.en), 'Invalid RUT: the check digit should be K');
    });

    test('vacío, formato inválido y válido', () {
      expect(messageFor('', AppLocale.es), 'Campo requerido');
      expect(messageFor('12345', AppLocale.es), 'RUT inválido. Use el formato 12345678-5');
      expect(messageFor('27.703.588-K', AppLocale.es), isNull);
    });
  });

  testWidgets('RutField muestra el DV sugerido y formatea al salir del campo', (tester) async {
    localization.translate('es');
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: localization.supportedLocales,
        localizationsDelegates: localization.localizationsDelegates,
        home: Scaffold(body: RutField(controller: controller, label: 'RUT *')),
      ),
    );
    await tester.pumpAndSettle(); // los delegados de localización cargan de forma asíncrona

    expect(find.text('Campo requerido'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '27.703.588-2');
    await tester.pump();
    expect(find.text('RUT inválido: el dígito verificador debería ser K'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '27703588k');
    await tester.pump();
    expect(find.textContaining('RUT inválido'), findsNothing);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(controller.text, '27.703.588-K');
    expect(Rut.normalize(controller.text), '27703588-K');
  });
}
