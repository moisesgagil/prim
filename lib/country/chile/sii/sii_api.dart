import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../API/endpoint.dart';
import '../../../API/token.api.dart';
import 'sii_capabilities.dart';
import 'sii_document.dart';
import 'sii_fields.dart';
import 'sii_session.dart';

/// Lectura del estado SII de una venta: folio, TED y último `CDS_DTE_ReceptionLog`.
///
/// Igual que el resto de la capa SII, solo pide columnas del plugin que [SiiCapabilities]
/// encontró en el servidor, y nunca lanza excepciones: si una consulta falla, lo que no se pudo
/// leer queda en `null` y se registra en el log con tag `SII`.
class SiiApi {
  SiiApi._();

  static const Duration requestTimeout = Duration(seconds: 10);

  /// Código DTE por `C_DocType_ID` de factura; se limpia al cambiar de sesión.
  static final Map<int, String?> _dteCodeByDocType = {};

  static void reset() => _dteCodeByDocType.clear();

  /// La factura de venta de una orden normalizada (`fetchOrderById`): la que no es nota de
  /// crédito (`RelatedInvoice_ID`) ni está anulada o revertida.
  static int? saleInvoiceId(Map order) {
    for (final invoice in ((order['C_Invoice'] as List?) ?? const []).whereType<Map>()) {
      if (invoice['RelatedInvoice_ID'] != null) continue;
      final status = invoice['DocStatus'] is Map ? invoice['DocStatus']['id'] : invoice['DocStatus'];
      if (status == 'VO' || status == 'RE') continue;
      final id = _refId(invoice['id'] ?? invoice['C_Invoice_ID']);
      if (id != null) return id;
    }
    return null;
  }

  static Uri invoiceUri(int invoiceId) => Uri.parse(
    '${EndPoints.cInvoice}/$invoiceId?\$select=C_DocType_ID,${SiiColumns.invoiceFolio}',
  );

  /// Último log de la factura. El TED solo se pide si el servidor tiene esa columna.
  static Uri lastLogUri(int invoiceId, {required bool withTed}) {
    final columns = [
      SiiColumns.logStatus,
      SiiColumns.logTrackId,
      SiiColumns.logError,
      SiiColumns.logTimestamp,
      if (withTed) SiiTed.column,
    ].join(',');
    return Uri.parse(
      '${EndPoints.model(SiiTables.receptionLog)}'
      '?\$filter=${SiiColumns.logInvoice} eq $invoiceId'
      '&\$orderby=${SiiTed.newestFirst}&\$top=1&\$select=$columns',
    );
  }

  /// Estado SII de la factura [invoiceId]. Sin factura (la orden aún no se facturó) devuelve
  /// el tipo de DTE del POS y queda como [SiiDocStatus.pendingFolio].
  static Future<SiiDocument> fetchDocument(int? invoiceId, {http.Client? client}) async {
    if (!SiiCapabilities.canIssueDte) return SiiDocument.unavailable(invoiceId: invoiceId);
    if (invoiceId == null || Token.auth == null || Base.baseURL == null) {
      return SiiDocument(invoiceId: invoiceId, dteCode: SiiSession.posDteCode);
    }

    final transport = client ?? http.Client();
    try {
      final invoice = await _getJson(transport, invoiceUri(invoiceId), 'factura $invoiceId');
      final docTypeId = _refId(invoice?['C_DocType_ID']);
      // Sin la factura o su tipo de documento, se supone el DTE del POS.
      final dteCode = docTypeId == null ? SiiSession.posDteCode : await _dteCodeFor(transport, docTypeId);

      Map? log;
      if (SiiCapabilities.canReadStatus) {
        final withTed = SiiCapabilities.canPrintStamp;
        final result = await _getJson(transport, lastLogUri(invoiceId, withTed: withTed), 'log de la factura $invoiceId');
        final records = (result?['records'] as List?) ?? const [];
        log = records.isNotEmpty && records.first is Map ? records.first as Map : null;
      }

      return SiiDocument(
        invoiceId: invoiceId,
        dteCode: dteCode,
        folio: _text(invoice?[SiiColumns.invoiceFolio]),
        ted: _text(log?[SiiTed.column]),
        logStatus: _text(log?[SiiColumns.logStatus]),
        trackId: _text(log?[SiiColumns.logTrackId]),
        error: _text(log?[SiiColumns.logError]),
      );
    } finally {
      if (client == null) transport.close();
    }
  }

  /// Consulta [fetchDocument] y, mientras siga pendiente, reintenta tras cada espera de
  /// [delays] (por defecto [SiiPrintConfig.pollDelays], unos 10 s en total). [onAttempt]
  /// recibe cada resultado; si devuelve `false`, se deja de consultar.
  static Future<SiiDocument> pollDocument(
    int? invoiceId, {
    List<Duration> delays = SiiPrintConfig.pollDelays,
    http.Client? client,
    bool Function(SiiDocument document)? onAttempt,
  }) async {
    var document = await fetchDocument(invoiceId, client: client);
    for (final delay in delays) {
      if (document.isFinal || invoiceId == null) break;
      if (onAttempt != null && !onAttempt(document)) break;
      await Future<void>.delayed(delay);
      document = await fetchDocument(invoiceId, client: client);
    }
    return document;
  }

  /// `C_DocType` de la factura → `CDS_DTE_DocReferenceType_ID` → código (`Value`). Si la
  /// consulta falla, devuelve el DTE del POS sin guardarlo, para reintentar la próxima vez.
  static Future<String?> _dteCodeFor(http.Client transport, int docTypeId) async {
    if (_dteCodeByDocType.containsKey(docTypeId)) return _dteCodeByDocType[docTypeId];

    final docType = await _getJson(
      transport,
      Uri.parse('${EndPoints.cDocType}/$docTypeId?\$select=${SiiColumns.docTypeDteReference}'),
      'DTE del tipo de documento $docTypeId',
    );
    if (docType == null) return SiiSession.posDteCode;
    final referenceId = _refId(docType[SiiColumns.docTypeDteReference]);
    String? code;
    if (referenceId != null) {
      final reference = await _getJson(
        transport,
        Uri.parse('${EndPoints.model(SiiTables.docReferenceType)}/$referenceId?\$select=${SiiColumns.dteCode}'),
        'código DTE $referenceId',
      );
      if (reference == null) return SiiSession.posDteCode;
      code = _text(reference[SiiColumns.dteCode]);
    }
    _dteCodeByDocType[docTypeId] = code;
    return code;
  }

  static Future<Map?> _getJson(http.Client transport, Uri uri, String what) async {
    try {
      final response = await transport
          .get(uri, headers: {'Content-Type': 'application/json; charset=UTF-8', 'Authorization': Token.auth ?? ''})
          .timeout(requestTimeout);
      if (response.statusCode == 200) {
        final body = json.decode(utf8.decode(response.bodyBytes));
        if (body is Map) return body;
      }
      CurrentLogMessage.add('SII $what: HTTP ${response.statusCode}', level: 'WARNING', tag: 'SII');
    } on TimeoutException {
      CurrentLogMessage.add('SII $what: timeout', level: 'WARNING', tag: 'SII');
    } catch (e) {
      CurrentLogMessage.add('SII $what: $e', level: 'WARNING', tag: 'SII');
    }
    return null;
  }

  static String? _text(dynamic value) {
    final raw = value is Map ? value['identifier'] ?? value['id'] : value;
    final text = raw?.toString().trim() ?? '';
    return text.isEmpty || text == '?' || text == 'null' ? null : text;
  }

  static int? _refId(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is Map) return _refId(value['id']);
    return int.tryParse(value?.toString() ?? '');
  }
}
