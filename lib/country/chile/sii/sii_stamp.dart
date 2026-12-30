import 'dart:convert';
import 'dart:typed_data';

import 'sii_document.dart';

/// Contenido del timbre electrónico (PDF417) de una boleta.
///
/// Igual que `GeneratePDF417Barcode` del plugin: el TED sin espacios entre etiquetas y en
/// ISO-8859-1. Lanza [FormatException] si no se puede imprimir tal cual, porque una boleta sin
/// timbre o con el de otro folio no es válida.
Uint8List siiStampBytes(SiiDocument document) {
  final ted = (document.ted ?? '')
      .replaceAll(RegExp(r'>\s+<'), '><')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (!RegExp(r'^<TED[\s>]').hasMatch(ted) || !ted.endsWith('</TED>')) {
    throw const FormatException('El timbre no es un TED completo');
  }
  final folio = RegExp(r'<F>\s*(\d+)\s*</F>').firstMatch(ted)?.group(1);
  if (folio == null || int.parse(folio) != int.tryParse(document.folio?.trim() ?? '')) {
    throw FormatException('El timbre es del folio $folio y la boleta del ${document.folio}');
  }
  if (ted.codeUnits.any((unit) => unit > 0xFF)) {
    throw const FormatException('El timbre tiene caracteres fuera de ISO-8859-1');
  }
  return latin1.encode(ted);
}
