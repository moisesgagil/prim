// Los dos países en la misma corrida: cambiar de uno a otro no deja datos del anterior.
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/fe.api.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/country/app_country.dart';
import 'package:primware/country/chile/pending_boleta_store.dart';
import 'package:primware/country/chile/sii/sii_capabilities.dart';
import 'package:primware/country/chile/sii/sii_session.dart';
import 'package:primware/country/country_module.dart';
import 'package:primware/country/money.dart';
import 'package:primware/country/panama/panama_module.dart';
import 'package:primware/views/Auth/auth_funtions.dart';
import 'package:primware/views/Auth/login_view.dart';
import 'package:primware/views/Auth/session.dart';
import 'package:primware/views/Home/bpartner/bpartner_repository.dart';

import 'panama/apoyo.dart';
import 'panama/login_test.dart' show respuestasDeLogin;

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();
  tearDownAll(() {
    CountryModule.current = PanamaModule();
    Money.reset();
  });

  testWidgets('Panamá → Chile → Panamá en el mismo servidor', (tester) async {
    final context = await contexto(tester);

    Future<List<String>> entrar(String pais) async {
      final respuestas = respuestasDeLogin();
      if (pais == 'CL') {
        ((respuestas['GET M_PriceList'] as Map)['records'] as List).first.addAll({
          'IsTaxIncluded': true,
          'C_Currency_ID': {'id': 228, 'identifier': 'CLP'},
        });
        respuestas['GET /models/C_Currency/228'] = {'id': 228, 'ISO_Code': 'CLP', 'CurSymbol': 'Ch\$', 'StdPrecision': 0};
        respuestas['GET /models/AD_Org/12'] = {
          'Name': 'Store Central',
          'AD_OrgInfo': [{'TaxID': '76543210-3'}],
        };
      }
      final s = ServidorFalso({...respuestas, 'GET C_BPartner': registros([{'id': 7, 'Name': 'Cliente $pais'}])});
      await s.usarConCache(tester, () async {
        await saveServerConfig(baseURL: servidor, cPosID: '100', countryCode: pais);
        Token.client = 11;
        Token.rol = 102;
        Token.organitation = pais == 'CL' ? 12 : 11;
        Token.warehouseID = 103;
        usuarioController.text = 'ana';
        claveController.text = 'clave';
        expect(await usuarioAuth(context: context, forceNewToken: true), true);
        await BPartnerRepository.instance.refreshPage(context: context);
      });
      final enCache = await tester.runAsync(() => BPartnerRepository.instance.readCached());
      expect(enCache!.map((c) => c['name']), ['Cliente $pais']);
      return s.urls;
    }

    void soloPanama() {
      expect(AppCountry.code, 'PA');
      expect(FESession.hasFEConfig, true);
      expect(POSPrinter.headerDV, '45');
      expect(CountryModule.current.issuerLines((v) => v != null), ['RUC: 155648137-2-2017', 'DV: 45']);
      expect(Money.current.screen(1234.5), r'$1,234.50');
      expect(POS.isTaxIncluded(null), false);
      expect(SiiCapabilities.loaded, false);
      expect(SiiSession.emitter, null);
    }

    final primera = await entrar('PA');
    soloPanama();

    final chile = await entrar('CL');
    expect(AppCountry.code, 'CL');
    expect(FESession.hasFEConfig, false);
    expect(FESession.legalName, null);
    expect(POSPrinter.headerDV, null);
    expect(POS.docTypeFEName, null);
    expect(SiiCapabilities.loaded, true);
    expect(SiiSession.emitter?.legalName, 'Store Central');
    expect(Money.current.screen(1234.5), r'$1.235');
    expect(POS.isTaxIncluded(null), true);
    expect(chile.where((u) => u.contains('FE_')), isEmpty);
    await tester.runAsync(() => PendingBoletaStore.instance.upsert(orderId: 5));

    final tercera = await entrar('PA');
    soloPanama();
    expect(tercera, primera, reason: 'Panamá pide lo mismo antes y después de pasar por Chile');

    await entrar('CL');
    expect(PendingBoletaStore.instance.orderIds.value, {5}, reason: 'las boletas pendientes sobreviven');
    await tester.pump(const Duration(seconds: 10));
  });
}
