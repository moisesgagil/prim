import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/localization/app_locale.dart';
import 'package:primware/country/chile/chile_module.dart';
import 'package:primware/country/chile/chile_tickets.dart';
import 'package:primware/country/country_module.dart';
import 'package:primware/country/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../panama/apoyo.dart' show describirPdf;

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  CountryModule.current = ChileModule();
  Money.reset();
  SharedPreferences.setMockInitialValues({});
  final localization = FlutterLocalization.instance;
  await localization.ensureInitialized();
  localization.init(mapLocales: [const MapLocale('es', AppLocale.es), const MapLocale('en', AppLocale.en)], initLanguageCode: 'es');

  Future<BuildContext> localizedContext(WidgetTester tester, String language) async {
    localization.translate(language);
    late BuildContext result;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        supportedLocales: localization.supportedLocales,
        localizationsDelegates: localization.localizationsDelegates,
        home: Builder(
          builder: (context) {
            result = context;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return result;
  }

  final order = <String, dynamic>{
    'DocumentNo': 'ORDER-001',
    'DateOrdered': '2026-12-08',
    'TotalLines': 10000,
    'GrandTotal': 11900,
    'bpartner': {'name': 'Cliente de prueba', 'taxID': '66666666-6'},
    'C_OrderLine': [
      {
        'M_Product_ID': {'identifier': 'Producto de prueba'},
        'QtyOrdered': 1,
        'PriceActual': 10000,
        'LineNetAmt': 10000,
        'C_Tax_ID': {'Name': 'IVA', 'Rate': 19},
      },
    ],
  };

  bool isPdf(List<int> bytes) => bytes.length > 1000 && ascii.decode(bytes.sublist(0, 5)) == '%PDF-';

  testWidgets('ticket POS y hoja carta se generan en es y en sin datos de FE', (tester) async {
    for (final language in ['es', 'en']) {
      final context = await localizedContext(tester, language);
      expect(isPdf(await generateBoletaTicket(order, context: context)), true, reason: 'POS $language');
      expect(isPdf(await generateChileLetter(order, context: context)), true, reason: 'carta $language');
    }
  });

  testWidgets('orden sin cliente ni líneas no rompe el ticket', (tester) async {
    final context = await localizedContext(tester, 'es');
    final bytes = await generateBoletaTicket({'DocumentNo': 'X'}, context: context);
    expect(isPdf(bytes), true);
  });

  testWidgets('los documentos de Chile no llevan textos de Panamá', (tester) async {
    final context = await localizedContext(tester, 'es');
    for (final pdf in [
      await generateBoletaTicket(order, context: context),
      await generateChileLetter(order, context: context),
    ]) {
      final texto = describirPdf(pdf);
      expect(texto, contains(r'$11.900'));
      expect(texto, isNot(matches(RegExp(r'RUC|CUFE|DGI|ITBMS|B/\.|Proveedor Autorizado|Factura Electr', caseSensitive: false))));
    }
  });
}
