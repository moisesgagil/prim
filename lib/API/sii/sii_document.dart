import 'sii_fields.dart';

/// Datos SII de una factura (boleta) ya emitida: tipo de DTE, folio y timbre (TED).
///
/// Por ahora solo se usa para decidir qué imprime el ticket. La lectura del folio y del TED
/// desde el servidor se agrega en la etapa 3 (`C_Invoice.DTE_Folio` y el último
/// `CDS_DTE_ReceptionLog` de la factura).
class SiiDocument {
  const SiiDocument({this.dteCode, this.folio, this.ted});

  /// Código SII del documento (`39`, `41`, …) o `null` si no es electrónico.
  final String? dteCode;
  final String? folio;

  /// XML del timbre electrónico, tal como lo guarda el plugin.
  final String? ted;

  bool get isBoleta => SiiDteCodes.boletas.contains(dteCode);

  /// Solo una boleta con folio **y** timbre se puede imprimir como boleta. Sin alguno de los
  /// dos se imprime el comprobante provisorio.
  bool get isStamped => isBoleta && _hasText(folio) && _hasText(ted);

  static bool _hasText(String? value) => value != null && value.trim().isNotEmpty;
}
