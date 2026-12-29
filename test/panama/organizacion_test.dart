// Datos fiscales de la organización (RUC y DV) en Ajustes.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/shared/button.widget.dart';
import 'package:primware/views/Home/settings/org_settings_card.dart';
import 'package:primware/views/Home/settings/settings_funtions.dart';

import 'apoyo.dart';

Map<String, Object?> respuestas() => {
  'GET C_Country': registros([
    {'id': 263, 'Name': 'Panamá', 'CountryCode': 'PA'},
  ]),
  'GET C_City': registros([
    {'id': 500, 'Name': 'Panamá'},
  ]),
  'GET AD_Org': registros([
    {'id': 11, 'Name': 'Comercial Istmo S.A.'},
  ]),
  'GET AD_OrgInfo': registros([
    {
      'uid': 'uu-org-11',
      'TaxID': '155648137-2-2017',
      'dv': '45',
      'Phone': '111-1111',
      'Phone2': '302-1234',
      'EMail': 'ventas@istmo.invalid',
      'C_Location_ID': {'id': 72},
    },
  ]),
  'GET /models/C_Location/72': {
    'id': 72,
    'Address1': 'Calle 50',
    'City': 'Panamá',
    'C_Country_ID': {'id': 263},
    'C_City_ID': {'id': 500},
  },
  'PUT /models/AD_Org/11': {'id': 11},
  'PUT /models/AD_OrgInfo/uu-org-11': {'id': 11},
  'PUT /models/C_Location/72': {'id': 72},
};

Future<void> main() async {
  await prepararEntorno();

  testWidgets('lee RUC, DV, teléfono y dirección', (tester) async {
    final context = await contexto(tester);
    final servidor = ServidorFalso(respuestas());
    final datos = await servidor.usar(() => fetchOrganizationSettings(context: context));
    expect(servidor.urls, [
      'GET /api/v1/models/AD_Org?\$filter=AD_Org_ID eq 11',
      'GET /api/v1/models/AD_OrgInfo?\$filter=AD_Org_ID eq 11',
      'GET /api/v1/models/C_Location/72',
    ]);
    expect(datos, {
      'adOrgId': 11,
      'cLocationId': 72,
      'name': 'Comercial Istmo S.A.',
      'taxId': '155648137-2-2017',
      'dv': '45',
      'phone': '302-1234',
      'email': 'ventas@istmo.invalid',
      'countryId': 263,
      'cityId': 500,
      'cityName': 'Panamá',
      'address1': 'Calle 50',
      'visualAddress': 'Calle 50',
    });
    expect(Token.adOrgInfoUU, 'uu-org-11');
  });

  testWidgets('guarda RUC y DV en AD_OrgInfo, y omite los campos vacíos', (tester) async {
    final context = await contexto(tester);
    Token.adOrgInfoUU = 'uu-org-11';
    Future<ServidorFalso> guardar({String? dv, String? telefono, String? correo}) async {
      final servidor = ServidorFalso(respuestas());
      final ok = await servidor.usar(
        () => saveOrganizationSettings(
          context: context,
          adOrgId: 11,
          cLocationId: 72,
          name: ' Comercial Istmo S.A. ',
          taxId: ' 155648137-2-2017 ',
          dv: dv,
          phone: telefono,
          email: correo,
          countryId: 263,
          cityId: 500,
          cityName: 'Panamá',
          address1: 'Calle 50',
        ),
      );
      expect(ok, true);
      return servidor;
    }

    final completo = await guardar(dv: ' 45 ', telefono: '302-1234', correo: 'ventas@istmo.invalid');
    expect(completo.urls, [
      'PUT /api/v1/models/AD_Org/11',
      'PUT /api/v1/models/AD_OrgInfo/uu-org-11',
      'PUT /api/v1/models/C_Location/72',
    ]);
    expect(completo.cuerpo('PUT /models/AD_Org/11'), {'Name': 'Comercial Istmo S.A.'});
    expect(completo.cuerpo('PUT /models/AD_OrgInfo/uu-org-11'), {
      'TaxID': '155648137-2-2017',
      'dv': '45',
      'Phone2': '302-1234',
      'EMail': 'ventas@istmo.invalid',
    });
    expect(completo.cuerpo('PUT /models/C_Location/72'), {
      'C_Country_ID': {'id': 263},
      'C_City_ID': {'id': 500},
      'City': 'Panamá',
      'Address1': 'Calle 50',
    });

    final vacio = await guardar(dv: ' ', telefono: '', correo: null);
    expect(vacio.cuerpo('PUT /models/AD_OrgInfo/uu-org-11'), {'TaxID': '155648137-2-2017'});
  });

  testWidgets('tarjeta: RUC obligatorio, DV opcional y el encabezado del ticket se actualiza', (tester) async {
    final servidor = ServidorFalso(respuestas());
    await servidor.usar(() async {
      await montar(tester, const Scaffold(body: SingleChildScrollView(child: OrgSettingsCard())));
      bool guardarActivo() =>
          tester
              .widget<ButtonPrimary>(find.byWidgetPredicate((w) => w is ButtonPrimary && w.texto == 'Guardar cambios'))
              .onPressed !=
          null;

      expect(textoDe(tester, 'RUC *'), '155648137-2-2017');
      expect(textoDe(tester, 'DV'), '45');
      expect(guardarActivo(), false);

      await tester.enterText(campo('RUC *'), '');
      await tester.pumpAndSettle();
      expect(guardarActivo(), false, reason: 'sin RUC no se guarda');

      await tester.enterText(campo('RUC *'), '9-999-999');
      await tester.enterText(campo('DV'), '');
      await tester.pumpAndSettle();
      expect(guardarActivo(), true, reason: 'el DV no es obligatorio');

      await tester.enterText(campo('DV'), '12');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(POSPrinter.headerTaxID, '9-999-999');
      expect(POSPrinter.headerDV, '12');
      await tester.pump(const Duration(seconds: 10)); // cierra el aviso
      await tester.pumpAndSettle();
    });
    final enviado = servidor.cuerpo('PUT /models/AD_OrgInfo/uu-org-11') as Map;
    expect(enviado['TaxID'], '9-999-999');
    expect(enviado['dv'], '12');
  });
}
