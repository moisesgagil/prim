/// Pesos chilenos para mostrar o imprimir: `$`, punto de miles y sin decimales
/// (`C_Currency` CLP tiene `StdPrecision = 0`). Ejemplo: `72910` → `$72.910`.
///
/// El `CurSymbol` de CLP en iDempiere es `Ch$`; en Chile se imprime `$`.
String formatClp(num? amount) {
  final value = (amount ?? 0).round();
  final digits = value.abs().toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write('.');
    grouped.write(digits[i]);
  }
  return '${value < 0 ? '-' : ''}\$$grouped';
}
