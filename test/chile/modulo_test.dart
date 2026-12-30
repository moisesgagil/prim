// Chile dentro de la app común: qué pide al servidor y qué muestran las pantallas. Un país nunca
// pide columnas del otro.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/country/chile/boleta_print_flow.dart';
import 'package:primware/country/chile/chile_module.dart';
import 'package:primware/country/chile/pending_boleta_store.dart';
import 'package:primware/country/chile/rut_field.dart';
import 'package:primware/country/chile/sii/sii_capabilities.dart';
import 'package:primware/country/chile/sii_status_card.dart';
import 'package:primware/country/country_module.dart';
import 'package:primware/country/money.dart';
import 'package:primware/country/panama/panama_module.dart';
import 'package:primware/shared/button.widget.dart';
import 'package:primware/views/Auth/auth_funtions.dart';
import 'package:primware/views/Auth/login_view.dart';
import 'package:primware/views/Home/bpartner/bpartner_new.dart';
import 'package:primware/views/Home/bpartner/bpartner_repository.dart';
import 'package:primware/views/Home/order/my_order_detail.dart';
import 'package:primware/views/Home/order/order_funtions.dart';
import 'package:primware/views/Home/settings/org_settings_card.dart';
import 'package:primware/views/Home/settings/settings_funtions.dart';

import '../panama/apoyo.dart';
import '../panama/clientes_test.dart' as clientes;
import '../panama/login_test.dart' show respuestasDeLogin;
import '../panama/organizacion_test.dart' as organizacion;
import 'timbre_test.dart' show tedDePrueba;

final soloPanama = RegExp(r'FE_|\bdv\b|TipoClienteFE|factelecsync');
final soloChile = RegExp(r'CDS_DTE|DTE_|XMLTED|C_OrderTax|C_InvoiceTax');

void usar(CountryModule modulo) {
  CountryModule.current = modulo;
  Money.reset();
}

Map<String, dynamic> impuesto(num base, num monto) => {
  'C_Tax_ID': {'id': 1, 'Name': 'IVA', 'Rate': 19, 'IsTaxExempt': false},
  'TaxBaseAmt': base,
  'TaxAmt': monto,
};

/// Pedido 80006 del iDempiere local, reducido.
Map<String, dynamic> registroOrden() => {
  'id': 1000005,
  'AD_Org_ID': {'id': 12},
  'DocumentNo': '80006',
  'Created': '2026-12-08T17:28:42-03:00',
  'DateOrdered': '2026-12-08',
  'GrandTotal': 72910.0,
  'TotalLines': 72910.0,
  'DocStatus': {'id': 'CO'},
  'C_BPartner_ID': {'id': 112, 'Name': 'Standard', 'TaxID': '66666666-6'},
  'C_DocTypeTarget_ID': {'id': 135, 'Name': 'POS Order', 'DocSubTypeSO': {'id': 'WR'}},
  'C_OrderLine': [
    {
      'M_Product_ID': {'id': 1, 'Name': 'Azalea'},
      'QtyOrdered': 1,
      'PriceActual': 72910,
      'PriceList': 72910,
      'Discount': 0,
      'LineNetAmt': 72910,
      'C_Tax_ID': {'id': 1, 'Name': 'IVA', 'Rate': 19},
    },
  ],
  'C_OrderTax': [impuesto(61269, 11641)],
  'C_Invoice': [
    {'id': 1000004, 'DocStatus': {'id': 'CO'}, 'C_InvoiceTax': [impuesto(61269, 11641)]},
  ],
};

Map<String, Object?> pluginInstalado() => {
  for (final tabla in ['CDS_DTE_DocReferenceType', 'CDS_DTE_ReceptionLog', 'CDS_DTE_Configuration', 'C_DocType', 'C_Invoice'])
    'GET $tabla': registros([]),
};

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();
  setUp(() {
    usar(ChileModule());
    POS.cPosID = 100;
    POS.isPOS = true;
    usuarioController.text = 'ana';
    claveController.text = 'clave';
  });
  tearDown(() {
    CountryModule.current.resetSession();
    usar(PanamaModule());
  });

  Future<Map<String, dynamic>> leerOrden(WidgetTester tester, ServidorFalso servidor) async {
    final context = await contexto(tester);
    final orden = await servidor.usarConCache(tester, () => fetchOrderById(orderId: 1000005, context: context));
    return orden!;
  }

  group('cada país pide solo lo suyo', () {
    for (final (modulo, prohibido, propio) in [(ChileModule(), soloPanama, 'CDS_DTE'), (PanamaModule(), soloChile, 'FE_PAC')]) {
      testWidgets('${modulo.code}: login, clientes y órdenes', (tester) async {
        usar(modulo);
        final context = await contexto(tester);
        final servidor = ServidorFalso({
          ...respuestasDeLogin(),
          'GET C_BPartner': registros([]),
          'GET C_Order': registros([registroOrden()]),
          'GET C_Invoice': registros([]),
        });
        await servidor.usarConCache(tester, () async {
          expect(await usuarioAuth(context: context, forceNewToken: true), true);
          POS.cPosID = null; // sin POS también se piden los tipos de documento
          await usuarioAuth(context: context, forceNewToken: true);
          await BPartnerRepository.instance.refreshPage(context: context);
          await fetchOrdersPage(context: context);
          await fetchOrderById(orderId: 1000005, context: context);
        });
        expect(servidor.urls.where(prohibido.hasMatch), isEmpty);
        expect(servidor.urls.where((u) => u.contains(propio)), isNotEmpty);
        await tester.pump(const Duration(seconds: 10));
      });
    }

    testWidgets('sin el plugin SII el login termina igual y queda registrado', (tester) async {
      final context = await contexto(tester);
      final servidor = ServidorFalso(respuestasDeLogin());
      expect(await servidor.usarConCache(tester, () => usuarioAuth(context: context, forceNewToken: true)), true);
      expect(SiiCapabilities.loaded, true);
      expect(SiiCapabilities.canIssueDte, false);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('cliente', () {
    testWidgets('exige un RUT válido y lo guarda sin puntos ni campos de Panamá', (tester) async {
      final servidor = ServidorFalso(clientes.respuestas());
      await servidor.usar(() async {
        await montar(tester, const BPartnerNewPage(bpartnerName: 'Ana'), conAnimacion: true);
        expect(campo('DV'), findsNothing);
        expect(find.text('Tipo de Persona'), findsNothing);
        await elegir(tester, 'Grupo *', 'Clientes');
        await elegir(tester, 'Tipo ID *', 'Cédula');
        await tester.enterText(campo('Dirección *'), 'Av. Siempre Viva 123');
        ButtonPrimary boton() => tester.widget<ButtonPrimary>(find.byType(ButtonPrimary).last);
        await tester.enterText(campo('RUT *'), '12.345.678-9');
        await tester.pump();
        expect(find.text('RUT inválido: el dígito verificador debería ser 5'), findsOneWidget);
        expect(boton().enable, false);
        await tester.enterText(campo('RUT *'), '12.345.678-5');
        await tester.pump();
        expect(boton().enable, true);
        await tester.tap(find.byType(ButtonPrimary).last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Confirmar'));
        await asentar(tester);
      });
      final enviado = servidor.cuerpo('POST C_BPartner') as Map;
      expect(enviado['TaxID'], '12345678-5');
      expect(enviado.keys, isNot(anyOf(contains('dv'), contains('TipoClienteFE'))));
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('organización', () {
    for (final ancho in [420.0, 1200.0]) {
      testWidgets('Ajustes a $ancho px: RUT con puntos y sin DV', (tester) async {
        final respuestas = organizacion.respuestas();
        ((respuestas['GET AD_OrgInfo'] as Map)['records'] as List).first['TaxID'] = '76543210-3';
        await ServidorFalso(respuestas).usar(() async {
          await montar(tester, const Scaffold(body: SingleChildScrollView(child: OrgSettingsCard())), conAnimacion: true, pantalla: Size(ancho, 3000));
        });
        expect(find.byType(RutField), findsOneWidget);
        expect(textoDe(tester, 'RUT *'), '76.543.210-3');
        expect(campo('DV'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('no lee ni guarda dv', (tester) async {
      final context = await contexto(tester);
      final servidor = ServidorFalso(organizacion.respuestas());
      final datos = await servidor.usar(() => fetchOrganizationSettings(context: context));
      expect(datos!.containsKey('dv'), false);
      await servidor.usar(
        () => saveOrganizationSettings(
          context: context, adOrgId: 11, cLocationId: 72, name: 'Tienda', taxId: '76543210-3', dv: '45', countryId: 263, cityId: 500, cityName: 'Santiago', address1: 'Calle 1'),
      );
      expect(servidor.cuerpo('PUT /models/AD_OrgInfo/uu-org-11'), {'TaxID': '76543210-3'});
    });
  });

  group('orden', () {
    testWidgets('trae los impuestos y el detalle no suma otra vez el IVA incluido', (tester) async {
      final servidor = ServidorFalso({'GET C_Order': registros([registroOrden()]), 'GET C_DocType': registros([]), 'GET C_Invoice': registros([])});
      final orden = await leerOrden(tester, servidor);
      expect(orden['C_OrderTax'], isNotEmpty);
      await servidor.usar(() => montar(tester, OrderDetailPage(order: orden)));
      expect(find.text(r'$72.910'), findsNWidgets(2)); // línea y total
      expect(find.text(r'$61.269'), findsOneWidget);
      expect(find.text('IVA (19%)'), findsNWidgets(2));
      expect(find.text(r'$11.641'), findsOneWidget);
      expect(find.byType(SiiStatusCard), findsOneWidget);
    });

    testWidgets('sin impuestos muestra solo el total', (tester) async {
      final servidor = ServidorFalso({
        'GET C_Order': registros([{...registroOrden(), 'C_OrderTax': null, 'C_Invoice': []}]),
        'GET C_DocType': registros([]),
        'GET C_Invoice': registros([]),
      });
      final orden = await leerOrden(tester, servidor);
      await servidor.usar(() => montar(tester, OrderDetailPage(order: orden)));
      expect(find.text(r'$72.910'), findsNWidgets(2));
      expect(find.text(r'$0'), findsNothing);
    });
  });

  group('impresión de la venta', () {
    Future<void> imprimir(WidgetTester tester, Map<String, Object?> respuestas, [String? boton]) async {
      final servidor = ServidorFalso({
        ...respuestas,
        'GET /models/C_Invoice/1000004': {'C_DocType_ID': {'id': 200}, 'DTE_Folio': respuestas['folio']},
        'GET /models/C_DocType/200': {'CDS_DTE_DocReferenceType_ID': {'id': 9}},
        'GET /models/CDS_DTE_DocReferenceType/9': {'Value': '39'},
      });
      final context = await contexto(tester);
      final orden = {...registroOrden(), 'DocStatus': 'CO', 'bpartner': {'name': 'Standard'}};
      await servidor.usar(() async {
        await SiiCapabilities.load();
        final fin = printPosBoleta(context, orden);
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        if (boton != null) await tester.tap(find.text(boton));
        await tester.pumpAndSettle();
        await fin;
      });
    }

    testWidgets('sin plugin solo ofrece el comprobante provisorio y no queda pendiente', (tester) async {
      await imprimir(tester, const {}, 'Cancelar');
      expect(await PendingBoletaStore.instance.load(), isEmpty);
    });

    testWidgets('sin folio queda como boleta pendiente y se marca en el historial', (tester) async {
      await imprimir(tester, pluginInstalado(), 'Más tarde');
      expect((await PendingBoletaStore.instance.load()).single.orderId, 1000005);
      await montar(tester, Material(child: CountryModule.current.orderBadge(const {'id': 1000005})!));
      expect(find.text('Boleta pendiente'), findsOneWidget);
      usar(PanamaModule());
      expect(CountryModule.current.orderBadge(const {'id': 1000005}), null);
    });

    Map<String, Object?> conTimbre(String ted) => {
      ...pluginInstalado(),
      'folio': '1234',
      'GET CDS_DTE_ReceptionLog': registros([{'XMLTED': ted}]),
    };

    testWidgets('con folio y timbre imprime la boleta y sale de las pendientes', (tester) async {
      const canal = MethodChannel('net.nfet.printing');
      final impresos = <Uint8List>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (llamada) async {
        if (llamada.method == 'listPrinters') return const [];
        if (llamada.method == 'sharePdf') impresos.add((llamada.arguments as Map)['doc'] as Uint8List);
        return 1;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      await PendingBoletaStore.instance.upsert(orderId: 1000005);
      await imprimir(tester, conTimbre(tedDePrueba()));
      final texto = describirPdf(impresos.single);
      expect(texto, contains('BOLETA ELECTRÓNICA N° 1234'));
      expect(texto, contains('Timbre Electrónico SII'));
      expect(await PendingBoletaStore.instance.load(), isEmpty);
    });

    testWidgets('si el timbre no se puede imprimir avisa y la boleta queda pendiente', (tester) async {
      await imprimir(tester, conTimbre(tedDePrueba(folio: '99')));
      expect((await PendingBoletaStore.instance.load()).single.orderId, 1000005);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  test('el historial toma el IVA de la orden; Panamá sigue restando las líneas', () {
    final orden = {...registroOrden(), 'GrandTotal': 72910, 'TotalLines': 72910};
    expect(CountryModule.current.orderTotals(orden), (subtotal: 61269.0, tax: 11641.0));
    expect(CountryModule.current.orderTotals({...orden, 'C_OrderTax': [], 'C_Invoice': []}), (subtotal: 72910.0, tax: 0.0));
    usar(PanamaModule());
    expect(CountryModule.current.orderTotals({...orden, 'GrandTotal': 107, 'TotalLines': 100}), (subtotal: 100.0, tax: 7.0));
  });

  test('negativos con el signo antes del símbolo, solo en Chile', () {
    expect(Money.current.screen(-1500), r'-$1.500');
    usar(PanamaModule());
    expect(Money.current.screen(-1500), r'$-1,500.00');
  });
}
