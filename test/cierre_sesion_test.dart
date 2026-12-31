// Cerrar sesión con el catálogo abierto no vuelve a pedir productos sin token ni deja errores.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/views/Auth/session.dart';
import 'package:primware/views/Home/order/held_ticket.dart';
import 'package:primware/views/Home/order/my_order_new.dart';
import 'package:primware/views/Home/order/product_selection_popup.dart';
import 'package:primware/views/Home/product/product_repository.dart';
import 'package:primware/views/Home/product/product_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'panama/apoyo.dart';
import 'panama/venta_test.dart' show respuestasDeVenta;

/// En el teléfono borrar preferencias tarda: en esa espera la pantalla sigue abierta.
class PreferenciasLentas extends InMemorySharedPreferencesStore {
  PreferenciasLentas() : super.withData({'flutter.UserData_name': 'Ana'});

  @override
  Future<bool> remove(String key) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return super.remove(key);
  }
}

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();

  final fecha = DateTime(2026, 12, 29);
  final pantallas = <String, Widget Function()>{
    'venta': () => OrderNewPage(
      doctypeID: 132,
      heldTicket: HeldTicket(id: 't', createdAt: fecha, updatedAt: fecha, data: const {
        'customerId': 7, 'customerName': 'Ana', 'hasLocationBPartner': true, 'salesRepID': 100, 'docActionCode': 'CO',
        'bpartnerPriceListID': 101,
      }),
    ),
    'selección de productos': () => const Material(child: ProductSelectionPopup(priceListID: 101)),
    'lista de productos': () => const ProductListPage(),
  };

  for (final pantalla in pantallas.entries) {
    for (final cargando in [false, true]) {
      testWidgets('${pantalla.key}${cargando ? ', con una carga a medias' : ''}', (tester) async {
        POS.cPosID = 100;
        POS.isPOS = true;
        POS.priceListID = 101;
        POS.priceListVersionID = 104;
        POS.docTypeID = 132;
        SharedPreferences.setMockInitialValues({});
        SharedPreferencesStorePlatform.instance = PreferenciasLentas();
        Token.auth = 'Bearer prueba';
        Token.client = 11;
        Token.warehouseID = 103;
        tester.platformDispatcher.textScaleFactorTestValue = 0.4;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final servidor = ServidorFalso({
          ...respuestasDeVenta(),
          'GET M_PriceList': registros([
            {'id': 101, 'M_PriceList_Version': [{'id': 104}]},
          ]),
          'GET M_Product_Category': registros([]),
          'GET RV_POS_Product_Search': registros([
            {'M_ProductPrice_ID': 1, 'M_Product_ID': {'id': 1}, 'M_PriceList_Version_ID': {'id': 104}, 'Name': 'Café', 'C_TaxCategory_ID': {'id': 1}, 'PriceStd': 5, 'PriceList': 5},
          ]),
        });
        int productos() => servidor.urls.where((u) => u.contains('RV_POS_Product_Search')).length;
        await servidor.usar(() async {
          await montar(tester, pantalla.value(), conAnimacion: true, pantalla: const Size(1400, 4000));
          await asentar(tester);
          await asentar(tester);
          expect(productos(), greaterThan(0));
          final antes = productos();
          await tester.runAsync(() async {
            if (cargando) ProductRepository.instance.clearMemory();
            await clearSession();
          });
          await asentar(tester);
          expect(tester.takeException(), null);
          if (!cargando) expect(productos(), antes);
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      });
    }
  }
}
