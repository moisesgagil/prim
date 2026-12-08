import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/localization/app_locale.dart';
import 'package:primware/views/Home/order/my_order_print_generator.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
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
      expect(isPdf(await generatePOSTicket(order, context: context)), true, reason: 'POS $language');
      expect(isPdf(await generateOrderTicket(order, context: context)), true, reason: 'carta $language');
    }
  });

  testWidgets('orden sin cliente ni líneas no rompe el ticket', (tester) async {
    final context = await localizedContext(tester, 'es');
    final bytes = await generatePOSTicket({'DocumentNo': 'X'}, context: context);
    expect(isPdf(bytes), true);
  });

  test('no quedan textos de la factura electrónica de Panamá', () {
    final panama = RegExp(r'CUFE|DGI|ITBMS|Proveedor Autorizado|Qualified Authorized|Factura Electr', caseSensitive: false);
    for (final texts in [AppLocale.es, AppLocale.en]) {
      final hits = texts.entries.where((e) => panama.hasMatch('${e.key} ${e.value}')).map((e) => e.key).toList();
      expect(hits, isEmpty);
    }
  });
}
