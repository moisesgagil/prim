import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../API/endpoint.dart';
import '../../../API/pos.api.dart';
import '../../../API/token.api.dart';

/// Venta del POS cuya boleta (folio + timbre) aún no se imprimió.
class PendingBoleta {
  const PendingBoleta({
    required this.orderId,
    required this.createdAt,
    this.invoiceId,
    this.documentNo,
    this.provisionalPrinted = false,
  });

  static const schemaVersion = 1;

  final int orderId;
  final int? invoiceId;
  final String? documentNo;
  final DateTime createdAt;

  /// Si ya se entregó al cliente el comprobante provisorio.
  final bool provisionalPrinted;

  PendingBoleta copyWith({int? invoiceId, String? documentNo, bool? provisionalPrinted}) => PendingBoleta(
    orderId: orderId,
    createdAt: createdAt,
    invoiceId: invoiceId ?? this.invoiceId,
    documentNo: documentNo ?? this.documentNo,
    provisionalPrinted: provisionalPrinted ?? this.provisionalPrinted,
  );

  Map<String, dynamic> toJson() => {
    'version': schemaVersion,
    'orderId': orderId,
    'invoiceId': invoiceId,
    'documentNo': documentNo,
    'createdAt': createdAt.toIso8601String(),
    'provisionalPrinted': provisionalPrinted,
  };

  static PendingBoleta? fromJson(dynamic value) {
    if (value is! Map || value['version'] != schemaVersion) return null;
    final orderId = int.tryParse(value['orderId']?.toString() ?? '');
    final createdAt = DateTime.tryParse(value['createdAt']?.toString() ?? '');
    if (orderId == null || createdAt == null) return null;
    return PendingBoleta(
      orderId: orderId,
      createdAt: createdAt,
      invoiceId: int.tryParse(value['invoiceId']?.toString() ?? ''),
      documentNo: value['documentNo']?.toString(),
      provisionalPrinted: value['provisionalPrinted'] == true,
    );
  }
}

/// Boletas pendientes de impresión, guardadas en el dispositivo por servidor, cliente,
/// organización y POS (mismo esquema que `HeldTicketStore`).
class PendingBoletaStore {
  PendingBoletaStore._();
  static final instance = PendingBoletaStore._();

  final ValueNotifier<int> count = ValueNotifier<int>(0);

  /// Ids de orden pendientes, para marcar el historial sin leer el almacenamiento cada vez.
  final ValueNotifier<Set<int>> orderIds = ValueNotifier<Set<int>>(const {});

  String get _key {
    final parts = [
      Base.baseURL ?? '',
      Token.client?.toString() ?? '',
      Token.organitation?.toString() ?? '',
      POS.cPosID?.toString() ?? 'non-pos',
    ];
    return 'pending_boletas_v1_${Uri.encodeComponent(parts.join('|'))}';
  }

  Future<List<PendingBoleta>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    var items = <PendingBoleta>[];
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          items = decoded.map(PendingBoleta.fromJson).whereType<PendingBoleta>().toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        }
      } catch (error) {
        debugPrint('Pending boletas could not be decoded: $error');
      }
    }
    _publish(items);
    return items;
  }

  Future<bool> contains(int orderId) async => (await load()).any((item) => item.orderId == orderId);

  /// Agrega la venta o actualiza la que ya estaba (conserva su fecha original).
  Future<void> upsert({required int orderId, int? invoiceId, String? documentNo, bool provisionalPrinted = false}) async {
    final items = await load();
    final index = items.indexWhere((item) => item.orderId == orderId);
    if (index >= 0) {
      final current = items[index];
      items[index] = current.copyWith(
        invoiceId: invoiceId,
        documentNo: documentNo,
        provisionalPrinted: current.provisionalPrinted || provisionalPrinted,
      );
    } else {
      items.insert(
        0,
        PendingBoleta(
          orderId: orderId,
          createdAt: DateTime.now(),
          invoiceId: invoiceId,
          documentNo: documentNo,
          provisionalPrinted: provisionalPrinted,
        ),
      );
    }
    await _write(items);
  }

  Future<void> remove(int orderId) async {
    final items = await load();
    final before = items.length;
    items.removeWhere((item) => item.orderId == orderId);
    if (items.length != before) await _write(items);
  }

  Future<void> refresh() async => load();

  Future<void> _write(List<PendingBoleta> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(items.map((item) => item.toJson()).toList()));
    _publish(items);
  }

  void _publish(List<PendingBoleta> items) {
    count.value = items.length;
    orderIds.value = Set.unmodifiable(items.map((item) => item.orderId));
  }
}
