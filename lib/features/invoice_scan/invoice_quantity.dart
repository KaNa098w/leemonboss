bool isWholeInvoiceQuantity(double? value) =>
    value != null &&
    value.isFinite &&
    value > 0 &&
    value == value.truncateToDouble();

String formatInvoiceQuantity(double? value) =>
    isWholeInvoiceQuantity(value) ? value!.toInt().toString() : '';
