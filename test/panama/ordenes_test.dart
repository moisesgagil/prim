// Consultas de órdenes de Panamá: URLs exactas y el tipo de documento FE.
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/views/Home/order/my_order_print_generator.dart';
import 'package:primware/views/Home/order/order_funtions.dart';

import 'apoyo.dart';

const expandOrden =
    '\$expand=C_OrderLine(\$orderby=Created;\$expand=C_Tax_ID,M_Product_ID,C_Charge_ID),Bill_Location_ID,C_BPartner_ID,'
    'Bill_User_ID,C_POSPayment,C_DocTypeTarget_ID,Ref_Order_ID,'
    'C_Invoice(\$select=C_Invoice_ID,RelatedInvoice_ID,DocStatus,C_DocType_ID)';

Map<String, dynamic> registroOrden() => {
  'id': 245,
  'AD_Org_ID': {'id': 11},
  'DocumentNo': '1000245',
  'DateOrdered': '2026-12-07',
  'GrandTotal': 10.7,
  'TotalLines': 10,
  'DocStatus': {'id': 'CO'},
  'C_BPartner_ID': {'id': 7, 'Name': 'José Núñez', 'TaxID': '8-123-456'},
  'Bill_Location_ID': {
    'C_Location_ID': {'identifier': 'Vía España'},
  },
  'Bill_User_ID': {'Phone': '6000-0000'},
  'C_DocTypeTarget_ID': {
    'id': 132,
    'Name': 'POS Order',
    'DocSubTypeSO': {'id': 'WR'},
    'FE_tipoDocumento': {'id': '01', 'identifier': 'Factura de operación interna'},
  },
};

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();

  void verificarOrden(Map<String, dynamic> orden) {
    expect(orden['doctypetarget'], {
      'id': 132,
      'FE_tipoDocumento': 'Factura de operación interna',
      'name': 'POS Order',
      'subtype': {'id': 'WR'},
    });
    expect(orden['bpartner'], {
      'id': 7,
      'name': 'José Núñez',
      'location': 'Vía España',
      'taxID': '8-123-456',
      'phone': '6000-0000',
    });
    expect(orderRollTicketTitle(orden), 'Factura de operación interna');
  }

  testWidgets('orden por ID', (tester) async {
    final context = await contexto(tester);
    final servidor = ServidorFalso({
      'GET C_Order': registros([registroOrden()]),
      'GET C_DocType': registros([]),
      'GET C_Invoice': registros([]),
    });
    final orden = await servidor.usarConCache(tester, () => fetchOrderById(orderId: 245, context: context));
    expect(servidor.urlsDe('GET C_Order').first, '/api/v1/models/C_Order?\$filter=C_Order_ID eq 245&$expandOrden');
    verificarOrden(orden!);
  });

  testWidgets('página del historial', (tester) async {
    final context = await contexto(tester);
    final servidor = ServidorFalso({
      'GET C_Order': registros([registroOrden()]),
    });
    final pagina = await servidor.usarConCache(tester, () => fetchOrdersPage(context: context));
    expect(servidor.urls, [
      'GET /api/v1/models/C_Order?\$top=50&\$skip=0&\$filter=IsSOTrx eq true&\$orderby=Created desc&$expandOrden',
    ]);
    verificarOrden(pagina.records.single);
  });

  test('título del ticket: nombre FE, luego el de la sesión y luego el normal', () {
    POS.docTypesComplete = [
      {'id': '132', 'name': 'POS Order', 'FE_tipoDocumento': 'Factura de operación interna'},
    ];
    String titulo(Map<String, dynamic>? tipo) => orderRollTicketTitle({'doctypetarget': tipo});
    expect(titulo({'id': 132, 'name': 'POS Order'}), 'Factura de operación interna');
    expect(titulo({'id': 132, 'name': 'POS Order', 'FE_tipoDocumento': null}), 'POS Order');
    expect(titulo({'id': 999, 'name': 'Cotización'}), 'Cotización');
    expect(titulo(null), '');
  });
}
