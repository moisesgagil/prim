import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../API/endpoint.dart';
import '../API/token.api.dart';
import 'chile/chile_module.dart';
import 'country_module.dart';
import 'money.dart';
import 'panama/panama_module.dart';

/// Localización elegida en el diálogo de servidor.
class AppCountry {
  AppCountry._();

  static const String prefsKey = 'countryCode';

  static const List<Map<String, dynamic>> options = [
    {'id': 'PA', 'name': 'Panamá'},
    {'id': 'CL', 'name': 'Chile'},
  ];

  /// `C_Country_ID` de los países soportados. Son datos de sistema de iDempiere, iguales en toda
  /// instalación: así el aviso no necesita otra consulta al iniciar sesión.
  static const Map<int, String> _codeByCountryId = {274: 'PA', 152: 'CL'};

  /// País de la dirección de la organización activa, o null si no se pudo leer o no es uno de
  /// [options].
  static String? organizationCode;

  static String get code => CountryModule.current.code;

  static String nameOf(String code) => options.firstWhere((option) => option['id'] == code)['name'] as String;

  /// Los equipos sin valor guardado son de Panamá.
  static void load(SharedPreferences prefs) => _use(prefs.getString(prefsKey));

  static Future<void> save(SharedPreferences prefs, String code) async {
    await prefs.setString(prefsKey, code);
    _use(code);
  }

  static void _use(String? code) {
    final module = code == 'CL' ? ChileModule() : PanamaModule();
    if (module.code == CountryModule.current.code) return;
    CountryModule.current.resetSession();
    CountryModule.current = module;
    Money.reset();
  }

  /// Guarda el país de `AD_OrgInfo.C_Location_ID`, que llega expandido.
  static void readOrganization(Map<String, dynamic> orgInfo) {
    final location = orgInfo['C_Location_ID'];
    final country = location is Map ? location['C_Country_ID'] : null;
    organizationCode = _codeByCountryId[country is Map ? country['id'] : country];
  }

  /// Servidor, localización y cliente: separa las cachés locales.
  static String get cacheNamespace =>
      '${base64Url.encode(utf8.encode('${Base.baseURL ?? ''}|$code'))}:client:${Token.client ?? 0}';

  /// Entradas anteriores a [cacheNamespace]: no dicen de qué servidor son. Son copias, se
  /// descargan de nuevo.
  static bool isLegacyCacheKey(dynamic key) =>
      key is String && RegExp(r'^(bpartner|meta|page|order|receipt):client:').hasMatch(key);
}
