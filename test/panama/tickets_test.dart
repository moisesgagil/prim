// Contenido de todos los documentos que imprime Panamá, contra los archivos de `goldens/`.
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/fe.api.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/views/Home/invoice/invoice_payment_print_generator.dart';
import 'package:primware/views/Home/invoice/invoice_payment_receipt.dart';
import 'package:primware/views/Home/order/my_order_print_generator.dart';
import 'package:primware/views/Home/report/close_cash_print_carta_funtions.dart';
import 'package:primware/views/Home/report/close_cash_print_pos_funtions.dart';

import 'apoyo.dart';

// Fechas sin zona: se imprimen igual en cualquier zona horaria.
Map<String, dynamic> orden() => {
  'DocumentNo': '1000245',
  'DateOrdered': '2026-12-07T16:05:00',
  'TotalLines': 1262.33,
  'GrandTotal': 1350.6,
  'SalesRep_ID': {'id': 100, 'name': 'Ana Vendedora'},
  'bpartner': {
    'id': 7,
    'name': 'José Núñez',
    'taxID': '8-123-456',
    'location': 'Vía España, Edificio 3',
    'phone': '6000-0000',
  },
  'doctypetarget': {'id': 132, 'name': 'POS Order', 'FE_tipoDocumento': 'Factura de operación interna'},
  'C_OrderLine': [
    {
      'M_Product_ID': {'identifier': 'P01_Café molido'},
      'QtyOrdered': 3,
      'PriceActual': 420.11,
      'LineNetAmt': 1260.33,
      'Discount': 10,
      'Description': 'Bolsa de 1 lb',
      'C_Tax_ID': {'Name': 'ITBMS 7%', 'Rate': 7},
    },
    {
      'M_Product_ID': {'identifier': 'Pan'},
      'QtyOrdered': 1.5,
      'PriceActual': 1,
      'LineNetAmt': 1.5,
      'C_Tax_ID': {'Name': 'Exento', 'Rate': 0},
    },
    {
      'C_Charge_ID': {'identifier': 'Envío'},
      'QtyOrdered': 1,
      'PriceActual': 0.5,
      'LineNetAmt': 0.5,
      'C_Tax_ID': {'Name': 'ITBMS 10%', 'Rate': 10},
    },
  ],
  'payments': [
    {
      'C_POSTenderType_ID': {'identifier': 'Efectivo'},
      'PayAmt': 1000,
    },
    {'PayAmt': 350.6},
  ],
};

const cufe = 'FE0120000155648137-2-2017-0300002026120700000010000010117512139221';

Map<String, dynamic> facturaElectronica() => {
  'responseCode': '200',
  'responseMessage': 'Autorizado',
  'cufe': cufe,
  'protocolo': '20260000000000123456',
  'url': 'https://dgi-fep.mef.gob.pa/Consultas/FacturasPorQR?chFE=$cufe&jwt=prueba',
  'cInvoiceID': 900,
  'invoice': {'id': 900},
};

const etiquetasRegalo = GiftInvoiceLabels(
  title: 'FACTURA DE REGALO',
  orderNumber: 'Número de orden',
  date: 'Fecha',
  servedBy: 'Atendido por',
  identification: 'Cédula',
  customer: 'Cliente',
  address: 'Dirección',
  phone: 'Teléfono',
  product: 'Producto',
  quantity: 'Cant.',
);

Map<String, dynamic> cierre() => {
  'C_POS_ID': {'name': 'Caja 1'},
  'SalesRep_ID': {'name': 'Ana Vendedora'},
  'DateTrx': '2026-12-07T18:00:00',
  'DateFrom': '2026-12-07T08:00:00',
  'QtyOrders': 12,
  'TaxBaseAmt': 1000,
  'TaxAmt': 70,
  'ExemptAmt': '25.5',
  'TotalOrdersAmt': 1095.5,
  'QtyReturns': 1,
  'ReturnTaxBaseAmt': 10,
  'ReturnTaxAmt': 0.7,
  'ReturnExemptAmt': 0,
  'TotalReturnsAmt': 10.7,
  'GrandTotal': 1084.8,
  'payments': [
    {
      'C_POSTenderType_ID': {'identifier': 'Efectivo'},
      'PayAmt': 1000,
    },
    {'TenderType': 'Yappy', 'PayAmt': 84.8},
  ],
};

InvoicePaymentReceipt recibo() => InvoicePaymentReceipt(
  allocationId: 55,
  documentNo: 'REC-55',
  date: DateTime(2026, 12, 7, 16, 5),
  customerId: 7,
  customerName: 'José Núñez',
  customerTaxId: '8-123-456',
  customerAddress: 'Vía España, Edificio 3',
  customerPhone: '6000-0000',
  salesRepId: 100,
  salesRepName: 'Ana Vendedora',
  invoices: const [
    InvoicePaymentReceiptInvoice(id: 900, documentNo: 'F-900', originalAmount: 1350.6, appliedAmount: 1000),
    InvoicePaymentReceiptInvoice(id: 901, documentNo: 'F-901', originalAmount: 10.7, appliedAmount: 10.7),
  ],
  payments: const [
    InvoicePaymentReceiptPayment(id: 1, documentNo: 'P-1', methodName: 'Efectivo', amount: 1010.7),
  ],
);

Future<void> main() async {
  await prepararEntorno();

  for (final idioma in ['es', 'en']) {
    testWidgets('ticket POS con factura electrónica ($idioma)', (tester) async {
      encabezadoPanama();
      sesionPAC();
      final context = await contexto(tester, idioma);
      final pdf = await generatePOSTicket(orden(), context: context, electronicInvoiceInfo: facturaElectronica());
      compararTicket(pdf, 'pos_fe_$idioma');
    });

    testWidgets('carta con factura electrónica ($idioma)', (tester) async {
      encabezadoPanama();
      sesionPAC();
      final context = await contexto(tester, idioma);
      final pdf = await generateOrderTicket(orden(), context: context, electronicInvoiceInfo: facturaElectronica());
      compararTicket(pdf, 'carta_fe_$idioma');
    });

    testWidgets('ticket POS y carta sin factura electrónica ($idioma)', (tester) async {
      encabezadoPanama();
      final context = await contexto(tester, idioma);
      compararTicket(await generatePOSTicket(orden(), context: context), 'pos_sin_fe_$idioma');
      compararTicket(await generateOrderTicket(orden(), context: context), 'carta_sin_fe_$idioma');
    });
  }

  testWidgets('sin configuración de PAC no se imprime la factura electrónica aunque exista', (tester) async {
    encabezadoPanama();
    final context = await contexto(tester);
    final pos = await generatePOSTicket(orden(), context: context, electronicInvoiceInfo: facturaElectronica());
    compararTicket(pos, 'pos_sin_fe_es');
    final carta = await generateOrderTicket(orden(), context: context, electronicInvoiceInfo: facturaElectronica());
    compararTicket(carta, 'carta_sin_fe_es');
  });

  testWidgets('ticket POS mínimo: sin encabezado, cliente, pagos ni tipo FE; PAC y CUFE incompletos', (tester) async {
    sesionPAC();
    FESession.taxId = null;
    FESession.resolution = null;
    final context = await contexto(tester);
    final orden = <String, dynamic>{
      'DocumentNo': '1',
      'GrandTotal': 1.07,
      'doctypetarget': {'id': 1, 'name': 'Orden POS', 'FE_tipoDocumento': null},
      'C_OrderLine': [
        {
          'M_Product_ID': {'identifier': 'Pan'},
          'QtyOrdered': 1,
          'PriceActual': 1,
          'LineNetAmt': 1,
          'C_Tax_ID': {'Name': 'ITBMS 7%', 'Rate': 7},
        },
      ],
    };
    final fe = {
      'url': 'https://dgi-fep.mef.gob.pa/x',
      'cufe': '',
      'protocolo': '?',
      'invoice': {'FE_FiscalInvoiceNumber': cufe},
    };
    compararTicket(await generatePOSTicket(orden, context: context, electronicInvoiceInfo: fe), 'pos_minimo');
  });

  testWidgets('el encabezado omite RUC y DV vacíos o con "?"', (tester) async {
    encabezadoPanama();
    POSPrinter.headerTaxID = '?';
    POSPrinter.headerDV = ' ';
    final context = await contexto(tester);
    final pos = describirPdf(await generatePOSTicket(orden(), context: context));
    final carta = describirPdf(await generateOrderTicket(orden(), context: context));
    for (final ticket in [pos, carta]) {
      expect(ticket, contains('Comercial Istmo S.A.'));
      expect(ticket, isNot(contains('RUC:')));
      expect(ticket, isNot(contains('DV:')));
    }
  });

  test('factura de regalo POS y carta', () async {
    encabezadoPanama();
    compararTicket(await generateGiftPOSTicket(orden(), labels: etiquetasRegalo), 'regalo_pos');
    compararTicket(await generateGiftOrderTicket(orden(), labels: etiquetasRegalo), 'regalo_carta');
  });

  test('cierre de caja POS y carta', () async {
    encabezadoPanama();
    compararTicket(await generateCloseCashPOSTicket(cierre()), 'cierre_pos');
    compararTicket(await generateCloseCashCartaTicket(cierre()), 'cierre_carta');
  });

  test('el cierre de caja solo lleva logo si la organización tiene uno propio', () async {
    encabezadoPanama();
    POSPrinter.isLogoSet = false; // el login carga el logo de la app cuando no hay Logo_ID
    for (final pdf in [await generateCloseCashPOSTicket(cierre()), await generateCloseCashCartaTicket(cierre())]) {
      expect(describirPdf(pdf), isNot(contains('imagen')));
    }
  });

  test('recibo de pago a facturas POS y carta', () async {
    encabezadoPanama();
    compararTicket(await generateInvoicePaymentPOSTicket(recibo()), 'recibo_pos');
    compararTicket(await generateInvoicePaymentReceipt(recibo()), 'recibo_carta');
  });
}
