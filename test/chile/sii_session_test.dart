import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:primware/API/endpoint.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/country/chile/sii/sii_capabilities.dart';
import 'package:primware/country/chile/sii/sii_session.dart';
import 'package:primware/API/token.api.dart';

http.Response jsonResponse(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});

/// Respuesta real de `AD_Org/12` (Store Central) en https://localhost:8443 con la consulta de
/// [SiiSession.emitterUri].
const adOrg12 = {
  'id': 12,
  'Name': 'Store Central',
  'AD_OrgInfo': [
    {
      'C_Location_ID': {'id': 121, 'Address1': '1000 Main Street', 'City': 'Westport', 'Address3': 'Santiago'},
      'TaxID': '76543210-3',
    },
  ],
};

/// Servidor simulado. Sin plugin: 404/400 en todo lo del SII.
/// [requested] recibe las rutas consultadas que no son sondeos de capacidades.
MockClient server({bool plugin = false, String dteCode = '39', int emitterStatus = 200, List<String>? requested}) {
  return MockClient((request) async {
    final path = request.url.path.replaceFirst('/api/v1/models/', '');
    if (request.url.queryParameters.containsKey(r'$top')) {
      // Sondeos de SiiCapabilities.
      if (plugin) return jsonResponse({'records': []});
      return http.Response('', path == 'C_DocType' || path == 'C_Invoice' ? 400 : 404);
    }
    requested?.add(path); // solo consultas que no son sondeos
    switch (path) {
      case 'AD_Org/12':
        return emitterStatus == 200 ? jsonResponse(adOrg12) : http.Response('', emitterStatus);
      case 'CDS_DTE_Configuration':
        return jsonResponse({
          'records': [
            {'id': 1, 'AD_Org_ID': {'id': 0}, 'IsActive': true, 'EconomicActivity': 'Giro global'},
            {'id': 9, 'AD_Org_ID': {'id': 12}, 'IsActive': false, 'EconomicActivity': 'Inactiva'},
            {
              'id': 4,
              'AD_Org_ID': {'id': 12},
              'IsActive': true,
              'EconomicActivity': 'Venta al por menor de plantas',
              'Acteco1': '477310',
              'NroResol': '80',
              'ResolutionDate': '2014-08-22',
            },
          ],
        });
      case 'C_DocType/135':
        return jsonResponse({'id': 135, 'C_DocTypeInvoice_ID': {'id': 117}});
      case 'C_DocType/117':
        return jsonResponse({'id': 117, 'CDS_DTE_DocReferenceType_ID': {'id': 5}});
      case 'CDS_DTE_DocReferenceType/5':
        return jsonResponse({'id': 5, 'Value': dteCode});
    }
    return http.Response('', 404);
  });
}

void main() {
  setUp(() {
    SiiSession.reset();
    Token.auth = 'Bearer test';
    Token.organitation = 12;
    Base.baseURL = 'https://example.invalid';
    POS.docTypeID = 135;
  });

  test('sin plugin: emisor desde AD_Org/AD_OrgInfo y sin consultar tablas del SII', () async {
    final requested = <String>[];
    await SiiSession.load(client: server(requested: requested));

    final emitter = SiiSession.emitter!;
    expect(emitter.legalName, 'Store Central');
    expect(emitter.formattedRut, '76.543.210-3');
    expect(emitter.fullAddress, '1000 Main Street, Santiago, Westport');
    expect(emitter.giro, isNull);
    expect(emitter.actecos, isEmpty);
    expect(emitter.missing, isEmpty);
    expect(SiiSession.posDteCode, isNull);
    expect(SiiCapabilities.canIssueDte, false);

    // Fuera de los sondeos, solo se consultó la organización: nada de configuración ni DTE.
    expect(requested, ['AD_Org/12']);
  });

  test('con plugin: giro y resolución de la configuración de la org; DTE del POS', () async {
    await SiiSession.load(client: server(plugin: true));

    final emitter = SiiSession.emitter!;
    expect(emitter.giro, 'Venta al por menor de plantas');
    expect(emitter.actecos, ['477310']);
    expect(emitter.resolutionNumber, '80');
    expect(emitter.resolutionDate, DateTime(2014, 8, 22));
    expect(SiiSession.posDteCode, '39');
  });

  test('POS configurado para factura (33): se guarda el código y se avisa', () async {
    await SiiSession.load(client: server(plugin: true, dteCode: '33'));
    expect(SiiSession.posDteCode, '33');
    expect(CurrentLogMessage.log.last['message'], contains('DTE 33'));
    expect(CurrentLogMessage.log.last['level'], 'WARNING');
  });

  test('configuración: la de la org gana a la global; se ignoran inactivas; menor ID', () {
    final records = [
      {'id': 1, 'AD_Org_ID': {'id': 0}, 'IsActive': true},
      {'id': 9, 'AD_Org_ID': {'id': 12}, 'IsActive': true},
      {'id': 4, 'AD_Org_ID': 12, 'IsActive': true},
      {'id': 2, 'AD_Org_ID': {'id': 12}, 'IsActive': false},
      {'id': 3, 'AD_Org_ID': {'id': 13}, 'IsActive': true},
    ];
    expect(SiiSession.selectConfiguration(records, 12)?['id'], 4);
    expect(SiiSession.selectConfiguration(records, 99)?['id'], 1);
    expect(SiiSession.selectConfiguration([], 12), isNull);
  });

  test('emitterFor guarda el emisor y no vuelve a consultarlo', () async {
    final requested = <String>[];
    final client = server(requested: requested);
    final first = await SiiSession.emitterFor(12, client: client);
    final second = await SiiSession.emitterFor(12, client: client);
    expect(first?.legalName, 'Store Central');
    expect(identical(first, second), true);
    expect(requested.where((p) => p == 'AD_Org/12').length, 1);
  });

  test('error del servidor: sin emisor y sin excepción', () async {
    await SiiSession.load(client: server(emitterStatus: 500));
    expect(SiiSession.emitter, isNull);
    expect(await SiiSession.emitterFor(12, client: server(emitterStatus: 500)), isNull);
  });

  test('sin sesión no consulta', () async {
    Token.auth = null;
    final requested = <String>[];
    expect(await SiiSession.emitterFor(12, client: server(requested: requested)), isNull);
    expect(requested, isEmpty);
  });

  test('reset limpia emisor, DTE del POS y capacidades', () async {
    await SiiSession.load(client: server(plugin: true));
    expect(SiiSession.emitter, isNotNull);
    SiiSession.reset();
    expect(SiiSession.emitter, isNull);
    expect(SiiSession.posDteCode, isNull);
    expect(SiiCapabilities.loaded, false);
  });

  test('RUT del emisor faltante o inválido queda registrado como faltante', () {
    const emitter = SiiEmitter(orgId: 11, legalName: 'HQ', rut: '?', address: 'Calle 1');
    expect(emitter.missing, ['AD_OrgInfo.TaxID (RUT válido)', 'C_Location.Address3 (comuna)']);
  });
}
