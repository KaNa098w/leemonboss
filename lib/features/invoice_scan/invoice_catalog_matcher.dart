/// Compare whole names while keeping model numbers, sizes and decimal marks.
String normalizeInvoiceProductName(String name) =>
    name
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp('[‐‑‒–—−]'), '-')
        .replaceAll(RegExp(r'[\s\u00a0]+'), ' ')
        .trim();

String? invoiceProductId(Map<String, dynamic> product) {
  final id = (product['id'] ?? product['product_id'])?.toString().trim();
  return id == null || id.isEmpty ? null : id;
}

enum InvoiceCatalogMatchKind { matched, notFound, ambiguous, alreadySelected }

class InvoiceCatalogMatch {
  const InvoiceCatalogMatch(this.kind, [this.product]);
  final InvoiceCatalogMatchKind kind;
  final Map<String, dynamic>? product;
}

InvoiceCatalogMatch matchInvoiceProductByName({
  required String name,
  required List<Map<String, dynamic>> candidates,
  required Set<String> excludedIds,
}) {
  final normalized = normalizeInvoiceProductName(name);
  if (normalized.isEmpty) {
    return const InvoiceCatalogMatch(InvoiceCatalogMatchKind.notFound);
  }
  final exact =
      candidates
          .where(
            (product) =>
                normalizeInvoiceProductName(
                  (product['name'] ?? '').toString(),
                ) ==
                normalized,
          )
          .toList();
  if (exact.isEmpty) {
    return const InvoiceCatalogMatch(InvoiceCatalogMatchKind.notFound);
  }
  final ids = exact.map(invoiceProductId).toSet();
  if (ids.contains(null) || ids.length != 1) {
    return const InvoiceCatalogMatch(InvoiceCatalogMatchKind.ambiguous);
  }
  if (excludedIds.contains(ids.single)) {
    return const InvoiceCatalogMatch(InvoiceCatalogMatchKind.alreadySelected);
  }
  return InvoiceCatalogMatch(InvoiceCatalogMatchKind.matched, exact.first);
}
