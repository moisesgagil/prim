// Peticiones y datos de la facturación electrónica de Panamá (PAC/DGI).
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:primware/API/fe.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/views/Home/order/my_order_print_generator.dart';
import 'package:primware/views/Home/order/order_funtions.dart';

import 'apoyo.dart';

const urlConfig =
    '/api/v1/models/FE_PAC_Config?\$filter=AD_Org_ID eq 11 OR AD_Org_ID eq 0'
    '&\$select=AD_Org_ID,FE_PAC_ID&\$orderby=FE_PAC_Config_ID&\$top=100&\$skip=';

Future<void> main() async {
  await prepararEntorno();

  group('sesión del PAC', () {
    test('pide la configuración por páginas y luego el PAC de la organización', () async {
      final servidor = ServidorFalso({
        'GET FE_PAC_Config': (http.Request r) => r.url.toString().endsWith('skip=0')
            ? {
                'row-count': 2,
                'records': [
                  {
                    'id': 1,
                    'AD_Org_ID': {'id': 0},
                    'FE_PAC_ID': {'id': 70},
                  },
                ],
              }
            : {
                'row-count': 2,
                'records': [
                  {
                    'id': 2,
                    'AD_Org_ID': {'id': 11},
                    'FE_PAC_ID': {'id': 71},
                  },
                ],
              },
        'GET FE_PAC': registros([
          {
            'FE_LegalName': ' Proveedor PAC S.A. ',
            'TaxID': '155709723-2-2021',
            'FE_Resolution': '201-9721',
            'FE_ResolutionDate': '2021-10-12',
          },
        ]),
      });
      await servidor.usar(loadFESession);

      expect(servidor.urls, [
        'GET ${urlConfig}0',
        'GET ${urlConfig}1',
        'GET /api/v1/models/FE_PAC?\$filter=FE_PAC_ID eq 71&\$select=FE_LegalName,TaxID,FE_Resolution,FE_ResolutionDate',
      ]);
      expect(servidor.pedidos.map((r) => r.headers['Authorization']).toSet(), {'Bearer prueba'});
      expect(FESession.hasFEConfig, true);
      expect(FESession.configId, 2);
      expect(FESession.organizationId, 11);
      expect(FESession.pacId, 71);
      expect(FESession.legalName, 'Proveedor PAC S.A.');
      expect(FESession.taxId, '155709723-2-2021');
      expect(FESession.resolution, '201-9721');
      expect(FESession.resolutionDate, DateTime(2021, 10, 12));
    });

    test('sin token u organización no pide nada y limpia la sesión anterior', () async {
      sesionPAC();
      Token.organitation = null;
      final servidor = ServidorFalso();
      await servidor.usar(loadFESession);
      expect(servidor.urls, isEmpty);
      expect(FESession.hasFEConfig, false);
      expect(FESession.legalName, null);
    });

    test('si las tablas no existen deja la sesión sin FE y lo registra como WARNING', () async {
      sesionPAC();
      CurrentLogMessage.log.clear();
      await ServidorFalso().usar(loadFESession);
      expect(FESession.hasFEConfig, false);
      expect(CurrentLogMessage.log.single['level'], 'WARNING');
      expect(CurrentLogMessage.log.single['tag'], 'FE');
    });
  });

  group('datos FE de la factura', () {
    test('usa la factura original y su última respuesta', () async {
      final servidor = ServidorFalso({
        'GET C_Invoice': registros([
          {
            'id': 800,
            'RelatedInvoice_ID': {'id': 900},
            'FE_InvoiceResponseLog': [
              {'id': 99, 'FE_ResponseQR': 'nota de crédito'},
            ],
          },
          {
            'id': 900,
            'FE_FiscalInvoiceNumber': 'CUFE-FACTURA',
            'FE_InvoiceResponseLog': [
              {'id': 5, 'FE_ResponseCode': '500', 'FE_ResponseQR': 'vieja'},
              {
                'id': 7,
                'FE_ResponseCode': 200,
                'FE_ResponseMessage': 'Autorizado',
                'FE_ResponseCUFE': 'CUFE-RESPUESTA',
                'FE_NroProtocoloAutorizacion': '2026-1',
                'FE_ResponseQR': 'https://dgi-fep.mef.gob.pa/qr',
              },
              {'id': 6, 'FE_ResponseQR': 'intermedia'},
            ],
          },
        ]),
      });
      final info = await servidor.usar(() => fetchElectronicInvoiceInfo(orderId: 245));

      expect(servidor.urls, ['GET /api/v1/models/C_Invoice?\$filter=C_Order_ID eq 245&\$expand=FE_InvoiceResponseLog']);
      expect(info!.remove('invoice')['id'], 900);
      expect(info, {
        'responseCode': '200',
        'responseMessage': 'Autorizado',
        'cufe': 'CUFE-RESPUESTA',
        'protocolo': '2026-1',
        'url': 'https://dgi-fep.mef.gob.pa/qr',
        'cInvoiceID': 900,
      });
    });

    test('sin CUFE en la respuesta usa el de la factura', () async {
      final servidor = ServidorFalso({
        'GET C_Invoice': registros([
          {
            'id': 900,
            'FE_FiscalInvoiceNumber': 'CUFE-FACTURA',
            'FE_InvoiceResponseLog': [
              {'id': 1},
            ],
          },
        ]),
      });
      final info = await servidor.usar(() => fetchElectronicInvoiceInfo(orderId: 245));
      expect(info!['cufe'], 'CUFE-FACTURA');
      expect(info['responseCode'], '');
      expect(info['url'], '');
    });

    test('sin factura, sin respuestas o con error devuelve null', () async {
      for (final respuesta in <Object>[
        registros([]),
        registros([
          {'id': 900, 'FE_InvoiceResponseLog': []},
        ]),
        http.Response('', 500),
      ]) {
        final servidor = ServidorFalso({'GET C_Invoice': respuesta});
        expect(await servidor.usar(() => fetchElectronicInvoiceInfo(orderId: 245)), null);
      }
    });

    testWidgets('los tickets consultan la FE por la orden cuando no se les pasa', (tester) async {
      sesionPAC();
      final context = await contexto(tester);
      final servidor = ServidorFalso({
        'GET C_Invoice': registros([
          {
            'id': 900,
            'FE_InvoiceResponseLog': [
              {'id': 1, 'FE_ResponseCUFE': 'CUFE-1', 'FE_ResponseQR': 'https://dgi-fep.mef.gob.pa/qr'},
            ],
          },
        ]),
      });
      final orden = {'id': 245, 'DocumentNo': '1', 'TotalLines': 0, 'GrandTotal': 0};
      await servidor.usar(() async {
        expect(describirPdf(await generatePOSTicket(orden, context: context)), contains('CUFE-1'));
        expect(describirPdf(await generateOrderTicket(orden, context: context)), contains('CUFE-1'));
      });
      expect(servidor.urls, hasLength(2));
    });
  });

  group('sincronizar FE', () {
    test('ejecuta factelecsyncinvoice con la factura', () async {
      final servidor = ServidorFalso({
        'POST /processes/factelecsyncinvoice': {'isError': false, 'summary': 'Enviada'},
      });
      final resultado = await servidor.usar(() => syncFEProcess(cInvoiceID: 900));
      expect(servidor.urls, ['POST /api/v1/processes/factelecsyncinvoice']);
      expect(servidor.cuerpo('POST /processes/factelecsyncinvoice'), {'C_Invoice_ID': 900});
      expect(resultado, {'success': true, 'isError': false, 'summary': 'Enviada'});
    });

    test('rechazo del ERP y error HTTP', () async {
      var servidor = ServidorFalso({
        'POST /processes/factelecsyncinvoice': {'isError': true, 'summary': 'RUC inválido'},
      });
      expect(await servidor.usar(() => syncFEProcess(cInvoiceID: 900)), {
        'success': true,
        'isError': true,
        'summary': 'RUC inválido',
      });
      servidor = ServidorFalso({'POST /processes/factelecsyncinvoice': http.Response('', 500)});
      expect(await servidor.usar(() => syncFEProcess(cInvoiceID: 900)), {'success': false});
    });
  });
}
