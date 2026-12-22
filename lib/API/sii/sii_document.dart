import 'sii_fields.dart';

/// En qué punto está la boleta de una venta, vista desde Prim.
enum SiiDocStatus {
  /// El servidor no tiene las partes del plugin SII que Prim necesita.
  notAvailable,

  /// La factura no es una boleta electrónica (su tipo de documento no tiene DTE 39/41).
  notElectronic,

  /// Todavía no hay folio (`C_Invoice.DTE_Folio`).
  pendingFolio,

  /// Hay folio, pero aún no hay TED en el último `CDS_DTE_ReceptionLog` de la factura.
  pendingTed,

  /// Folio y TED disponibles: se puede imprimir la boleta.
  ready,

  /// El último log trae `DTE_ERROR` o un `DTE_STATUS` de rechazo ([SiiStatusCodes]).
  rejected,
}

/// Datos SII de una factura (boleta): tipo de DTE, folio, timbre (TED) y el estado del último
/// `CDS_DTE_ReceptionLog`. Los lee `SiiApi.fetchDocument`.
class SiiDocument {
  const SiiDocument({
    this.invoiceId,
    this.dteCode,
    this.folio,
    this.ted,
    this.logStatus,
    this.trackId,
    this.error,
    this.pluginAvailable = true,
  });

  /// Documento de una venta en un servidor sin el plugin SII.
  const SiiDocument.unavailable({this.invoiceId})
    : dteCode = null,
      folio = null,
      ted = null,
      logStatus = null,
      trackId = null,
      error = null,
      pluginAvailable = false;

  final int? invoiceId;

  /// Código SII del documento (`39`, `41`, …) o `null` si no es electrónico.
  final String? dteCode;
  final String? folio;

  /// XML del timbre electrónico, tal como lo guarda el plugin.
  final String? ted;

  /// `DTE_STATUS`, `DTE_TRACKID` y `DTE_ERROR` del último log de la factura.
  final String? logStatus;
  final String? trackId;
  final String? error;

  final bool pluginAvailable;

  bool get isBoleta => SiiDteCodes.boletas.contains(dteCode);

  SiiDocStatus get status {
    if (!pluginAvailable) return SiiDocStatus.notAvailable;
    if (!isBoleta) return SiiDocStatus.notElectronic;
    if (_hasText(error) || SiiStatusCodes.isRejected(logStatus)) return SiiDocStatus.rejected;
    if (!_hasText(folio)) return SiiDocStatus.pendingFolio;
    if (!_hasText(ted)) return SiiDocStatus.pendingTed;
    return SiiDocStatus.ready;
  }

  /// Solo se imprime como boleta lo que está [SiiDocStatus.ready]: con folio y timbre, y sin
  /// rechazo. En cualquier otro caso se imprime el comprobante provisorio.
  bool get isStamped => status == SiiDocStatus.ready;

  /// Volver a consultar ya no cambiará nada sin que alguien actúe (configurar el POS, reenviar
  /// al SII…).
  bool get isFinal => switch (status) {
    SiiDocStatus.pendingFolio || SiiDocStatus.pendingTed => false,
    _ => true,
  };

  /// Si la venta debe quedar como "boleta pendiente de impresión" mientras no se imprima.
  bool get canBecomeBoleta => switch (status) {
    SiiDocStatus.notAvailable || SiiDocStatus.notElectronic => false,
    _ => true,
  };

  static bool _hasText(String? value) => value != null && value.trim().isNotEmpty;
}
