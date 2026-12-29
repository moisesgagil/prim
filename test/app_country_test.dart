import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/endpoint.dart';
import 'package:primware/API/fe.api.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/API/user.api.dart';
import 'package:primware/country/app_country.dart';
import 'package:primware/country/chile/chile_module.dart';
import 'package:primware/country/country_module.dart';
import 'package:primware/country/money.dart';
import 'package:primware/country/panama/panama_module.dart';
import 'package:primware/views/Auth/config_view.dart';
import 'package:primware/views/Auth/login_view.dart';
import 'package:primware/views/Home/bpartner/bpartner_repository.dart';
import 'package:primware/views/Home/order/my_order_new.dart';
import 'package:primware/views/Home/order/held_ticket.dart';
import 'package:primware/views/Home/order/history_search_criteria.dart';
import 'package:primware/views/Home/order/order_history_repository.dart';
import 'package:primware/views/Home/product/favorite_products_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'panama/apoyo.dart';
import 'panama/login_test.dart' show respuestasDeLogin;

void usarPais(CountryModule modulo) {
  CountryModule.current = modulo;
  Money.reset();
}

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();
  setUp(() {
    usarPais(PanamaModule());
    AppCountry.organizationCode = null;
  });
  tearDownAll(() => usarPais(PanamaModule()));

  Future<void> abrirDialogo(WidgetTester tester, Map<String, Object> guardado) async {
    SharedPreferences.setMockInitialValues(guardado);
    await montar(tester, const LoginPage());
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
  }

  Future<void> guardar(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.check_circle_outline).last);
    await tester.pumpAndSettle();
    expect(find.text('Se guardó la dirección del servidor.'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check_circle_outline).last);
    await tester.pumpAndSettle();
  }

  group('diálogo de servidor', () {
    testWidgets('un equipo ya instalado, sin localización guardada, queda en Panamá', (tester) async {
      usarPais(ChileModule());
      await ServidorFalso().usar(() async {
        await abrirDialogo(tester, {'baseURL': servidor, 'cPosID': '100'});
        expect(AppCountry.code, 'PA');
        expect(find.text('Localización'), findsOneWidget);
        expect(find.text('Panamá'), findsOneWidget);
        expect((await SharedPreferences.getInstance()).containsKey(AppCountry.prefsKey), false);
      });
    });

    testWidgets('elegir Chile lo guarda, cierra la sesión y conserva lo que no es de la sesión', (tester) async {
      await ServidorFalso().usar(() async {
        await abrirDialogo(tester, {
          'baseURL': servidor,
          'cPosID': '100',
          'usuario': 'ana',
          'clave': 'secreta',
          'rememberUser': true,
          'clientId_ana': 11,
          'UserData_name': 'Ana',
          'isDarkMode': true,
          'favorite_products': ['5'],
          'held_tickets_v1_otro': '[]',
        });
        sesionPAC();
        POSPrinter.headerDV = '45';
        await elegir(tester, 'Localización', 'Chile');
        await guardar(tester);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getKeys(), {'baseURL', 'cPosID', 'countryCode', 'isDarkMode', 'favorite_products', 'held_tickets_v1_otro'});
        expect(prefs.getString('countryCode'), 'CL');
        expect(AppCountry.code, 'CL');
        expect(Money.current.screen(19000), r'$19.000');
        expect(FESession.hasFEConfig, false);
        expect(POSPrinter.headerDV, null);
        expect(Token.auth, null);
        expect(usuarioController.text, '');
      });
    });

    testWidgets('guardar sin cambiar servidor ni país no borra el usuario recordado', (tester) async {
      await ServidorFalso().usar(() async {
        await abrirDialogo(tester, {'baseURL': servidor, 'cPosID': '100', 'usuario': 'ana', 'rememberUser': true});
        await tester.enterText(campo('Terminal PDV'), '200');
        await guardar(tester);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('usuario'), 'ana');
        expect(POS.cPosID, 200);
        expect(Token.auth, 'Bearer prueba');
      });
    });

    testWidgets('cancelar no deja nada de lo escrito', (tester) async {
      await ServidorFalso().usar(() async {
        await abrirDialogo(tester, {'baseURL': servidor, 'cPosID': '100'});
        await tester.enterText(campo('URL'), 'https://otro.invalid');
        await elegir(tester, 'Localización', 'Chile');
        await tester.tap(find.byIcon(Icons.cancel_outlined));
        await tester.pumpAndSettle();
        expect(Base.baseURL, servidor);
        expect(AppCountry.code, 'PA');
        await tester.tap(find.byIcon(Icons.settings));
        await tester.pumpAndSettle();
        expect(textoDe(tester, 'URL'), servidor);
        expect(find.text('Panamá'), findsOneWidget);
      });
    });

    testWidgets('las ventas en espera y los favoritos siguen ahí al cambiar de servidor y volver', (tester) async {
      final fecha = DateTime(2026, 12, 28);
      void sesion() {
        Token.client = 11;
        Token.rol = 102;
        Token.organitation = 12;
        UserData.id = 101;
      }

      await ServidorFalso().usar(() async {
        await abrirDialogo(tester, {'baseURL': servidor, 'cPosID': '100'});
        sesion();
        await HeldTicketStore.instance.save(HeldTicket(id: 'espera', createdAt: fecha, updatedAt: fecha, data: const {}));
        await FavoriteProductsStore.instance.toggle(5);

        await tester.enterText(campo('URL'), 'https://otro.invalid');
        await guardar(tester);
        sesion();
        expect(await HeldTicketStore.instance.load(), isEmpty);

        await tester.tap(find.byIcon(Icons.settings));
        await tester.pumpAndSettle();
        await tester.enterText(campo('URL'), servidor);
        await guardar(tester);
        sesion();
        expect((await HeldTicketStore.instance.load()).single.id, 'espera');
        await FavoriteProductsStore.instance.load();
        expect(FavoriteProductsStore.instance.contains(5), true);
      });
    });
  });

  group('cachés', () {
    testWidgets('clientes e historial se separan por servidor, localización y cliente', (tester) async {
      const criterio = HistorySearchCriteria();
      await tester.runAsync(() async {
        await BPartnerRepository.instance.upsert({'id': 7, 'name': 'Ana'});
        await OrderHistoryRepository.instance.writePage(
          criteria: criterio, pageIndex: 0, orders: [{'id': 900}], receipts: const [], totalCount: 1);
        Future<(int, bool)> visto() async => (
          (await BPartnerRepository.instance.readCached()).length,
          await OrderHistoryRepository.instance.readPage(criteria: criterio, pageIndex: 0) != null,
        );
        expect(await visto(), (1, true));
        Base.baseURL = 'https://otro.invalid';
        expect(await visto(), (0, false));
        Base.baseURL = servidor;
        usarPais(ChileModule());
        expect(await visto(), (0, false));
        usarPais(PanamaModule());
        Token.client = 12;
        expect(await visto(), (0, false));
        Token.client = 1000000;
        expect(await visto(), (1, true));
      });
    });

    test('las entradas viejas se reconocen y las nuevas no', () {
      for (final vieja in ['bpartner:client:11:7', 'meta:client:11:total', 'page:client:11:abc:0', 'order:client:11:900', 'receipt:client:11:3']) {
        expect(AppCountry.isLegacyCacheKey(vieja), true, reason: vieja);
      }
      expect(AppCountry.isLegacyCacheKey('order:${AppCountry.cacheNamespace}:900'), false);
    });
  });

  group('país de la organización', () {
    Future<ServidorFalso> continuar(WidgetTester tester, Object? pais, Future<void> Function() despues) async {
      SharedPreferences.setMockInitialValues({'clientId_ana': 11, 'roleId_ana': 102, 'organizationId_ana': 12, 'roleName_ana': 'Admin'});
      Token.preAuth = 'Bearer previo';
      POS.cPosID = 100;
      tester.platformDispatcher.textScaleFactorTestValue = 0.4; // la fuente de los tests es muy ancha
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      usuarioController.text = 'ana';
      claveController.text = 'clave';
      final respuestas = respuestasDeLogin();
      final info = ((respuestas['GET AD_OrgInfo'] as Map)['records'] as List).first as Map;
      info['C_Location_ID'] = {'Address1': 'Calle 1', 'C_Country_ID': pais};
      final servidorFalso = ServidorFalso({
        for (final tabla in ['M_Product', 'M_Product_Category', 'M_ProductPrice', 'M_StorageOnHand', 'C_BPartner', 'AD_User'])
          'GET $tabla': registros([]),
        ...respuestas,
        'GET /auth/roles': {'roles': [{'id': 102, 'name': 'Admin'}]},
        'GET /auth/organizations': {'organizations': [{'id': 12, 'name': 'Tienda'}]},
        'GET /auth/warehouses': {'warehouses': [{'id': 103}]},
      });
      await servidorFalso.usar(() async {
        await montar(tester, const ConfigPage(clients: [{'id': 11, 'name': 'Grupo'}]), conAnimacion: true);
        await tester.tap(find.text('Continuar'));
        await asentar(tester);
        await despues();
        await asentar(tester);
      });
      return servidorFalso;
    }

    Finder aviso() => find.textContaining('La dirección de la organización está en');

    testWidgets('avisa y, si se acepta, cambia y vuelve a entrar sin pedir nada de Panamá', (tester) async {
      final s = await continuar(tester, {'id': 152, 'identifier': 'Chile'}, () async {
        expect(aviso(), findsOneWidget);
        expect(AppCountry.code, 'PA', reason: 'no se cambia sola');
        await tester.tap(find.text('Cambiar a Chile'));
      });
      final antes = s.urls.lastIndexWhere((u) => u.startsWith('POST /api/v1/auth/tokens'));
      expect(antes, greaterThan(0));
      expect(s.urls.skip(antes).where((u) => u.contains('FE_') || u.contains('dv') || u.contains('TipoClienteFE')), isEmpty);
      expect(AppCountry.code, 'CL');
      expect((await SharedPreferences.getInstance()).getString('countryCode'), 'CL');
      expect(find.byType(OrderNewPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('si se rechaza, sigue con Panamá y entra', (tester) async {
      await continuar(tester, {'id': 152}, () async => tester.tap(find.text('Seguir con Panamá')));
      expect(AppCountry.code, 'PA');
      expect(find.byType(OrderNewPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    for (final (nombre, pais) in [('mismo país', {'id': 274}), ('otro país', {'id': 100}), ('sin país', null)]) {
      testWidgets('$nombre: entra sin avisar', (tester) async {
        await continuar(tester, pais, () async => expect(aviso(), findsNothing));
        expect(AppCountry.code, 'PA');
        expect(find.byType(OrderNewPage), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      });
    }
  });
}
