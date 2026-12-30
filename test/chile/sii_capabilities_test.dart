import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:primware/API/endpoint.dart';
import 'package:primware/country/chile/sii/sii_capabilities.dart';
import 'package:primware/country/chile/sii/sii_fields.dart';
import 'package:primware/API/token.api.dart';

/// Responde según la tabla y las columnas que pide cada sondeo.
http.Response Function(http.Request) byPath(Map<String, int> statusByPath, {int fallback = 404}) {
  return (request) {
    final path = request.url.path.split('/').last;
    final status = statusByPath[path] ?? fallback;
    return http.Response(status == 200 ? '{"records":[],"row-count":0}' : '', status);
  };
}

void main() {
  setUp(() {
    SiiCapabilities.reset();
    Token.auth = 'Bearer test';
    Base.baseURL = 'https://example.invalid';
  });

  test('sin plugin (404 en tablas, 400 en columnas) nada queda disponible', () async {
    final requested = <Uri>[];
    final client = MockClient((request) async {
      requested.add(request.url);
      final path = request.url.path.split('/').last;
      final isStandardTable = path == 'C_DocType' || path == 'C_Invoice';
      return http.Response('', isStandardTable ? 400 : 404);
    });

    await SiiCapabilities.load(client: client);

    expect(requested.length, SiiCapability.values.length);
    expect(SiiCapabilities.loaded, true);
    expect(SiiCapabilities.canIssueDte, false);
    expect(SiiCapabilities.canReadStatus, false);
    expect(SiiCapabilities.canPrintStamp, false);
    expect(SiiCapabilities.detail(SiiCapability.invoiceFolio), 'HTTP 400');
    expect(SiiCapabilities.detail(SiiCapability.receptionLog), 'HTTP 404');
    expect(CurrentLogMessage.log.last['level'], 'WARNING');
    expect(CurrentLogMessage.log.last['tag'], 'SII');
  });

  test('con plugin (200 en todo) todas las capacidades quedan disponibles', () async {
    await SiiCapabilities.load(client: MockClient((request) async => byPath({}, fallback: 200)(request)));

    for (final capability in SiiCapability.values) {
      expect(SiiCapabilities.has(capability), true, reason: capability.name);
    }
    expect(SiiCapabilities.canIssueDte, true);
    expect(SiiCapabilities.canReadStatus, true);
    expect(SiiCapabilities.canPrintStamp, true);
    expect(CurrentLogMessage.log.last['level'], 'INFO');
  });

  test('canIssueDte exige tipo de DTE, vínculo en C_DocType y folio', () async {
    await SiiCapabilities.load(
      client: MockClient(
        (request) async => byPath({SiiTables.docReferenceType: 200, 'C_DocType': 200, 'C_Invoice': 400})(request),
      ),
    );
    expect(SiiCapabilities.has(SiiCapability.docReferenceType), true);
    expect(SiiCapabilities.has(SiiCapability.docTypeLink), true);
    expect(SiiCapabilities.has(SiiCapability.invoiceFolio), false);
    expect(SiiCapabilities.canIssueDte, false);
  });

  test('timeout y error de red quedan como no disponibles, sin lanzar', () async {
    await SiiCapabilities.load(
      client: MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 20),
    );
    expect(SiiCapabilities.detail(SiiCapability.ted), 'timeout');
    expect(SiiCapabilities.canIssueDte, false);

    await SiiCapabilities.load(client: MockClient((_) async => throw http.ClientException('sin red')));
    expect(SiiCapabilities.detail(SiiCapability.ted), startsWith('error:'));
    expect(SiiCapabilities.has(SiiCapability.ted), false);
  });

  test('sin sesión no consulta nada', () async {
    Token.auth = null;
    var calls = 0;
    await SiiCapabilities.load(client: MockClient((_) async {
      calls++;
      return http.Response('', 200);
    }));
    expect(calls, 0);
    expect(SiiCapabilities.loaded, false);
    expect(SiiCapabilities.detail(SiiCapability.ted), 'sin sondear');
  });

  test('reset durante la carga descarta el resultado (cambio de sesión)', () async {
    final gate = Completer<void>();
    final load = SiiCapabilities.load(
      client: MockClient((_) async {
        await gate.future;
        return http.Response('', 200);
      }),
    );
    SiiCapabilities.reset(); // p. ej. handle401 o cerrar sesión
    gate.complete();
    await load;
    expect(SiiCapabilities.loaded, false);
    expect(SiiCapabilities.canIssueDte, false);
  });

  test('reset limpia lo cargado', () async {
    await SiiCapabilities.load(client: MockClient((request) async => byPath({}, fallback: 200)(request)));
    expect(SiiCapabilities.canIssueDte, true);
    SiiCapabilities.reset();
    expect(SiiCapabilities.loaded, false);
    expect(SiiCapabilities.canIssueDte, false);
  });

  test('los sondeos piden una fila y solo columnas de sii_fields', () {
    for (final capability in SiiCapability.values) {
      final uri = SiiCapabilities.probeUri(capability);
      expect(uri.queryParameters[r'$top'], '1', reason: capability.name);
      expect(uri.queryParameters[r'$select'], isNotEmpty, reason: capability.name);
      expect(uri.queryParameters.containsKey(r'$expand'), false, reason: capability.name);
    }
    expect(SiiCapabilities.probeUri(SiiCapability.invoiceFolio).queryParameters[r'$select'], SiiColumns.invoiceFolio);
    expect(SiiCapabilities.probeUri(SiiCapability.ted).path, endsWith('/${SiiTed.table}'));
    expect(SiiCapabilities.probeUri(SiiCapability.ted).queryParameters[r'$select'], SiiTed.column);
  });
}
