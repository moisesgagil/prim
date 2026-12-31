import 'package:shared_preferences/shared_preferences.dart';

import '../../API/endpoint.dart';
import '../../API/pos.api.dart';
import '../../API/token.api.dart';
import '../../API/user.api.dart';
import '../../country/app_country.dart';
import '../../country/country_module.dart';
import '../Home/bpartner/bpartner_sync_controller.dart';
import '../Home/dashboard/dashboard_funtions.dart';
import '../Home/product/product_sync_controller.dart';
import 'login_view.dart';

/// Borra de la memoria todo lo de la sesión actual.
Future<void> clearSession() async {
  // Limpiar controladores
  usuarioController.clear();
  claveController.clear();

  // Limpiar tokens
  CountryModule.current.resetSession();
  Token.auth = null;
  Token.preAuth = null;
  Token.superAuth = null;
  Token.warehouseID = null;
  Token.adOrgInfoUU = null;
  Token.client = null;
  Token.rol = null;
  Token.organitation = null;

  // Limpiar datos de usuario
  UserData.id = null;
  UserData.name = null;
  UserData.email = null;
  UserData.phone = null;
  UserData.imageBytes = null;
  UserData.rolName = null;
  UserData.organizations = [];

  // Limpiar datos POS
  POS.resetSession();

  POSPrinter.logo = null;
  POSPrinter.isLogoSet = false;

  // Al final: avisan a las pantallas abiertas, que ya deben ver la sesión cerrada, y la espera del
  // caché persistente no debe dejar la sesión borrada a medias.
  ProductSyncController.instance.cancelForSessionChange();
  BPartnerSyncController.instance.cancelForSessionChange();
  await UserData.clearCache();
}

/// Preferencias que solo valen para el servidor y la localización donde se guardaron.
bool _belongsToServer(String key) =>
    const {'usuario', 'clave', 'rememberUser', 'last_token_generated_at'}.contains(key) ||
    const ['UserData_', 'clientId_', 'roleId_', 'organizationId_', 'roleName_'].any(key.startsWith);

/// Guarda el diálogo de servidor. Si cambia el servidor o la localización, cierra la sesión y
/// olvida las credenciales; las ventas en espera, los favoritos y los filtros se conservan porque
/// su clave ya lleva el servidor.
Future<void> saveServerConfig({required String baseURL, required String cPosID, required String countryCode}) async {
  final prefs = await SharedPreferences.getInstance();
  if (baseURL != Base.baseURL || countryCode != AppCountry.code) {
    await clearSession();
    POSPrinter.reset();
    Yappy.reset();
    clearDashboardRawCache();
    AppCountry.organizationCode = null;
    for (final key in prefs.getKeys().where(_belongsToServer).toList()) {
      await prefs.remove(key);
    }
  }
  await prefs.setString('baseURL', baseURL);
  await prefs.setString('cPosID', cPosID);
  await AppCountry.save(prefs, countryCode);
  Base.baseURL = baseURL;
  POS.cPosID = int.tryParse(cPosID);
}
