// Apoyo común de los tests que fijan el comportamiento de Panamá (etapa 1a).
//
// Estos tests se escribieron contra el código de LPA antes de moverlo a `lib/country/panama/`.
// Si uno falla después de mover código, el error está en el código: no se cambia el test.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:primware/API/endpoint.dart';
import 'package:primware/API/fe.api.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/API/user.api.dart';
import 'package:primware/localization/app_locale.dart';
import 'package:primware/views/Auth/login_view.dart';
import 'package:primware/views/Home/bpartner/bpartner_repository.dart';
import 'package:primware/views/Home/order/order_history_repository.dart';
import 'package:primware/views/Home/product/product_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String servidor = 'https://panama.invalid';

// ---------------------------------------------------------------------------
// Entorno
// ---------------------------------------------------------------------------

/// Localización y plugins. Se llama una vez, al inicio de `main`.
Future<void> prepararEntorno() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  PackageInfo.setMockInitialValues(
    appName: 'primware',
    packageName: 'test',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  final localization = FlutterLocalization.instance;
  await localization.ensureInitialized();
  localization.init(
    mapLocales: [const MapLocale('es', AppLocale.es), const MapLocale('en', AppLocale.en)],
    initLanguageCode: 'es',
  );
  setUp(reiniciarSesion);
}

/// Deja todo el estado global como una sesión de Panamá con organización 11.
void reiniciarSesion() {
  SharedPreferences.setMockInitialValues({});
  Base.baseURL = servidor;
  // Sin usuario ni clave, `usuarioAuth` termina sin pedir nada: las funciones usan `Token.auth`.
  usuarioController.clear();
  claveController.clear();
  Token.auth = 'Bearer prueba';
  Token.preAuth = null;
  Token.client = 1000000;
  Token.rol = 1000001;
  Token.organitation = 11;
  Token.warehouseID = 103;
  Token.adOrgInfoUU = null;
  UserData.id = 100;
  UserData.name = null;
  UserData.email = null;
  FESession.reset();
  POS.cPosID = null;
  POS.isPOS = false;
  POS.priceListID = null;
  POS.docTypeID = null;
  POS.docTypeName = null;
  POS.docTypeFEName = null;
  POS.docTypeRefundID = null;
  POS.docTypeRefundName = null;
  POS.docTypeRefundFEName = null;
  POS.docTypesComplete = [];
  limpiarEncabezado();
}

void limpiarEncabezado() {
  POSPrinter.logo = null;
  POSPrinter.isLogoSet = false;
  POSPrinter.headerName = POSPrinter.headerAddress = POSPrinter.headerTaxID = null;
  POSPrinter.headerDV = POSPrinter.headerPhone = POSPrinter.headerEmail = null;
  POSPrinter.header1 = POSPrinter.header2 = POSPrinter.header3 = POSPrinter.header4 = null;
  POSPrinter.footer1 = POSPrinter.footer2 = POSPrinter.footer3 = POSPrinter.footer4 = null;
}

/// Emisor de Panamá con logo, RUC, DV y las líneas libres del ticket.
void encabezadoPanama() {
  POSPrinter.logo = File('assets/img/logo.png').readAsBytesSync();
  POSPrinter.isLogoSet = true;
  POSPrinter.headerName = 'Comercial Istmo S.A.';
  POSPrinter.headerAddress = 'Calle 50, Ciudad de Panamá';
  POSPrinter.headerTaxID = '155648137-2-2017';
  POSPrinter.headerDV = '45';
  POSPrinter.headerPhone = '302-1234';
  POSPrinter.headerEmail = 'ventas@istmo.invalid';
  POSPrinter.header1 = 'Encabezado 1';
  POSPrinter.header2 = 'Encabezado 2';
  POSPrinter.header3 = 'Encabezado 3';
  POSPrinter.header4 = 'Encabezado 4';
  POSPrinter.footer1 = 'Pie 1';
  POSPrinter.footer2 = 'Pie 2';
  POSPrinter.footer3 = 'Pie 3';
  POSPrinter.footer4 = 'Pie 4';
}

/// PAC completo en sesión.
void sesionPAC() {
  FESession.hasFEConfig = true;
  FESession.configId = 1000003;
  FESession.organizationId = 11;
  FESession.pacId = 1000007;
  FESession.legalName = 'Proveedor PAC S.A.';
  FESession.taxId = '155709723-2-2021';
  FESession.resolution = '201-9721';
  FESession.resolutionDate = DateTime(2021, 10, 12);
}

/// Cachés de Hive en memoria. Sin esto, en macOS la app crearía la carpeta junto al ejecutable
/// de Flutter y la compartirían todos los archivos de test.
void usarCachesEnMemoria() {
  late Directory temporal;
  setUpAll(() async {
    temporal = await Directory.systemTemp.createTemp('primware-panama-test-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => temporal.path,
    );
    final previo = IOOverrides.current;
    IOOverrides.global = _CarpetaDeCacheAislada(temporal.path);
    try {
      for (final nombre in ['product_cache_v1', 'order_history_cache_v1', 'bpartner_cache_v1']) {
        await Hive.openBox<dynamic>(nombre, bytes: Uint8List(0));
      }
      await ProductRepository.instance.initialize();
      await OrderHistoryRepository.instance.initialize();
      await BPartnerRepository.instance.initialize();
    } finally {
      IOOverrides.global = previo;
    }
  });
  setUp(() async {
    for (final nombre in ['product_cache_v1', 'order_history_cache_v1', 'bpartner_cache_v1']) {
      await Hive.box<dynamic>(nombre).clear();
    }
  });
  tearDownAll(() async {
    await Hive.close();
    await temporal.delete(recursive: true);
  });
}

base class _CarpetaDeCacheAislada extends IOOverrides {
  _CarpetaDeCacheAislada(this.ruta);
  final String ruta;

  @override
  Directory createDirectory(String path) =>
      super.createDirectory(path.contains('primware-data') ? '$ruta/primware-data/cache' : path);
}

// ---------------------------------------------------------------------------
// Servidor REST falso
// ---------------------------------------------------------------------------

typedef Respuesta = Object? Function(http.Request request);

/// Responde por método y ruta, y guarda todo lo que pidió la app.
class ServidorFalso {
  ServidorFalso([Map<String, Object?> respuestas = const {}]) : respuestas = {...respuestas};

  /// Clave: `GET C_BPartner` (tabla) o `POST /auth/tokens` (ruta bajo `/api/v1`).
  /// Valor: cuerpo JSON (200), un [http.Response] o una función [Respuesta].
  final Map<String, Object?> respuestas;
  final List<http.Request> pedidos = [];

  /// `MÉTODO url` con la URL decodificada y sin el servidor.
  List<String> get urls => pedidos.map((r) => '${r.method} ${urlDe(r)}').toList();

  static String urlDe(http.Request r) => Uri.decodeFull(r.url.toString()).replaceFirst(servidor, '');

  http.Request pedido(String clave) => pedidos.singleWhere((r) => _claves(r).contains(clave));
  dynamic cuerpo(String clave) => jsonDecode(pedido(clave).body);
  List<String> urlsDe(String clave) =>
      pedidos.where((r) => _claves(r).contains(clave)).map(urlDe).toList();

  static List<String> _claves(http.Request r) {
    final ruta = r.url.path.replaceFirst('/api/v1', '');
    return ['${r.method} $ruta', if (ruta.startsWith('/models/')) '${r.method} ${ruta.substring(8)}'];
  }

  /// Igual que [usar], en tiempo real: para funciones que leen o escriben la caché.
  Future<T> usarConCache<T>(WidgetTester tester, Future<T> Function() accion) async =>
      (await tester.runAsync(() => usar(accion))) as T;

  Future<T> usar<T>(Future<T> Function() accion) => http.runWithClient(accion, () => MockClient(_responder));

  Future<http.Response> _responder(http.Request request) async {
    pedidos.add(request);
    for (final clave in _claves(request)) {
      if (!respuestas.containsKey(clave)) continue;
      var valor = respuestas[clave];
      if (valor is Respuesta) valor = valor(request);
      if (valor is http.Response) return valor;
      return respuestaJson(valor);
    }
    return http.Response('sin respuesta para ${request.method} ${request.url}', 404);
  }
}

http.Response respuestaJson(Object? cuerpo, [int estado = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(cuerpo)),
  estado,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> registros(List<Map<String, dynamic>> lista) => {'row-count': lista.length, 'records': lista};

// ---------------------------------------------------------------------------
// Widgets
// ---------------------------------------------------------------------------

/// Monta [hijo] con los idiomas de la app y una pantalla de escritorio.
Future<void> montar(
  WidgetTester tester,
  Widget hijo, {
  String idioma = 'es',
  Size pantalla = const Size(1200, 2400),
  bool conAnimacion = false,
}) async {
  tester.view.physicalSize = pantalla;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final localization = FlutterLocalization.instance;
  localization.translate(idioma);
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(idioma),
      supportedLocales: localization.supportedLocales,
      localizationsDelegates: localization.localizationsDelegates,
      home: hijo,
    ),
  );
  if (conAnimacion) return asentar(tester); // indicadores de carga: `pumpAndSettle` no terminaría
  await tester.pumpAndSettle();
}

Future<BuildContext> contexto(WidgetTester tester, [String idioma = 'es']) async {
  await montar(tester, const SizedBox(key: ValueKey('contexto')), idioma: idioma);
  return tester.element(find.byKey(const ValueKey('contexto')));
}

/// Avanza la pantalla cuando la acción pasa por la caché: Hive responde en tiempo real y el
/// resto del test corre con reloj simulado, así que hay que alternar los dos.
Future<void> asentar(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Campo de texto por su etiqueta.
Finder campo(String etiqueta) =>
    find.byWidgetPredicate((w) => w is TextField && w.decoration?.labelText == etiqueta, description: 'campo "$etiqueta"');

String textoDe(WidgetTester tester, String etiqueta) => tester.widget<TextField>(campo(etiqueta)).controller!.text;

/// Abre el desplegable [etiqueta] y elige [opcion].
Future<void> elegir(WidgetTester tester, String etiqueta, String opcion) async {
  await tester.tap(find.byWidgetPredicate((w) => w is InputDecorator && w.decoration.labelText == etiqueta));
  await tester.pumpAndSettle();
  await tester.tap(find.text(opcion).last);
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// PDF
// ---------------------------------------------------------------------------

/// Compara el contenido de un PDF con `goldens/<nombre>.txt`.
///
/// El golden trae los renglones del ticket (posición, fuente, tamaño y texto) y una huella de
/// todo lo que se dibuja: también falla si cambia una línea, el QR, el código de barras o una
/// posición. Se regenera con `flutter test --update-goldens`, solo si Moisés aprueba el cambio.
void compararTicket(Uint8List pdf, String nombre) {
  final actual = describirPdf(pdf);
  final archivo = File('test/panama/goldens/$nombre.txt');
  if (autoUpdateGoldenFiles) {
    archivo.writeAsStringSync(actual);
    return;
  }
  expect(actual, archivo.readAsStringSync().replaceAll('\r\n', '\n'), reason: 'El ticket "$nombre" cambió');
}

String describirPdf(Uint8List pdf) {
  final fuente = latin1.decode(pdf);
  final objetos = <String, String>{
    for (final m in RegExp(r'(\d+) 0 obj\n([\s\S]*?)\nendobj').allMatches(fuente)) m.group(1)!: m.group(2)!,
  };
  final salida = StringBuffer();
  var numero = 0;
  for (final pagina in objetos.values.where((o) => RegExp(r'/Type/Page[/>]').hasMatch(o))) {
    final medida = RegExp(r'/MediaBox\[([^\]]*)\]').firstMatch(pagina)!.group(1);
    final contenidos = RegExp(r'/Contents (?:\[([^\]]*)\]|(\d+) 0 R)').firstMatch(pagina)!;
    final ids = RegExp(r'(\d+) 0 R').allMatches(contenidos.group(0)!).map((m) => m.group(1)!);
    final contenido = ids.map((id) => _flujo(objetos[id]!)).join('\n');
    salida
      ..writeln('== página ${++numero} [$medida]')
      ..writeAll(_renglones(contenido, objetos), '\n')
      ..writeln()
      ..writeln('huella del dibujo: ${_huella(contenido)}');
  }
  final imagenes = objetos.values.where((o) => o.contains('/Subtype/Image'));
  for (final imagen in imagenes) {
    String dato(String clave) => RegExp('/$clave (\\d+)').firstMatch(imagen)?.group(1) ?? '?';
    salida.writeln('imagen ${dato('Width')}x${dato('Height')} huella ${_huella(_flujo(imagen))}');
  }
  return salida.toString();
}

String _flujo(String objeto) {
  final inicio = objeto.indexOf('stream') + 'stream'.length;
  final desde = objeto.startsWith('\r\n', inicio) ? inicio + 2 : inicio + 1;
  final largo = int.parse(RegExp(r'/Length (\d+)').firstMatch(objeto)!.group(1)!);
  final bytes = latin1.encode(objeto.substring(desde, desde + largo));
  return latin1.decode(objeto.contains('/FlateDecode') ? zlib.decode(bytes) : bytes);
}

/// FNV-1a de 32 bits: basta para detectar un cambio y no agrega dependencias.
String _huella(String texto) {
  var hash = 0x811c9dc5;
  for (final c in texto.codeUnits) {
    hash = ((hash ^ c) * 0x01000193) & 0xffffffff;
  }
  return '${texto.length}-${hash.toRadixString(16).padLeft(8, '0')}';
}

/// Junta las palabras que comparten renglón y fuente, con la posición de la primera.
List<String> _renglones(String contenido, Map<String, String> objetos) {
  final tokens = RegExp(r'\((?:\\.|[^\\()])*\)|\[|\]|/[^\s\[\]()/]+|[^\s\[\]()/]+').allMatches(contenido).map((m) => m.group(0)!);
  final pila = <List<double>>[];
  var ctm = <double>[1, 0, 0, 1, 0, 0];
  final operandos = <String>[];
  var fuente = '', tamano = '';
  var x = 0.0, y = 0.0;
  final renglones = <String>[];
  String? clave;
  double n(int desdeElFinal) => double.parse(operandos[operandos.length - desdeElFinal]);
  for (final token in tokens) {
    switch (token) {
      case 'q':
        pila.add([...ctm]);
      case 'Q':
        ctm = pila.removeLast();
      case 'cm':
        final m = [for (var i = 6; i > 0; i--) n(i)];
        ctm = [
          m[0] * ctm[0] + m[1] * ctm[2],
          m[0] * ctm[1] + m[1] * ctm[3],
          m[2] * ctm[0] + m[3] * ctm[2],
          m[2] * ctm[1] + m[3] * ctm[3],
          m[4] * ctm[0] + m[5] * ctm[2] + ctm[4],
          m[4] * ctm[1] + m[5] * ctm[3] + ctm[5],
        ];
      case 'Tf':
        final id = operandos[operandos.length - 2].substring(1);
        final objeto = objetos.values.firstWhere((o) => o.contains('/Name/$id/') || o.contains('/Name/$id>'), orElse: () => '');
        fuente = RegExp(r'/BaseFont/([^/>\s]+)').firstMatch(objeto)?.group(1) ?? id;
        tamano = operandos.last;
      case 'Td':
        x = n(2) * ctm[0] + n(1) * ctm[2] + ctm[4];
        y = n(2) * ctm[1] + n(1) * ctm[3] + ctm[5];
      case 'TJ':
        final texto = operandos
            .where((o) => o.startsWith('('))
            .map((o) => o.substring(1, o.length - 1).replaceAllMapped(RegExp(r'\\(.)'), (m) => m.group(1)!))
            .join();
        final nueva = '${y.toStringAsFixed(1)} $fuente $tamano';
        if (nueva == clave) {
          renglones.last += ' $texto';
        } else {
          renglones.add('(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)}) $fuente $tamano: $texto');
          clave = nueva;
        }
      default:
        operandos.add(token);
        continue;
    }
    operandos.clear();
  }
  return renglones;
}
