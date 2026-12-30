/// RUT chileno.
///
/// El plugin SII lee el RUT de `C_BPartner.TaxID` y de `AD_OrgInfo.TaxID` y exige el formato
/// `\d{6,8}-[\dK]` (sin puntos). Por eso Prim guarda siempre el RUT normalizado así:
/// `12345678-5`. Para mostrarlo se usa [Rut.format] (`12.345.678-5`).
class Rut {
  Rut._();

  /// RUT genérico del SII para consumidor final.
  static const String genericConsumer = '66666666-6';

  static final RegExp _digits = RegExp(r'^\d+$');
  static final RegExp _checkDigitChar = RegExp(r'^[\dK]$');

  /// Analiza el texto ingresado. Acepta puntos, espacios y `k` minúscula. El guion es
  /// opcional: si falta, el último carácter se toma como dígito verificador.
  static RutValidation validate(String? input) {
    final cleaned = (input ?? '').toUpperCase().replaceAll(RegExp(r'[.\s]'), '');
    if (cleaned.isEmpty) return const RutValidation._(RutStatus.empty);

    final String body;
    final String dv;
    final dash = cleaned.lastIndexOf('-');
    if (dash >= 0) {
      body = cleaned.substring(0, dash);
      dv = cleaned.substring(dash + 1);
    } else {
      body = cleaned.substring(0, cleaned.length - 1);
      dv = cleaned.substring(cleaned.length - 1);
    }

    final bodyOk = body.length >= 6 && body.length <= 8 && _digits.hasMatch(body);
    if (!bodyOk || dv.length != 1) return const RutValidation._(RutStatus.invalid);

    final expected = checkDigit(body);
    if (!_checkDigitChar.hasMatch(dv) || dv != expected) {
      return RutValidation._(RutStatus.wrongCheckDigit, expectedCheckDigit: expected);
    }
    return RutValidation._(RutStatus.valid, normalized: '$body-$dv');
  }

  /// Devuelve el RUT en formato `12345678-5` (el que se guarda) o `null` si es inválido.
  static String? normalize(String? input) => validate(input).normalized;

  static bool isValid(String? input) => validate(input).isValid;

  /// Devuelve el RUT con puntos para mostrar (`12.345.678-5`) o `null` si es inválido.
  static String? format(String? input) {
    final normalized = normalize(input);
    if (normalized == null) return null;
    final dash = normalized.indexOf('-');
    final body = normalized.substring(0, dash);
    final buffer = StringBuffer();
    for (var i = 0; i < body.length; i++) {
      if (i > 0 && (body.length - i) % 3 == 0) buffer.write('.');
      buffer.write(body[i]);
    }
    return '$buffer${normalized.substring(dash)}';
  }

  /// Dígito verificador (módulo 11) del cuerpo numérico del RUT.
  static String checkDigit(String body) {
    var sum = 0;
    var factor = 2;
    for (var i = body.length - 1; i >= 0; i--) {
      sum += int.parse(body[i]) * factor;
      factor = factor == 7 ? 2 : factor + 1;
    }
    final result = 11 - (sum % 11);
    if (result == 11) return '0';
    if (result == 10) return 'K';
    return '$result';
  }
}

enum RutStatus { empty, invalid, wrongCheckDigit, valid }

class RutValidation {
  const RutValidation._(this.status, {this.normalized, this.expectedCheckDigit});

  final RutStatus status;

  /// RUT sin puntos (`12345678-5`); solo cuando [status] es [RutStatus.valid].
  final String? normalized;

  /// Dígito verificador correcto; solo cuando [status] es [RutStatus.wrongCheckDigit].
  final String? expectedCheckDigit;

  bool get isValid => status == RutStatus.valid;
}
