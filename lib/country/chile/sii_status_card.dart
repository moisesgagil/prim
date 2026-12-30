import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';

import 'sii/sii_api.dart';
import 'sii/sii_capabilities.dart';
import 'sii/sii_document.dart';
import '../../localization/app_locale.dart';
import 'boleta_print_flow.dart';
import 'pending_boleta_store.dart';

/// Bloque "Boleta electrónica" del detalle de una orden del POS: insignia de pendiente, folio,
/// estado SII del último `CDS_DTE_ReceptionLog` y botón para reimprimir la boleta.
///
/// No se muestra si el servidor no tiene el plugin SII y la venta no quedó pendiente.
class SiiStatusCard extends StatefulWidget {
  const SiiStatusCard({super.key, required this.order, this.textColor = Colors.black87});

  final Map<String, dynamic> order;
  final Color textColor;

  @override
  State<SiiStatusCard> createState() => _SiiStatusCardState();
}

class _SiiStatusCardState extends State<SiiStatusCard> {
  SiiDocument? _document;
  bool _loading = true;
  bool _pending = false;

  int? get _orderId {
    final id = widget.order['id'];
    return id is int ? id : int.tryParse(id?.toString() ?? '');
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final orderId = _orderId;
    final results = await Future.wait<Object?>([
      SiiApi.fetchDocument(SiiApi.saleInvoiceId(widget.order)),
      if (orderId != null) PendingBoletaStore.instance.contains(orderId),
    ]);
    if (!mounted) return;
    setState(() {
      _document = results.first as SiiDocument;
      _pending = results.length > 1 && results[1] == true;
      _loading = false;
    });
  }

  Future<void> _reprint() async {
    await printPosBoleta(context, widget.order);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final document = _document;
    final hidden = !_pending &&
        (_loading ? !SiiCapabilities.canIssueDte : document == null || document.status == SiiDocStatus.notAvailable);
    if (hidden) return const SizedBox.shrink();

    final status = document?.status;
    final color = switch (status) {
      SiiDocStatus.ready => Colors.green,
      SiiDocStatus.rejected => Colors.red,
      SiiDocStatus.pendingFolio || SiiDocStatus.pendingTed => Colors.orange,
      _ => Colors.grey,
    };
    final labelStyle = TextStyle(color: Colors.grey.shade600, fontSize: 12);
    final valueStyle = TextStyle(color: widget.textColor, fontSize: 13, fontWeight: FontWeight.w600);

    Widget row(String label, String? value) => value == null || value.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 90, child: Text(label, style: labelStyle)),
                Expanded(child: Text(value, style: valueStyle)),
              ],
            ),
          );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppLocale.siiSectionTitle.getString(context),
                  style: TextStyle(fontWeight: FontWeight.bold, color: widget.textColor),
                ),
              ),
              if (_pending)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    AppLocale.siiPendingTitle.getString(context),
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
          if (_loading)
            const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator(minHeight: 2))
          else if (document != null) ...[
            row(
              AppLocale.siiStatusLabel.getString(context),
              [siiStatusLabel(context, document.status), if (document.logStatus != null) '(${document.logStatus})'].join(' '),
            ),
            row(AppLocale.siiFolioLabel.getString(context), document.folio),
            row(AppLocale.siiTrackIdLabel.getString(context), document.trackId),
            row(AppLocale.siiErrorLabel.getString(context), document.error),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: _loading ? null : _refresh,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(AppLocale.refresh.getString(context)),
              ),
              ElevatedButton.icon(
                onPressed: _loading ? null : _reprint,
                icon: const Icon(Icons.print_outlined, size: 16),
                label: Text(AppLocale.siiReprint.getString(context)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Etiqueta del historial: la venta quedó sin folio o sin timbre al vender.
class PendingBoletaPill extends StatelessWidget {
  const PendingBoletaPill({super.key});

  @override
  Widget build(BuildContext context) {
    const color = Colors.orange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.hourglass_top, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            AppLocale.siiPendingTitle.getString(context),
            style: const TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
