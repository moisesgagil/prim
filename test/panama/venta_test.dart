// Fija los montos de la venta en Panamá (etapa 2): resumen en pantalla y orden enviada.
//
// Los valores esperados salieron de ejecutar este archivo contra el código anterior a la etapa 2;
// después Moisés aprobó separar los miles en pantalla (2026-12-28). Los montos no cambiaron.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/shared/button.widget.dart';
import 'package:primware/views/Home/order/held_ticket.dart';
import 'package:primware/views/Home/order/my_order_new.dart';

import 'apoyo.dart';

const efectivo = 1, tarjeta = 2, jubilado = 3, descuento = 4;

Map<String, Object?> respuestasDeVenta() => {
  'GET C_Tax': registros([
    {'id': 10, 'Name': 'ITBMS', 'Rate': 7, 'IsDefault': true},
    {'id': 11, 'Name': 'Exento', 'Rate': 0, 'IsTaxExempt': true},
    {'id': 12, 'Name': 'ITBMS licores', 'Rate': 10},
  ]),
  'GET C_POSTenderType': registros([
    {'id': efectivo, 'Name': 'Efectivo', 'TenderType': {'id': 'X', 'identifier': 'Cash'}},
    {'id': tarjeta, 'Name': 'Tarjeta', 'TenderType': {'id': 'C', 'identifier': 'Card'}},
    {'id': jubilado, 'Name': 'Desc. Jubilado', 'TenderType': {'id': 'R', 'identifier': 'R'}},
    {'id': descuento, 'Name': 'Descuento', 'TenderType': {'id': 'G', 'identifier': 'G'}},
  ]),
  'GET AD_Document_Action_Access': registros([
    {'AD_Ref_List_ID': {'identifier': 'Complete'}},
  ]),
  'POST /windows/sales-order': {'id': 900},
};

Map<String, dynamic> linea(int id, String nombre, num cantidad, double precio, double lista, int impuesto) => {
  'id': id,
  'name': nombre,
  'quantity': cantidad,
  'price': precio,
  'PriceList': lista,
  'C_Tax_ID': impuesto,
  'priceSyncState': 'valid',
};

final lineas = [
  linea(1, 'Café', 3, 12.35, 13.0, 10),
  linea(2, 'Pan', 1, 8.5, 8.5, 11),
  linea(3, 'Ron', 7, 1234.45, 1234.45, 12),
];

/// Abre la venta con [lineas] y [pagos], devuelve los montos del resumen y la orden enviada.
Future<(List<String>, Map<String, dynamic>)> vender(
  WidgetTester tester,
  Map<int, String> pagos, [
  List<Map<String, dynamic>>? productos,
]) async {
  POS.cPosID = 100;
  POS.isPOS = true;
  POS.priceListID = 101;
  POS.docTypeID = 132;
  POS.discountChargeID = 500;
  POS.discountTaxID = 10;
  POS.discountTaxRate = 7;
  POSTenderType.isMultiPayment = true;
  addTearDown(() {
    POSTenderType.isMultiPayment = false;
    POS.discountChargeID = POS.discountTaxID = null;
    POS.discountTaxRate = null;
    POS.documentActions = [];
  });
  // La fuente de los tests es mucho más ancha que la real: sin esto el resumen se desborda.
  tester.platformDispatcher.textScaleFactorTestValue = 0.4;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final servidor = ServidorFalso(respuestasDeVenta());
  final fecha = DateTime(2026, 12, 28);
  final ticket = HeldTicket(id: 't', createdAt: fecha, updatedAt: fecha, data: {
    'customerId': 7,
    'customerName': 'Ana',
    'hasLocationBPartner': true,
    'salesRepID': 100,
    'docActionCode': 'CO',
    'invoiceLines': productos ?? lineas,
    'payments': {for (final e in pagos.entries) '${e.key}': e.value},
  });
  late List<String> montos;
  await servidor.usar(() async {
    await montar(tester, OrderNewPage(heldTicket: ticket, doctypeID: 132), conAnimacion: true, pantalla: const Size(1400, 4000));
    await asentar(tester);
    montos = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').where((t) => t.contains(r'$')).toList();
    final procesar = find.byType(ButtonPrimary).last;
    await tester.ensureVisible(procesar);
    await tester.tap(procesar);
    await asentar(tester);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Confirmar'));
    await asentar(tester);
    final cerrar = find.text('Cerrar');
    if (cerrar.evaluate().isNotEmpty) await tester.tap(cerrar.last);
    await asentar(tester);
    await tester.pump(const Duration(seconds: 10));
  });
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
  final orden = Map<String, dynamic>.from(servidor.cuerpo('POST /windows/sales-order') as Map);
  return (montos, orden);
}

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();

  const chips = [r'3 x $12.35 = $37.05 + 7%', r'1 x $8.50 = $8.50 + 0%', r'7 x $1,234.45 = $8,641.15 + 10%'];
  const resumen = [r'$8,688.65', r'-$1.95', r'$8,686.70', r'$2.59', r'$864.12', r'$866.71', r'$9,553.41'];

  testWidgets('pago mixto con vuelto', (tester) async {
    final (montos, orden) = await vender(tester, {efectivo: '6000.00', tarjeta: '4000.55'});

    expect(montos, [...chips, r'Vuelto: $447.14', ...resumen]);
    expect((orden['order-line'] as List).map((l) => [l['PriceActual'], l['PriceEntered'], l['PriceList']]), [
      [12.35, 12.35, 13.0],
      [8.5, 8.5, 8.5],
      [1234.45, 1234.45, 1234.45],
    ]);
    expect((orden['pos-payment'] as List).map((p) => p['PayAmt']), [5552.86, 4000.55]);
  });

  testWidgets('descuento de jubilado y descuento global', (tester) async {
    final (montos, orden) = await vender(tester, {efectivo: '9540.00', jubilado: '10.33', descuento: '7.77'});

    expect(montos, [...chips, r'Vuelto: $4.69', ...resumen, r'-$10.33', r'-$7.77', r'$9,535.31']);
    expect((orden['order-line'] as List).skip(3), [
      for (final base in [9.66, 7.26])
        {
          'C_Charge_ID': {'id': 500},
          'C_Tax_ID': {'id': 10},
          'QtyEntered': -1,
          'QtyOrdered': -1,
          'PriceActual': base,
          'PriceEntered': base,
          'IsGlobalDiscount': true,
        },
    ]);
    expect((orden['pos-payment'] as List).map((p) => p['PayAmt']), [9535.31]);
  });
}
