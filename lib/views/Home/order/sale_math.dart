import '../../../country/money.dart';

/// Productos de la venta agrupados por impuesto.
class TaxGroup {
  const TaxGroup(this.base, this.rate);

  final double base;
  final double rate;
}

/// Cálculos de la venta antes de enviarla. Si la lista de precios incluye el impuesto
/// (`M_PriceList.IsTaxIncluded`), los montos ya lo traen y no se vuelve a sumar.
class SaleMath {
  const SaleMath({required this.money, required this.taxIncluded});

  final Money money;
  final bool taxIncluded;

  /// Impuesto de [amount] sin redondear.
  double tax(num amount, num rate) => taxIncluded ? amount - amount / (1 + rate / 100) : amount * (rate / 100);

  double total(double subtotal, double tax) => money.round(taxIncluded ? subtotal : subtotal + tax);

  /// Total que tendría la venta con una línea de descuento de [discountBase].
  double totalWithDiscount({
    required double subtotal,
    required double discountBase,
    required Map<int, TaxGroup> groups,
    int? discountTaxId,
    double? discountTaxRate,
  }) {
    if (taxIncluded) return money.round(subtotal - discountBase);
    final all = {...groups};
    if (discountTaxId != null) {
      final group = all[discountTaxId];
      all[discountTaxId] = TaxGroup(
        money.round((group?.base ?? 0.0) - discountBase),
        discountTaxRate ?? group?.rate ?? 0.0,
      );
    }
    final taxes = all.values.fold(0.0, (sum, group) => sum + money.round(tax(group.base, group.rate)));
    return money.round(subtotal - discountBase + money.round(taxes));
  }

  /// Mayor base de descuento cuyo efecto en el total ([effective]) no pasa de [gross].
  double discountBaseFor(double gross, double rate, double Function(double base) effective) {
    if (gross <= 0) return 0.0;
    final approximate = money.toUnitsFloor(taxIncluded ? gross : gross / (1 + rate / 100));
    var best = 0.0;
    var bestEffective = 0.0;
    for (var units = approximate - 10; units <= approximate + 10; units++) {
      if (units < 0) continue;
      final candidate = money.fromUnits(units);
      final candidateEffective = effective(candidate);
      if (candidateEffective <= gross && candidateEffective > bestEffective) {
        best = candidate;
        bestEffective = candidateEffective;
      }
    }
    return best;
  }
}
