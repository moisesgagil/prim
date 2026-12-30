import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/country/chile/sii/sii_document.dart';
import 'package:primware/country/chile/sii/sii_session.dart';
import 'package:primware/localization/app_locale.dart';
import 'package:primware/country/chile/rut.dart';
import 'package:primware/country/chile/boleta_ticket.dart';
import 'package:primware/country/chile/chile_module.dart';
import 'package:primware/country/chile/chile_tickets.dart';
import 'package:primware/country/country_module.dart';
import 'package:primware/country/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'timbre_test.dart' show tedDePrueba;

/// Fila de impuesto como la devuelve el REST con `C_Tax_ID` expandido.
Map<String, dynamic> taxRow(num base, num amount, {num rate = 19, bool exempt = false}) => {
  'C_Tax_ID': {'id': exempt ? 1000002 : 1000001, 'Name': exempt ? 'Exento' : 'IVA 19%', 'Rate': rate, 'IsTaxExempt': exempt},
  'TaxBaseAmt': base,
  'TaxAmt': amount,
  'IsTaxIncluded': true,
};

Map<String, dynamic> orderLine(String name, num list, num actual, num discount, num lineNet) => {
  'M_Product_ID': {'id': 1, 'Name': name},
  'QtyOrdered': 1,
  'PriceList': list,
  'PriceActual': actual,
  'PriceEntered': actual,
  'Discount': discount,
  'LineNetAmt': lineNet,
  'C_Tax_ID': {'id': 1000001, 'Name': 'IVA 19%', 'Rate': 19},
};

/// Pedido 80006 / factura 200005 de https://localhost:8443, normalizado como `fetchOrderById`.
Map<String, dynamic> order80006() => {
  'id': 1000005,
  'AD_Org_ID': 12,
  'DocumentNo': '80006',
  'DateOrdered': '2026-12-08T17:28:42-03:00',
  'GrandTotal': 72910.0,
  'TotalLines': 72910.0,
  'bpartner': {'id': 112, 'name': 'Standard', 'location': '40 Old Tannery Rd, Monroe, CT', 'taxID': '66666666-6', 'phone': null},
  'doctypetarget': {'id': 135, 'name': 'POS Order', 'subtype': null},
  'SalesRep_ID': {'id': null, 'name': 'GardenAdmin'},
  'C_OrderLine': [
    orderLine('Azalea Bush', 23750, 22560, 5, 22560),
    orderLine('Fertilizer #50', 19000, 19000, 0, 19000),
    orderLine('Fertilizer #70', 33250, 31350, 6, 31350),
  ],
  'C_Invoice': [
    {
      'id': 1000004,
      'DocStatus': {'id': 'CO'},
      'C_DocType_ID': {'id': 117},
      'C_InvoiceTax': [taxRow(61269.0, 11641.0)],
    },
  ],
  'C_OrderTax': [taxRow(61269.0, 11641.0)],
  'payments': [],
};

const storeCentral = SiiEmitter(
  orgId: 12,
  legalName: 'Store Central',
  rut: '76543210-3',
  address: '1000 Main Street',
  comuna: 'Santiago',
  city: 'Westport',
);

/// `clp.dart` de CHL-2, reemplazado por el formateador común.
String formatClp(num? amount) => Money.current.printed(amount);

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  CountryModule.current = ChileModule();
  Money.reset();
  SharedPreferences.setMockInitialValues({});
  final localization = FlutterLocalization.instance;
  await localization.ensureInitialized();
  localization.init(mapLocales: [const MapLocale('es', AppLocale.es), const MapLocale('en', AppLocale.en)], initLanguageCode: 'es');

  group('pedido 80006 (lista CLP con IVA incluido)', () {
    test('cada línea usa LineNetAmt tal cual, sin multiplicar por 1,19', () {
      final ticket = BoletaTicket.fromOrder(order80006());
      expect(ticket.lines.map((l) => l.name), ['Azalea Bush', 'Fertilizer #50', 'Fertilizer #70']);
      expect(ticket.lines.map((l) => l.total), [22560, 19000, 31350]);
      expect(ticket.lines.map((l) => formatClp(l.total)), [r'$22.560', r'$19.000', r'$31.350']);
      expect(ticket.lines.first.total, isNot(closeTo(26846.40, 0.01))); // error anterior: 22.560 × 1,19

      final azalea = ticket.lines[0];
      expect(azalea.hasDiscount, true);
      expect(formatClp(azalea.listPrice), r'$23.750');
      expect(formatTicketNumber(azalea.discount), '5');
      expect(ticket.lines[1].hasDiscount, false);
      expect(formatClp(ticket.lines[2].listPrice), r'$33.250');
      expect(formatTicketNumber(ticket.lines[2].discount), '6');
    });

    test('total 72.910, neto 61.269 e IVA 11.641 salen de C_InvoiceTax', () {
      final ticket = BoletaTicket.fromOrder(order80006());
      expect(ticket.taxSource, BoletaTaxSource.invoice);
      expect(ticket.total, 72910);
      expect(ticket.net, 61269);
      expect(ticket.taxes.single.rate, 19);
      expect(ticket.taxes.single.amount, 11641);
      expect(ticket.exempt, isNull);
      expect(formatClp(ticket.total), r'$72.910');
      expect(formatClp(ticket.net), r'$61.269');
      expect(formatClp(ticket.taxes.single.amount), r'$11.641');
      expect(ticket.net! + ticket.taxes.single.amount, ticket.total);
      expect(ticket.taxes.single.amount, isNot(closeTo(72910 * 0.19, 1))); // error anterior: 13.852,90
    });

    test('sin factura usa C_OrderTax, con los mismos montos', () {
      final ticket = BoletaTicket.fromOrder({...order80006(), 'C_Invoice': []});
      expect(ticket.taxSource, BoletaTaxSource.order);
      expect(ticket.net, 61269);
      expect(ticket.taxes.single.amount, 11641);
    });

    test('cliente consumidor final: RUT con puntos y sin dirección', () {
      final ticket = BoletaTicket.fromOrder(order80006());
      expect(ticket.isGenericConsumer, true);
      expect(ticket.customerRut, '66.666.666-6');
      expect(ticket.customerAddress, isNull);
    });

    test('sin folio ni timbre es comprobante provisorio', () {
      final ticket = BoletaTicket.fromOrder(order80006(), emitter: storeCentral);
      expect(ticket.isProvisional, true);
      expect(ticket.title, 'Comprobante provisorio - boleta en proceso de timbraje');
    });
  });

  group('fuente de impuestos', () {
    test('la factura tiene prioridad sobre la orden', () {
      final order = {...order80006(), 'C_OrderTax': [taxRow(1, 2)]};
      expect(BoletaTicket.fromOrder(order).net, 61269);
    });

    test('ignora notas de crédito y facturas anuladas', () {
      final order = {
        ...order80006(),
        'C_Invoice': [
          {'id': 1, 'RelatedInvoice_ID': {'id': 1000004}, 'DocStatus': {'id': 'CO'}, 'C_InvoiceTax': [taxRow(-10, -2)]},
          {'id': 2, 'DocStatus': {'id': 'VO'}, 'C_InvoiceTax': [taxRow(-20, -4)]},
        ],
      };
      final ticket = BoletaTicket.fromOrder(order);
      expect(ticket.taxSource, BoletaTaxSource.order);
      expect(ticket.net, 61269);
    });

    test('sin impuestos en la orden no inventa neto ni IVA', () {
      final ticket = BoletaTicket.fromOrder({...order80006(), 'C_Invoice': [], 'C_OrderTax': []});
      expect(ticket.hasTaxBreakdown, false);
      expect(ticket.net, isNull);
      expect(ticket.taxes, isEmpty);
      expect(ticket.total, 72910);
    });

    test('impuesto exento va como Exento, no como IVA', () {
      final order = {
        ...order80006(),
        'C_Invoice': [
          {
            'id': 3,
            'DocStatus': {'id': 'CO'},
            'C_InvoiceTax': [taxRow(61269, 11641), taxRow(5000, 0, rate: 0, exempt: true)],
          },
        ],
      };
      final ticket = BoletaTicket.fromOrder(order);
      expect(ticket.net, 61269);
      expect(ticket.taxes.length, 1);
      expect(ticket.exempt, 5000);
    });
  });

  group('cliente y título', () {
    test('cliente con RUT propio muestra su dirección', () {
      final order = order80006();
      order['bpartner'] = {'name': 'Cliente', 'taxID': '12345678-5', 'location': 'Av. Siempre Viva 123, Ñuñoa'};
      final ticket = BoletaTicket.fromOrder(order);
      expect(ticket.isGenericConsumer, false);
      expect(ticket.customerRut, '12.345.678-5');
      expect(ticket.customerAddress, 'Av. Siempre Viva 123, Ñuñoa');
    });

    test('boleta 39 con folio y timbre', () {
      final ticket = BoletaTicket.fromOrder(order80006(), sii: const SiiDocument(dteCode: '39', folio: '1234', ted: '<TED/>'));
      expect(ticket.isProvisional, false);
      expect(ticket.title, 'BOLETA ELECTRÓNICA N° 1234');
    });

    test('boleta 41 con folio y timbre', () {
      final ticket = BoletaTicket.fromOrder(order80006(), sii: const SiiDocument(dteCode: '41', folio: '77', ted: '<TED/>'));
      expect(ticket.title, 'BOLETA NO AFECTA O EXENTA ELECTRÓNICA N° 77');
    });

    test('con folio pero sin timbre, o si no es boleta, sigue siendo provisorio', () {
      for (final sii in const [
        SiiDocument(dteCode: '39', folio: '1234'),
        SiiDocument(dteCode: '39', ted: '<TED/>'),
        SiiDocument(dteCode: '33', folio: '1234', ted: '<TED/>'),
        SiiDocument(),
      ]) {
        final ticket = BoletaTicket.fromOrder(order80006(), sii: sii);
        expect(ticket.isProvisional, true);
        expect(ticket.title, startsWith('Comprobante provisorio'));
      }
    });
  });

  group('formato CLP y RUT', () {
    test(r'CLP: $, punto de miles y sin decimales', () {
      expect(formatClp(72910), r'$72.910');
      expect(formatClp(72910.0), r'$72.910');
      expect(formatClp(61269), r'$61.269');
      expect(formatClp(11641), r'$11.641');
      expect(formatClp(999), r'$999');
      expect(formatClp(1000), r'$1.000');
      expect(formatClp(1234567), r'$1.234.567');
      expect(formatClp(0), r'$0');
      expect(formatClp(null), r'$0');
      expect(formatClp(-1500), r'-$1.500');
      expect(formatClp(22560.4), r'$22.560');
    });

    test('RUT con puntos y guion', () {
      expect(Rut.format('76543210-3'), '76.543.210-3');
      expect(storeCentral.formattedRut, '76.543.210-3');
      expect(storeCentral.fullAddress, '1000 Main Street, Santiago, Westport');
      expect(const SiiEmitter(orgId: 1, rut: '?').formattedRut, '?'); // inválido: se muestra tal cual
    });

    test('cantidades y porcentajes', () {
      expect(formatTicketNumber(1), '1');
      expect(formatTicketNumber(19), '19');
      expect(formatTicketNumber(1.5), '1,5');
      expect(formatTicketNumber(2.125), '2,125');
    });
  });

  testWidgets('el PDF del ticket se genera para provisorio y boleta', (tester) async {
    localization.translate('es');
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: localization.supportedLocales,
        localizationsDelegates: localization.localizationsDelegates,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final sii in [null, SiiDocument(dteCode: '39', folio: '1234', ted: tedDePrueba())]) {
      final bytes = await generateBoletaTicket(order80006(), context: context, emitter: storeCentral, sii: sii);
      expect(bytes.length, greaterThan(1000));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    }
  });
}
