// Clientes de Panamá: consulta, caché, payloads y formularios (RUC, DV y tipo de cliente FE).
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/shared/button.widget.dart';
import 'package:primware/views/Home/bpartner/bpartner_details.dart';
import 'package:primware/views/Home/bpartner/bpartner_funtions.dart';
import 'package:primware/views/Home/bpartner/bpartner_new.dart';
import 'package:primware/views/Home/bpartner/bpartner_repository.dart';
import 'package:primware/views/Home/bpartner/bpartner_view.dart';

import 'apoyo.dart';

const camposCliente =
    '&\$select=C_BPartner_ID,Name,TaxID,dv,M_PriceList_ID,TipoClienteFE,LCO_TaxIdType_ID,C_BP_Group_ID'
    '&\$expand=AD_User(\$select=AD_User_ID,Name,EMail),'
    'C_BPartner_Location(\$select=C_BPartner_Location_ID,Name,C_Location_ID;'
    '\$expand=C_Location_ID(\$select=C_Location_ID,Address1))';
const urlCliente7 = '/api/v1/models/C_BPartner?\$filter=IsCustomer eq true and C_BPartner_ID eq 7$camposCliente';

Map<String, dynamic> registroCliente() => {
  'id': 7,
  'Name': 'Comercial Azul S.A.',
  'TaxID': '155-1-2020',
  'dv': '08',
  'TipoClienteFE': {'id': '01', 'identifier': 'Contribuyente'},
  'LCO_TaxIdType_ID': {'id': 31, 'identifier': 'RUC Jurídico'},
  'C_BP_Group_ID': {'id': 104, 'identifier': 'Clientes'},
  'AD_User': [
    {'id': 70, 'Name': 'Comercial Azul S.A.', 'EMail': 'azul@cliente.invalid'},
  ],
  'C_BPartner_Location': [
    {
      'id': 71,
      'Name': 'Vía España',
      'C_Location_ID': {'id': 72, 'Address1': 'Vía España 10'},
    },
  ],
};

Map<String, Object?> respuestas() => {
  'GET LCO_TaxIdType': registros([
    {'id': 31, 'Name': 'RUC Jurídico'},
    {'id': 32, 'Name': 'Cédula'},
  ]),
  'GET C_BP_Group': registros([
    {'id': 104, 'Name': 'Clientes'},
  ]),
  'GET AD_User': registros([]),
  'GET C_BPartner': registros([registroCliente()]),
  'POST C_Location': respuestaJson({'id': 72}, 201),
  'POST C_BPartner': respuestaJson({'id': 7, 'Name': 'Comercial Azul S.A.'}, 201),
  'PUT /models/C_BPartner/7': {'id': 7},
  'PUT /models/AD_User/70': {'id': 70},
  'PUT /models/C_BPartner_Location/71': {
    'id': 71,
    'C_Location_ID': {'id': 72},
  },
  'PUT /models/C_Location/72': {'id': 72},
};

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();
  final repositorio = BPartnerRepository.instance;

  group('consulta y caché', () {
    testWidgets('lista y búsqueda piden dv y TipoClienteFE, y la caché los conserva', (tester) async {
      final context = await contexto(tester);
      final servidor = ServidorFalso(respuestas());
      final pagina = await servidor.usarConCache(tester, () => repositorio.refreshPage(context: context));
      await servidor.usarConCache(tester, () => repositorio.refreshPage(context: context, searchTerm: "O'Neil", pageIndex: 1));
      expect(servidor.urls, [
        'GET /api/v1/models/C_BPartner?\$top=100&\$skip=0&\$filter=IsCustomer eq true&\$orderby=Name$camposCliente',
        "GET /api/v1/models/C_BPartner?\$top=100&\$skip=100&\$filter=IsCustomer eq true and "
            "(contains(tolower(Name), 'o''neil') or contains(tolower(TaxID), 'o''neil'))&\$orderby=Name$camposCliente",
      ]);

      final enCache = await tester.runAsync(() => repositorio.readById(7));
      expect(enCache, pagina.records.single);
      expect({
        for (final campo in ['id', 'name', 'TaxID', 'dv', 'TipoClienteFE', 'LCO_TaxIdType_ID', 'LCO_TaxIdTypeName', 'C_BP_Group_ID'])
          campo: enCache![campo],
      }, {
        'id': 7,
        'name': 'Comercial Azul S.A.',
        'TaxID': '155-1-2020',
        'dv': '08',
        'TipoClienteFE': '01',
        'LCO_TaxIdType_ID': 31,
        'LCO_TaxIdTypeName': 'RUC Jurídico',
        'C_BP_Group_ID': 104,
      });
    });
  });

  group('crear', () {
    testWidgets('payload con RUC, DV, tipo de cliente, usuario y ubicación', (tester) async {
      final context = await contexto(tester);
      final servidor = ServidorFalso(respuestas());
      final resultado = await servidor.usarConCache(
        tester,
        () => postBPartner(
          name: 'Comercial Azul S.A.',
          location: 'Vía España',
          email: 'azul@cliente.invalid',
          cTaxTypeID: 31,
          cBPartnerGroupID: 104,
          taxID: '155-1-2020',
          dv: '08',
          customerType: '01',
          context: context,
        ),
      );
      expect(servidor.urls, [
        "GET /api/v1/models/AD_User?\$filter=EMail eq 'azul@cliente.invalid'",
        'POST /api/v1/models/C_Location',
        'POST /api/v1/models/C_BPartner',
        'GET $urlCliente7',
      ]);
      expect(servidor.cuerpo('POST C_Location'), {'Address1': 'Vía España'});
      expect(servidor.cuerpo('POST C_BPartner'), {
        'Name': 'Comercial Azul S.A.',
        'TaxID': '155-1-2020',
        'dv': '08',
        'IsCustomer': true,
        'LCO_TaxIdType_ID': 31,
        'C_BP_Group_ID': 104,
        'TipoClienteFE': '01',
        'AD_User': [
          {'Name': 'Comercial Azul S.A.', 'EMail': 'azul@cliente.invalid', 'IsBillTo': true},
        ],
        'C_BPartner_Location': [
          {'Name': 'Vía España', 'C_Location_ID': 72},
        ],
      });
      expect(resultado['success'], true);
      expect(resultado['bpartner']['dv'], '08');
    });

    testWidgets('sin identificación, DV ni correo no los envía', (tester) async {
      final context = await contexto(tester);
      final servidor = ServidorFalso(respuestas());
      await servidor.usarConCache(
        tester,
        () => postBPartner(
          name: 'Ana',
          location: 'Colón',
          email: '',
          cTaxTypeID: 32,
          cBPartnerGroupID: 104,
          taxID: '',
          dv: '',
          customerType: '02',
          context: context,
        ),
      );
      expect(servidor.cuerpo('POST C_BPartner'), {
        'Name': 'Ana',
        'IsCustomer': true,
        'LCO_TaxIdType_ID': 32,
        'C_BP_Group_ID': 104,
        'TipoClienteFE': '02',
        'AD_User': [
          {'Name': 'Ana', 'IsBillTo': true},
        ],
        'C_BPartner_Location': [
          {'Name': 'Colón', 'C_Location_ID': 72},
        ],
      });
    });

    testWidgets('formulario: opciones, Consumidor Final por defecto y DV obligatorio solo para Contribuyente', (tester) async {
      final servidor = ServidorFalso(respuestas());
      await servidor.usar(() async {
        await montar(tester, const BPartnerNewPage());
        bool guardarActivo() =>
            tester.widget<ButtonPrimary>(find.byWidgetPredicate((w) => w is ButtonPrimary && w.texto == 'Guardar')).enable;

        expect(find.text('Consumidor Final'), findsOneWidget);
        expect(campo('Nro. de identificación'), findsOneWidget);
        expect(campo('DV'), findsOneWidget);
        await tester.enterText(campo('Nombre *'), 'Comercial Azul S.A.');
        await tester.enterText(campo('Dirección *'), 'Vía España');
        await elegir(tester, 'Grupo *', 'Clientes');
        await elegir(tester, 'Tipo ID *', 'RUC Jurídico');
        expect(guardarActivo(), true, reason: 'Consumidor Final no exige DV');

        await tester.tap(find.text('Consumidor Final'));
        await tester.pumpAndSettle();
        for (final opcion in ['Contribuyente', 'Consumidor Final', 'Gobierno', 'Extranjero']) {
          expect(find.text(opcion), findsWidgets);
        }
        await tester.tap(find.text('Contribuyente'));
        await tester.pumpAndSettle();
        expect(campo('DV *'), findsOneWidget);
        expect(guardarActivo(), false, reason: 'Contribuyente exige DV');

        await tester.enterText(campo('Nro. de identificación'), '155-1-2020');
        await tester.enterText(campo('DV *'), '08');
        await tester.pumpAndSettle();
        expect(guardarActivo(), true);

        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirmar'));
        await asentar(tester);
      });
      final enviado = servidor.cuerpo('POST C_BPartner') as Map;
      expect(enviado['TipoClienteFE'], '01');
      expect(enviado['TaxID'], '155-1-2020');
      expect(enviado['dv'], '08');
    });
  });

  group('editar', () {
    testWidgets('payloads de cliente, usuario y ubicación', (tester) async {
      final context = await contexto(tester);
      final servidor = ServidorFalso({
        ...respuestas(),
        'GET C_BPartner': (r) => ServidorFalso.urlDe(r).contains('neq') ? registros([]) : registros([registroCliente()]),
      });
      final resultado = await servidor.usarConCache(
        tester,
        () => putBPartner(
          id: 7,
          name: 'Comercial Azul S.A.',
          location: 'Vía España',
          taxID: '155-1-2020',
          dv: '08',
          cBPartnerGroupID: 104,
          email: 'azul@cliente.invalid',
          cTaxTypeID: 31,
          customerType: '03',
          context: context,
          userID: 70,
          locationID: 71,
        ),
      );
      expect(resultado['success'], true);
      expect(servidor.urls, [
        "GET /api/v1/models/C_BPartner?\$filter=TaxID eq '155-1-2020' and C_BPartner_ID neq 7",
        'PUT /api/v1/models/C_BPartner/7',
        'PUT /api/v1/models/AD_User/70',
        'PUT /api/v1/models/C_BPartner_Location/71',
        'PUT /api/v1/models/C_Location/72',
        'GET $urlCliente7',
      ]);
      expect(servidor.cuerpo('PUT /models/C_BPartner/7'), {
        'Name': 'Comercial Azul S.A.',
        'TaxID': '155-1-2020',
        'dv': '08',
        'C_BP_Group_ID': {'id': 104},
        'LCO_TaxIdType_ID': {'id': 31},
        'TipoClienteFE': '03',
      });
      expect(servidor.cuerpo('PUT /models/AD_User/70'), {'Name': 'Comercial Azul S.A.', 'EMail': 'azul@cliente.invalid'});
      expect(servidor.cuerpo('PUT /models/C_BPartner_Location/71'), {'Name': 'Vía España'});
      expect(servidor.cuerpo('PUT /models/C_Location/72'), {'Address1': 'Vía España'});
    });

    testWidgets('identificación repetida: avisa y no guarda', (tester) async {
      final context = await contexto(tester);
      final servidor = ServidorFalso(respuestas());
      final resultado = await servidor.usarConCache(
        tester,
        () => putBPartner(
          id: 8,
          name: 'Otro',
          location: 'Colón',
          taxID: '155-1-2020',
          cBPartnerGroupID: 104,
          email: '',
          cTaxTypeID: 31,
          customerType: '01',
          context: context,
          userID: null,
          locationID: null,
        ),
      );
      expect(resultado, {'success': false, 'message': 'La identificación ya está en uso por otro cliente.'});
      expect(servidor.urls, hasLength(1));
    });

    testWidgets('formulario: precarga tipo y DV, y Contribuyente sin DV sí puede guardar', (tester) async {
      final servidor = ServidorFalso({
        ...respuestas(),
        'GET C_BPartner': (r) => ServidorFalso.urlDe(r).contains('neq') ? registros([]) : registros([registroCliente()]),
      });
      await servidor.usar(() async {
        await montar(
          tester,
          const BPartnerDetailPage(
            bpartner: {
              'id': 7,
              'name': 'Comercial Azul S.A.',
              'TaxID': '155-1-2020',
              'dv': '08',
              'TipoClienteFE': '01',
              'LCO_TaxIdType_ID': 31,
              'C_BP_Group_ID': 104,
              'AD_User_ID': 70,
              'C_BPartner_Location_ID': 71,
              'email': 'azul@cliente.invalid',
              'locationName': 'Vía España',
            },
          ),
        );
        expect(find.text('Contribuyente'), findsOneWidget);
        expect(textoDe(tester, 'Nro. de identificación'), '155-1-2020');
        expect(textoDe(tester, 'DV *'), '08');

        await tester.enterText(campo('DV *'), '');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirmar'));
        await asentar(tester);
      });
      final enviado = servidor.cuerpo('PUT /models/C_BPartner/7') as Map;
      expect(enviado['TipoClienteFE'], '01');
      expect(enviado.containsKey('dv'), false);
    });

    testWidgets('cliente sin tipo se abre como Consumidor Final y con DV vacío', (tester) async {
      await ServidorFalso(respuestas()).usar(() => montar(tester, const BPartnerDetailPage(bpartner: {'id': 7, 'name': 'Ana'})));
      expect(find.text('Consumidor Final'), findsOneWidget);
      expect(textoDe(tester, 'DV'), '');
    });
  });

  testWidgets('la lista muestra la identificación y el DV solo si lo tiene', (tester) async {
    final servidor = ServidorFalso({
      ...respuestas(),
      'GET C_BPartner': registros([
        registroCliente(),
        {'id': 8, 'Name': 'Ana'},
      ]),
    });
    await servidor.usar(() => montar(tester, const BPartnerListPage(), conAnimacion: true));
    expect(find.text('155-1-2020'), findsOneWidget);
    expect(find.text('DV: 08'), findsOneWidget);
    expect(find.text('RUC Jurídico'), findsOneWidget);
    expect(find.text('Sin ID'), findsOneWidget);
    expect(find.textContaining('DV:'), findsOneWidget);
  });
}
