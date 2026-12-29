/// Si un dato del encabezado se imprime: iDempiere guarda `?` cuando el dato falta.
bool hasHeaderValue(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isNotEmpty && text != '?';
}
