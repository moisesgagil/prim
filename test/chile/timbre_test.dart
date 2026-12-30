// Timbre electrónico (PDF417) de la boleta.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:primware/country/chile/chile_module.dart';
import 'package:primware/country/chile/chile_tickets.dart';
import 'package:primware/country/chile/sii/sii_document.dart';
import 'package:primware/country/chile/sii/sii_session.dart';
import 'package:primware/country/chile/sii/sii_stamp.dart';
import 'package:primware/country/country_module.dart';
import 'package:primware/country/money.dart';
import 'package:primware/country/panama/panama_module.dart';

import '../panama/apoyo.dart';

/// TED con el largo y la forma de uno real; las firmas son inventadas.
String tedDePrueba({String folio = '1234', String cliente = 'Consumidor Final', String producto = 'Azalea Bush'}) {
  String base64(int largo) => List.generate(largo, (i) => 'aB3+xZ9/kQ7mTw'[(i * 5 + i ~/ 7) % 14]).join();
  return '<TED version="1.0"><DD><RE>76543210-3</RE><TD>39</TD><F>$folio</F><FE>2026-12-08</FE><RR>66666666-6</RR>'
      '<RSR>$cliente</RSR><MNT>72910</MNT><IT1>$producto</IT1><CAF version="1.0"><DA><RE>76543210-3</RE>'
      '<RS>COMERCIAL ÑUÑOA Y COMPAÑIA LIMITADA</RS><TD>39</TD><RNG><D>1</D><H>5000</H></RNG><FA>2026-11-02</FA>'
      '<RSAPK><M>${base64(86)}==</M><E>Aw==</E></RSAPK><IDK>300</IDK></DA>'
      '<FRMA algoritmo="SHA1withRSA">${base64(86)}==</FRMA></CAF><TSTED>2026-12-08T17:28:42</TSTED></DD>'
      '<FRMT algoritmo="SHA1withRSA">${base64(86)}==</FRMT></TED>';
}

SiiDocument boleta(String ted, {String folio = '1234'}) => SiiDocument(dteCode: '39', folio: folio, ted: ted);

final orden = <String, dynamic>{
  'DocumentNo': '80006',
  'DateOrdered': '2026-12-08',
  'GrandTotal': 72910,
  'bpartner': {'name': 'Consumidor Final', 'taxID': '66666666-6'},
  'C_OrderLine': [],
};

Future<void> main() async {
  await prepararEntorno();
  setUp(() {
    CountryModule.current = ChileModule();
    Money.reset();
  });
  tearDownAll(() {
    CountryModule.current = PanamaModule();
    Money.reset();
  });

  test('el contenido es el TED sin espacios entre etiquetas y en ISO-8859-1', () {
    final ted = tedDePrueba(cliente: 'José Núñez');
    final bytes = siiStampBytes(boleta(ted.replaceAll('><', '>\n   <')));
    expect(latin1.decode(bytes), ted);
    expect(bytes.length, ted.length); // un byte por letra, también las tildes
  });

  test('un timbre dañado, de otro folio o no imprimible no se acepta', () {
    for (final malo in ['', '<TED/>', tedDePrueba().substring(0, 400), tedDePrueba(folio: '99'), tedDePrueba(producto: 'Té 茶')]) {
      expect(() => siiStampBytes(boleta(malo)), throwsFormatException);
    }
  });

  testWidgets('la boleta lleva timbre y leyendas; el provisorio no', (tester) async {
    final context = await contexto(tester);
    final emisor = SiiEmitter(
      orgId: 12, legalName: 'Store Central', rut: '76543210-3', resolutionNumber: '80', resolutionDate: DateTime(2014, 8, 22));
    // Con TIMBRES=<carpeta> guarda los PDF para leer el código con un lector externo.
    final carpeta = Platform.environment['TIMBRES'];
    final casos = {
      'normal': tedDePrueba(),
      'tildes': tedDePrueba(cliente: 'José Núñez Peñaloza', producto: 'Café & té, 1/2 kg'.replaceAll('&', '&amp;')),
      'largo': tedDePrueba(cliente: 'SOCIEDAD COMERCIAL AÑIHUÉ E HIJOS LTDA.X', producto: 'MANGUERA JARDÍN 1/2" (25 MTS.) C/PISTOLA'),
      'corto': tedDePrueba(cliente: 'A', producto: 'B'),
    };
    for (final caso in casos.entries) {
      final pdf = await generateBoletaTicket(orden, context: context, emitter: emisor, sii: boleta(caso.value));
      final texto = describirPdf(pdf);
      expect(texto, contains('BOLETA ELECTRÓNICA N° 1234'));
      expect(texto, contains('Timbre Electrónico SII'));
      expect(texto, contains('Res. N° 80 de 2014'));
      expect(texto, contains('Verifique documento: www.sii.cl'));
      if (carpeta != null) {
        File('$carpeta/${caso.key}.pdf').writeAsBytesSync(pdf);
        File('$carpeta/${caso.key}.txt').writeAsStringSync(caso.value);
      }
    }
    final provisorio = describirPdf(await generateBoletaTicket(orden, context: context, emitter: emisor));
    expect(provisorio, isNot(contains('Timbre Electrónico')));
    expect(
      () => generateBoletaTicket(orden, context: context, emitter: emisor, sii: boleta(tedDePrueba(folio: '99'))),
      throwsFormatException,
    );
  });
}
