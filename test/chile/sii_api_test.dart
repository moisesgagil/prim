import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:primware/API/endpoint.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/country/chile/sii/sii_api.dart';
import 'package:primware/country/chile/sii/sii_capabilities.dart';
import 'package:primware/country/chile/sii/sii_document.dart';
import 'package:primware/country/chile/sii/sii_fields.dart';
import 'package:primware/country/chile/sii/sii_session.dart';
import 'package:primware/API/token.api.dart';

http.Response jsonResponse(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});

/// Servidor simulado para la factura 500 (tipo de documento 117 → DTE [dteCode]).
///
/// [logs] es la respuesta de `CDS_DTE_ReceptionLog` en cada consulta, en orden (la última se
/// repite). [requested] recibe las rutas consultadas que no son sondeos de capacidades.
MockClient server({
  bool plugin = true,
  bool ted = true,
  String dteCode = '39',
  String? folio,
  List<Map<String, dynamic>?> logs = const [null],
  int invoiceStatus = 200,
  List<String>? requested,
}) {
  var logCall = 0;
  return MockClient((request) async {
    final params = request.url.queryParameters;
    final path = request.url.path.replaceFirst('/api/v1/models/', '');
    if (params.containsKey(r'$top') && !params.containsKey(r'$filter')) {
      // Sondeos de SiiCapabilities.
      if (!plugin) return http.Response('', 404);
      if (!ted && params[r'$select'] == SiiTed.column) return http.Response('', 400);
      return jsonResponse({'records': []});
    }
    requested?.add(path);
    switch (path) {
      case 'C_Invoice/500':
        if (invoiceStatus != 200) return http.Response('', invoiceStatus);
        return jsonResponse({
          'id': 500,
          'C_DocType_ID': {'id': 117},
          'DTE_Folio': ?folio,
        });
      case 'C_DocType/117':
        return jsonResponse({'id': 117, 'CDS_DTE_DocReferenceType_ID': {'id': 5}});
      case 'CDS_DTE_DocReferenceType/5':
        return jsonResponse({'id': 5, 'Value': dteCode});
      case 'CDS_DTE_ReceptionLog':
        expect(params[r'$filter'], 'C_Invoice_ID eq 500');
        expect(params[r'$orderby'], 'Created desc');
        expect(params[r'$select']!.contains('XMLTED'), ted);
        final log = logs[logCall < logs.length ? logCall : logs.length - 1];
        logCall++;
        return jsonResponse({'records': [?log]});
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

  Future<void> loadCapabilities(MockClient client) => SiiCapabilities.load(client: client);

  group('SiiDocument.status', () {
    test('orden de prioridad', () {
      expect(const SiiDocument.unavailable().status, SiiDocStatus.notAvailable);
      expect(const SiiDocument(dteCode: '33', folio: '1', ted: '<TED/>').status, SiiDocStatus.notElectronic);
      expect(const SiiDocument(dteCode: '39').status, SiiDocStatus.pendingFolio);
      expect(const SiiDocument(dteCode: '39', folio: '12').status, SiiDocStatus.pendingTed);
      expect(const SiiDocument(dteCode: '41', folio: '12', ted: '<TED/>').status, SiiDocStatus.ready);
      expect(
        const SiiDocument(dteCode: '39', folio: '12', ted: '<TED/>', error: 'Folio fuera de rango').status,
        SiiDocStatus.rejected,
      );
    });

    test('rechazo por DTE_STATUS: códigos del SII y STATUS de carga distinto de 0', () {
      SiiDocStatus withStatus(String status) =>
          SiiDocument(dteCode: '39', folio: '12', ted: '<TED/>', logStatus: status).status;
      expect(withStatus('RCH'), SiiDocStatus.rejected);
      expect(withStatus('rfr'), SiiDocStatus.rejected);
      expect(withStatus('5'), SiiDocStatus.rejected);
      expect(withStatus('0'), SiiDocStatus.ready);
      expect(withStatus('EPR'), SiiDocStatus.ready);
      expect(withStatus('DOK'), SiiDocStatus.ready);
    });

    test('solo lo listo se imprime como boleta; pendientes no son finales', () {
      const pending = SiiDocument(dteCode: '39', folio: '12');
      expect(pending.isStamped, false);
      expect(pending.isFinal, false);
      expect(pending.canBecomeBoleta, true);
      const rejected = SiiDocument(dteCode: '39', folio: '12', ted: '<TED/>', logStatus: 'RCH');
      expect(rejected.isStamped, false);
      expect(rejected.isFinal, true);
      expect(const SiiDocument.unavailable().canBecomeBoleta, false);
    });
  });

  test('saleInvoiceId: ignora notas de crédito y facturas anuladas', () {
    expect(
      SiiApi.saleInvoiceId({
        'C_Invoice': [
          {'id': 1, 'RelatedInvoice_ID': {'id': 9}, 'DocStatus': 'CO'},
          {'id': 2, 'DocStatus': {'id': 'VO'}},
          {'id': 3, 'DocStatus': 'CO'},
        ],
      }),
      3,
    );
    expect(SiiApi.saleInvoiceId({'C_Invoice': []}), isNull);
    expect(SiiApi.saleInvoiceId({}), isNull);
  });

  test('sin plugin: no consulta nada y queda notAvailable', () async {
    final requested = <String>[];
    final client = server(plugin: false, requested: requested);
    await loadCapabilities(client);
    final document = await SiiApi.fetchDocument(500, client: client);
    expect(document.status, SiiDocStatus.notAvailable);
    expect(requested, isEmpty);
  });

  test('boleta completa: folio, TED y estado del último log', () async {
    final client = server(
      folio: '1234',
      logs: [
        {'DTE_STATUS': 'EPR', 'DTE_TRACKID': '987654', 'DTE_ERROR': '', 'XMLTED': '<TED version="1.0"/>'},
      ],
    );
    await loadCapabilities(client);
    final document = await SiiApi.fetchDocument(500, client: client);
    expect(document.status, SiiDocStatus.ready);
    expect(document.dteCode, '39');
    expect(document.folio, '1234');
    expect(document.trackId, '987654');
    expect(document.ted, '<TED version="1.0"/>');
    expect(document.error, isNull);
  });

  test('sin columna XMLTED: no la pide y queda pendingTed', () async {
    final client = server(ted: false, folio: '1234', logs: [
      {'DTE_STATUS': '0', 'DTE_TRACKID': '1'},
    ]);
    await loadCapabilities(client);
    final document = await SiiApi.fetchDocument(500, client: client);
    expect(document.status, SiiDocStatus.pendingTed);
  });

  test('tipo de documento sin boleta (33): notElectronic', () async {
    final client = server(dteCode: '33', folio: '10');
    await loadCapabilities(client);
    expect((await SiiApi.fetchDocument(500, client: client)).status, SiiDocStatus.notElectronic);
  });

  test('el código DTE del tipo de documento se consulta una sola vez por sesión', () async {
    final requested = <String>[];
    final client = server(folio: '1', requested: requested);
    await loadCapabilities(client);
    await SiiApi.fetchDocument(500, client: client);
    await SiiApi.fetchDocument(500, client: client);
    expect(requested.where((p) => p == 'C_DocType/117').length, 1);
  });

  test('error al leer la factura: usa el DTE del POS y queda pendiente, sin excepción', () async {
    final client = server(invoiceStatus: 500);
    await SiiSession.load(client: server()); // posDteCode = null (POS 135 sin datos en este mock)
    await loadCapabilities(client);
    final document = await SiiApi.fetchDocument(500, client: client);
    expect(document.folio, isNull);
    expect(document.status, SiiDocStatus.notElectronic);
  });

  test('pollDocument reintenta hasta que llega el TED', () async {
    final client = server(folio: '77', logs: [
      null,
      {'DTE_STATUS': '0'},
      {'DTE_STATUS': 'EPR', 'XMLTED': '<TED/>'},
    ]);
    await loadCapabilities(client);
    final attempts = <SiiDocStatus>[];
    final document = await SiiApi.pollDocument(
      500,
      client: client,
      delays: const [Duration.zero, Duration.zero, Duration.zero, Duration.zero],
      onAttempt: (d) {
        attempts.add(d.status);
        return true;
      },
    );
    expect(document.status, SiiDocStatus.ready);
    expect(attempts, [SiiDocStatus.pendingTed, SiiDocStatus.pendingTed]);
  });

  test('pollDocument se rinde al agotar las esperas y para si onAttempt devuelve false', () async {
    final client = server(folio: '77');
    await loadCapabilities(client);
    final exhausted = await SiiApi.pollDocument(500, client: client, delays: const [Duration.zero, Duration.zero]);
    expect(exhausted.status, SiiDocStatus.pendingTed);

    var calls = 0;
    await SiiApi.pollDocument(
      500,
      client: client,
      delays: const [Duration.zero, Duration.zero],
      onAttempt: (_) {
        calls++;
        return false;
      },
    );
    expect(calls, 1);
  });
}
