// Lo que Panamá ve en el detalle de la orden, el recibo y la consola de depuración.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/views/Home/invoice/invoice_details.dart';
import 'package:primware/views/Home/invoice/invoice_payment_receipt.dart';
import 'package:primware/views/Home/order/my_order_detail.dart';
import 'package:primware/views/Home/settings/degub_view.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'apoyo.dart';

const urlQR = 'https://dgi-fep.mef.gob.pa/Consultas/FacturasPorQR?chFE=1';

Map<String, dynamic> orden() => {
  'id': 245,
  'DocumentNo': '1000245',
  'Created': '2026-12-07T16:05:00',
  'GrandTotal': 10.7,
  'DocStatus': 'CO',
  'bpartner': {'name': 'José Núñez'},
  'doctypetarget': {'id': 132, 'name': 'POS Order'},
  'C_OrderLine': [
    {
      'M_Product_ID': {'identifier': 'Pan'},
      'QtyOrdered': 1,
      'PriceActual': 10,
      'LineNetAmt': 10,
      'C_Tax_ID': {'Name': 'ITBMS 7%', 'Rate': 7},
    },
  ],
};

Map<String, Object?> factura(String codigo, {String url = urlQR, Object? sincronizar}) => {
  'GET C_Invoice': registros([
    {
      'id': 900,
      'FE_InvoiceResponseLog': [
        {'id': 1, 'FE_ResponseCode': codigo, 'FE_ResponseMessage': 'RUC inválido', 'FE_ResponseQR': url},
      ],
    },
  ]),
  'POST /processes/factelecsyncinvoice': sincronizar,
};

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();

  final avisos = <String>[];
  setUp(() {
    avisos.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('PonnamKarthik/fluttertoast'),
      (llamada) async {
        if (llamada.method == 'showToast') avisos.add(llamada.arguments['msg'] as String);
        return true;
      },
    );
  });

  final reintentar = find.text('Reintentar Factura Electrónica');

  group('detalle de la orden', () {
    Future<void> abrir(WidgetTester tester) => montar(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            final resultado = await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailPage(order: orden())));
            avisos.add('volvió: $resultado');
          },
          child: const Text('abrir'),
        ),
      ),
    ).then((_) async {
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    });

    testWidgets('autorizada: RUC del emisor, QR y sin botón de reintento', (tester) async {
      POSPrinter.headerTaxID = '155648137-2-2017';
      final servidor = ServidorFalso(factura('200'));
      await servidor.usar(() => abrir(tester));
      expect(servidor.urls, ['GET /api/v1/models/C_Invoice?\$filter=C_Order_ID eq 245&\$expand=FE_InvoiceResponseLog']);
      expect(find.text('RUC: 155648137-2-2017'), findsOneWidget);
      expect(find.text('Factura Electrónica'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(reintentar, findsNothing);
      expect(find.text('RUC inválido'), findsNothing);
      expect(find.text('ITBMS 7% (7%)'), findsNWidgets(2));
    });

    testWidgets('sin QR no muestra el panel, y sin RUC no muestra la línea', (tester) async {
      await ServidorFalso(factura('200', url: '')).usar(() => abrir(tester));
      expect(find.text('Factura Electrónica'), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.textContaining('RUC:'), findsNothing);
    });

    testWidgets('rechazada: muestra el mensaje, confirma, sincroniza y vuelve', (tester) async {
      final servidor = ServidorFalso(factura('400', sincronizar: {'isError': false, 'summary': 'Enviada'}));
      await servidor.usar(() async {
        await abrir(tester);
        expect(find.text('RUC inválido'), findsOneWidget);
        await tester.tap(reintentar);
        await tester.pumpAndSettle();
        expect(find.text('Sincronizar Factura Electrónica'), findsOneWidget);
        expect(find.text('¿Seguro que desea sincronizar esta factura electrónica?'), findsOneWidget);
        await tester.tap(find.text('No'));
        await tester.pumpAndSettle();
        expect(servidor.urls.where((u) => u.startsWith('POST')), isEmpty);

        await tester.tap(reintentar);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sí'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 10)); // temporizador del aviso
      });
      expect(servidor.cuerpo('POST /processes/factelecsyncinvoice'), {'C_Invoice_ID': 900});
      expect(avisos, containsAll(['Enviada', 'volvió: true']));
      expect(find.byType(OrderDetailPage), findsNothing);
    });

    testWidgets('si el ERP la rechaza otra vez, avisa y se queda en la orden', (tester) async {
      await ServidorFalso(factura('400', sincronizar: {'isError': true})).usar(() async {
        await abrir(tester);
        await tester.tap(reintentar);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sí'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 10)); // temporizador del aviso
      });
      expect(avisos, ['Error al enviar la factura']);
      expect(find.byType(OrderDetailPage), findsOneWidget);
    });
  });

  testWidgets('recibo de pago: RUC del emisor y montos en B/.', (tester) async {
    POSPrinter.headerTaxID = '155648137-2-2017';
    await montar(
      tester,
      InvoicePaymentDetailsPage(
        receipt: InvoicePaymentReceipt(
          allocationId: 55,
          documentNo: 'REC-55',
          date: DateTime(2026, 12, 7),
          customerId: 7,
          customerName: 'José Núñez',
          salesRepId: 100,
          salesRepName: 'Ana',
          invoices: const [InvoicePaymentReceiptInvoice(id: 1, documentNo: 'F-1', originalAmount: 1350.6, appliedAmount: 1000)],
          payments: const [InvoicePaymentReceiptPayment(id: 1, documentNo: 'P-1', methodName: 'Efectivo', amount: 1000)],
        ),
      ),
    );
    expect(find.text('RUC: 155648137-2-2017'), findsOneWidget);
    expect(find.textContaining('B/.1000.00'), findsWidgets);
  });

  testWidgets('consola: datos del PAC y encabezado RUC/DV', (tester) async {
    encabezadoPanama();
    POSPrinter.logo = null;
    sesionPAC();
    await ServidorFalso().usar(() => montar(tester, const DebugPage(), pantalla: const Size(1200, 4000)));
    for (final fila in {
      'hasFEConfig': 'true',
      'FE_PAC_Config_ID': '1000003',
      'FE AD_Org_ID': '11',
      'FE_PAC_ID': '1000007',
      'FE_LegalName': 'Proveedor PAC S.A.',
      'PAC TaxID': '155709723-2-2021',
      'FE_Resolution': '201-9721',
      'FE_ResolutionDate': '2021-10-12 00:00:00.000',
      'RUC del encabezado': '155648137-2-2017',
      'DV del encabezado': '45',
    }.entries) {
      final row = find.ancestor(of: find.text(fila.key), matching: find.byType(Row)).first;
      expect(
        find.descendant(of: row, matching: find.byWidgetPredicate((w) => w is SelectableText && w.data == fila.value)),
        findsOneWidget,
        reason: fila.key,
      );
    }
  });
}
