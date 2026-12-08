/// RUT chileno.
///
/// El plugin SII lee el RUT de `C_BPartner.TaxID` y de `AD_OrgInfo.TaxID` y exige el formato
/// `\d{6,8}-[\dK]` (sin puntos). Por eso Prim guarda siempre el RUT normalizado así:
/// `12345678-5`.
class Rut {
  Rut._();

  /// RUT genérico del SII para consumidor final.
  static const String genericConsumer = '66666666-6';

  static final RegExp _canonical = RegExp(r'^\d{6,8}-[\dK]$');

  /// Devuelve el RUT en formato `12345678-5` o `null` si es inválido.
  /// Acepta puntos, espacios, guion opcional y `k` minúscula.
  static String? normalize(String? input) {
    if (input == null) return null;
    final cleaned = input.toUpperCase().replaceAll(RegExp(r'[.\s-]'), '');
    if (cleaned.length < 7 || cleaned.length > 9) return null;
    final body = cleaned.substring(0, cleaned.length - 1);
    final dv = cleaned.substring(cleaned.length - 1);
    if (!RegExp(r'^\d+$').hasMatch(body)) return null;
    if (checkDigit(body) != dv) return null;
    final rut = '$body-$dv';
    return _canonical.hasMatch(rut) ? rut : null;
  }

  static bool isValid(String? input) => normalize(input) != null;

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
