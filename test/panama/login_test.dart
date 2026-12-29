// Lo que el login de Panamá pide al servidor, en qué orden y qué deja en la sesión.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/fe.api.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/shared/custom_app_menu.dart';
import 'package:primware/views/Auth/auth_funtions.dart';
import 'package:primware/views/Auth/login_view.dart';

import 'apoyo.dart';

Map<String, Object?> respuestasDeLogin() => {
  'POST /auth/tokens': {'token': 'nuevo', 'userId': 100},
  'GET AD_User': registros([
    {'uid': 'uu-100', 'Name': 'Ana Vendedora', 'EMail': 'ana@istmo.invalid'},
  ]),
  'GET FE_PAC_Config': registros([
    {
      'id': 3,
      'AD_Org_ID': {'id': 11},
      'FE_PAC_ID': {'id': 7},
    },
  ]),
  'GET FE_PAC': registros([
    {'FE_LegalName': 'Proveedor PAC S.A.'},
  ]),
  'GET C_POS': registros([
    {
      'id': 100,
      'M_PriceList_ID': {'id': 101},
      'C_DocType_ID': {
        'id': 132,
        'Name': 'POS Order',
        'DocSubTypeSO': {'id': 'WR'},
        'FE_tipoDocumento': {'id': '01', 'identifier': 'Factura de operación interna'},
      },
      'C_DocTypeRefund_ID': {
        'id': 133,
        'Name': 'Devolución',
        'DocSubTypeSO': {'id': 'RM'},
        'FE_tipoDocumento': {'id': '04', 'identifier': 'Nota de Crédito referente a FE'},
      },
    },
  ]),
  'GET M_PriceList': registros([
    {
      'id': 101,
      'M_PriceList_Version': [
        {'id': 104},
      ],
    },
  ]),
  'GET C_Tax': registros([]),
  'GET C_PaymentTerm': registros([
    {'id': 105},
  ]),
  'GET C_DocType': registros([
    {
      'id': 132,
      'Name': 'POS Order',
      'DocSubTypeSO': {'id': 'WR'},
      'FE_tipoDocumento': {'identifier': 'Factura de operación interna'},
    },
    {'id': 140, 'Name': 'Cotización'},
  ]),
  'GET CDS_POSPrinterConfig': registros([]),
  'GET AD_OrgInfo': registros([
    {
      'uid': 'uu-org-11',
      'AD_Client_ID': {'identifier': 'Comercial Istmo S.A.'},
      'C_Location_ID': {'Address1': 'Calle 50', 'Address2': 'Piso 3'},
      'Phone': '111-1111',
      'Phone2': '302-1234',
      'TaxID': '155648137-2-2017',
      'dv': '45',
      'EMail': 'ventas@istmo.invalid',
    },
  ]),
  'GET AD_Chart': registros([]),
  'GET C_POSTenderType': registros([]),
};

const urlFEConfig =
    'GET /api/v1/models/FE_PAC_Config?\$filter=AD_Org_ID eq 11 OR AD_Org_ID eq 0'
    '&\$select=AD_Org_ID,FE_PAC_ID&\$orderby=FE_PAC_Config_ID&\$top=100&\$skip=0';
const urlFEPac =
    'GET /api/v1/models/FE_PAC?\$filter=FE_PAC_ID eq 7&\$select=FE_LegalName,TaxID,FE_Resolution,FE_ResolutionDate';
const urlOrgInfo = 'GET /api/v1/models/AD_OrgInfo?\$filter=AD_Org_ID eq 11&\$expand=C_Location_ID';
const urlVersion = 'GET /api/v1/models/M_PriceList?\$filter=M_PriceList_ID eq 101&\$expand=M_PriceList_Version';
const urlsFinales = [
  urlOrgInfo,
  "GET /api/v1/models/AD_Chart?\$filter=Name eq 'Sales YTD'",
  "GET /api/v1/models/AD_Chart?\$filter=Name eq 'Sales Per Day'",
  "GET /api/v1/models/AD_Chart?\$filter=Name eq 'Sales YTD By SalesRep'",
  "GET /api/v1/models/AD_Chart?\$filter=Name eq 'Sales Per Day By Product Category'",
  'GET /api/v1/models/C_POSTenderType',
];

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();

  Future<ServidorFalso> iniciarSesion(WidgetTester tester, [Map<String, Object?> cambios = const {}]) async {
    usuarioController.text = 'ana';
    claveController.text = 'clave';
    final context = await contexto(tester);
    final servidor = ServidorFalso({...respuestasDeLogin(), ...cambios});
    expect(await servidor.usar(() => usuarioAuth(context: context, forceNewToken: true)), true);
    return servidor;
  }

  testWidgets('con terminal: peticiones en orden, tipos FE, RUC y DV', (tester) async {
    POS.cPosID = 100;
    final servidor = await iniciarSesion(tester);

    expect(servidor.cuerpo('POST /auth/tokens'), {
      'userName': 'ana',
      'password': 'clave',
      'parameters': {'clientId': 1000000, 'roleId': 1000001, 'organizationId': 11, 'warehouseId': 103, 'language': 'en_US'},
    });
    expect(servidor.urls.first, 'POST /api/v1/auth/tokens');
    expect(servidor.urls[1], startsWith('GET /api/v1/models/AD_User'));
    expect(servidor.urls.skip(2), [
      urlFEConfig,
      urlFEPac,
      'GET /api/v1/models/C_POS?\$filter=C_POS_ID eq 100&\$expand=C_DocType_ID,C_DocTypeRefund_ID,C_BankAccount_ID',
      urlVersion,
      'GET /api/v1/models/C_Tax',
      'GET /api/v1/models/CDS_POSPrinterConfig?\$filter=C_POS_ID eq 100',
      ...urlsFinales,
    ]);

    expect(Token.auth, 'Bearer nuevo');
    expect(FESession.hasFEConfig, true);
    expect(FESession.legalName, 'Proveedor PAC S.A.');
    expect(POS.isPOS, true);
    expect(POS.docTypeFEName, 'Factura de operación interna');
    expect(POS.docTypeRefundFEName, 'Nota de Crédito referente a FE');
    expect(POS.docTypesComplete, [
      {'id': '132', 'name': 'POS Order', 'DocSubTypeSO': 'WR', 'FE_tipoDocumento': 'Factura de operación interna'},
      {'id': '133', 'name': 'Devolución', 'DocSubTypeSO': 'RM', 'FE_tipoDocumento': 'Nota de Crédito referente a FE'},
    ]);

    expect(POSPrinter.headerName, 'Comercial Istmo S.A.');
    expect(POSPrinter.headerAddress, 'Calle 50, Piso 3');
    expect(POSPrinter.headerTaxID, '155648137-2-2017');
    expect(POSPrinter.headerDV, '45');
    expect(POSPrinter.headerPhone, '302-1234');
    expect(POSPrinter.headerEmail, 'ventas@istmo.invalid');
    expect(POSPrinter.logo, isNotNull);
    expect(POSPrinter.isLogoSet, false);
  });

  testWidgets('sin terminal: carga los tipos de documento con FE_tipoDocumento', (tester) async {
    final servidor = await iniciarSesion(tester, {'GET C_POS': registros([])});

    expect(servidor.urls.skip(2), [
      urlFEConfig,
      urlFEPac,
      'GET /api/v1/models/C_POS?\$filter=C_POS_ID eq null&\$expand=C_DocType_ID,C_DocTypeRefund_ID,C_BankAccount_ID',
      'GET /api/v1/models/M_PriceList?\$filter=IsSOPriceList eq true AND IsDefault eq true',
      urlVersion,
      'GET /api/v1/models/C_PaymentTerm?\$filter=IsDefault eq true',
      'GET /api/v1/models/C_Tax',
      "GET /api/v1/models/C_DocType?\$filter=DocBaseType eq 'SOO'&\$orderby=Name&\$select=Name,DocSubTypeSO,FE_tipoDocumento",
      ...urlsFinales,
    ]);
    expect(POS.isPOS, false);
    expect(POS.docTypeFEName, null);
    expect(POS.docTypesComplete, [
      {'id': '132', 'name': 'POS Order', 'DocSubTypeSO': 'WR', 'FE_tipoDocumento': 'Factura de operación interna'},
      {'id': '140', 'name': 'Cotización', 'DocSubTypeSO': '', 'FE_tipoDocumento': null},
    ]);
  });

  testWidgets('sin PAC configurado el login termina igual y la FE queda apagada', (tester) async {
    sesionPAC();
    POS.cPosID = 100;
    await iniciarSesion(tester, {'GET FE_PAC_Config': registros([])});
    expect(FESession.hasFEConfig, false);
    expect(FESession.legalName, null);
    expect(POSPrinter.headerTaxID, '155648137-2-2017');
  });

  testWidgets('la sesión vencida (401) borra los datos del PAC', (tester) async {
    sesionPAC();
    final context = await contexto(tester);
    await ServidorFalso().usar(() async {
      await handle401(context);
      await tester.pump();
      expect(FESession.hasFEConfig, false);
      expect(FESession.legalName, null);
      expect(Token.auth, null);
      await tester.pump(const Duration(seconds: 10)); // cierra el aviso
      await tester.pumpAndSettle();
    });
  });

  testWidgets('cerrar sesión borra los datos del PAC y los tipos FE', (tester) async {
    sesionPAC();
    POS.docTypeFEName = 'Factura de operación interna';
    POS.docTypeRefundFEName = 'Nota de Crédito referente a FE';
    await ServidorFalso().usar(() async {
      await montar(tester, const Scaffold(body: MenuDrawer()));
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(FESession.hasFEConfig, false);
      expect(FESession.legalName, null);
      expect(POS.docTypeFEName, null);
      expect(POS.docTypeRefundFEName, null);
      expect(find.byType(LoginPage), findsOneWidget);
    });
  });
}
