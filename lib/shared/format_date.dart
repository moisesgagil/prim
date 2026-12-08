import 'package:intl/intl.dart';

// iDempiere 13 devuelve las fechas con hora como instantes reales, con su desfase
// (`2026-12-08T17:28:42-03:00`) o en UTC con `Z`: se muestran en la hora local del dispositivo.
// Las fechas sin hora (`2026-12-08`) o sin zona no cambian.
// Antes no se convertía porque el servidor de Panamá enviaba la hora de pared con una `Z` falsa;
// en CHL eso corría la hora (17:28 -03:00 salía como 08:28 PM). El cierre de caja tiene sus
// propias funciones en `close_cash_dates.dart`.
String formatIdempiereDateUI(String dateStr) {
  if (dateStr.isEmpty) return '---';
  try {
    return DateFormat('dd/MM/yyyy hh:mm a').format(DateTime.parse(dateStr).toLocal());
  } catch (_) {
    return dateStr;
  }
}

String formatDateUI(String dateStr) {
  if (dateStr.isEmpty) return '---';
  try {
    final DateTime dt = DateTime.parse(dateStr).toLocal();
    return DateFormat('dd/MM/yyyy hh:mm a').format(dt);
  } catch (e) {
    return dateStr;
  }
}
