import 'dart:async';

import 'package:http/http.dart' as http;

import '../../../API/endpoint.dart';
import '../../../API/token.api.dart';
import 'sii_fields.dart';

/// Partes del plugin SII que Prim necesita.
enum SiiCapability {
  /// Tabla `CDS_DTE_DocReferenceType`.
  docReferenceType,

  /// Columna `C_DocType.CDS_DTE_DocReferenceType_ID`.
  docTypeLink,

  /// Columna `C_Invoice.DTE_Folio`.
  invoiceFolio,

  /// Tabla `CDS_DTE_ReceptionLog` con sus columnas de estado.
  receptionLog,

  /// Columna del TED (`SiiTed.table` / `SiiTed.column`).
  ted,

  /// Tabla `CDS_DTE_Configuration` (datos del emisor).
  configuration,
}

class SiiProbeResult {
  const SiiProbeResult(this.available, this.detail);

  final bool available;

  /// `HTTP 200`, `HTTP 404`, `timeout`, etc. Se muestra en la vista de debug.
  final String detail;
}

/// Qué partes del plugin SII existen en el servidor conectado.
///
/// El REST de iDempiere hace fallar la consulta COMPLETA si un `$select`/`$expand` nombra una
/// tabla o columna inexistente (404/400). Por eso el resto de la capa SII consulta estas
/// capacidades antes de pedir campos del plugin, y nunca los mezcla con consultas estándar.
class SiiCapabilities {
  SiiCapabilities._();

  static const Duration probeTimeout = Duration(seconds: 10);

  static Map<SiiCapability, SiiProbeResult> _results = const {};
  static int _generation = 0;

  static bool get loaded => _results.isNotEmpty;

  static bool has(SiiCapability capability) => _results[capability]?.available ?? false;

  static String detail(SiiCapability capability) => _results[capability]?.detail ?? 'sin sondear';

  /// Lo mínimo para saber si una venta genera DTE y leer su folio.
  static bool get canIssueDte =>
      has(SiiCapability.docReferenceType) && has(SiiCapability.docTypeLink) && has(SiiCapability.invoiceFolio);

  static bool get canReadStatus => has(SiiCapability.receptionLog);

  static bool get canPrintStamp => has(SiiCapability.ted);

  static void reset() {
    _generation++;
    _results = const {};
  }

  /// Consulta de prueba de cada capacidad: `$top=1` y solo las columnas que se van a usar.
  static Uri probeUri(SiiCapability capability) {
    switch (capability) {
      case SiiCapability.docReferenceType:
        return Uri.parse('${EndPoints.model(SiiTables.docReferenceType)}?\$top=1&\$select=${SiiColumns.dteCode}');
      case SiiCapability.docTypeLink:
        return Uri.parse('${EndPoints.cDocType}?\$top=1&\$select=${SiiColumns.docTypeDteReference}');
      case SiiCapability.invoiceFolio:
        return Uri.parse('${EndPoints.cInvoice}?\$top=1&\$select=${SiiColumns.invoiceFolio}');
      case SiiCapability.receptionLog:
        final columns = [
          SiiColumns.logInvoice,
          SiiColumns.logStatus,
          SiiColumns.logTrackId,
          SiiColumns.logError,
          SiiColumns.logTimestamp,
        ].join(',');
        return Uri.parse('${EndPoints.model(SiiTables.receptionLog)}?\$top=1&\$select=$columns');
      case SiiCapability.ted:
        return Uri.parse('${EndPoints.model(SiiTed.table)}?\$top=1&\$select=${SiiTed.column}');
      case SiiCapability.configuration:
        final columns = [
          SiiColumns.configGiro,
          ...SiiColumns.configActecos,
          SiiColumns.configResolutionNumber,
          SiiColumns.configResolutionDate,
        ].join(',');
        return Uri.parse('${EndPoints.model(SiiTables.configuration)}?\$top=1&\$select=$columns');
    }
  }

  /// Sondea todas las capacidades en paralelo. Nunca lanza excepciones: lo que falle queda
  /// como no disponible y se registra en el log con tag `SII`.
  static Future<void> load({http.Client? client, Duration timeout = probeTimeout}) async {
    reset();
    final generation = _generation;
    final token = Token.auth;
    if (token == null || Base.baseURL == null) return;

    final transport = client ?? http.Client();
    try {
      final headers = {'Content-Type': 'application/json; charset=UTF-8', 'Authorization': token};
      final entries = await Future.wait(
        SiiCapability.values.map((capability) async {
          return MapEntry(capability, await _probe(transport, capability, headers, timeout));
        }),
      );
      if (generation != _generation || token != Token.auth) return; // la sesión cambió mientras tanto
      _results = Map.unmodifiable(Map.fromEntries(entries));

      final summary = SiiCapability.values.map((c) => '${c.name}=${detail(c)}').join(', ');
      CurrentLogMessage.add(
        'SII capacidades: $summary',
        level: canIssueDte ? 'INFO' : 'WARNING',
        tag: 'SII',
      );
    } finally {
      if (client == null) transport.close();
    }
  }

  static Future<SiiProbeResult> _probe(
    http.Client transport,
    SiiCapability capability,
    Map<String, String> headers,
    Duration timeout,
  ) async {
    try {
      final response = await transport.get(probeUri(capability), headers: headers).timeout(timeout);
      return SiiProbeResult(response.statusCode == 200, 'HTTP ${response.statusCode}');
    } on TimeoutException {
      return const SiiProbeResult(false, 'timeout');
    } catch (e) {
      return SiiProbeResult(false, 'error: $e');
    }
  }
}
