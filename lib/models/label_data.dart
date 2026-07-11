/// Supported physical label sizes (in millimeters).
///
/// TODO: confirm exact printable sizes supported by your NIIMBOT B31 label
/// stock (B31 commonly uses 12/15/25/40mm continuous or die-cut rolls).
/// Add/remove entries here as needed — everything else in the app reads
/// from this enum, so it is the single place to edit label dimensions.
enum LabelSize {
  mm70x40(widthMm: 70, heightMm: 40),
  mm50x30(widthMm: 50, heightMm: 30),
  mm40x30(widthMm: 40, heightMm: 30),
  mm30x20(widthMm: 30, heightMm: 20);

  final double widthMm;
  final double heightMm;

  const LabelSize({required this.widthMm, required this.heightMm});

  String get label =>
      '${widthMm.toStringAsFixed(0)}x${heightMm.toStringAsFixed(0)} mm';

  /// Converts mm to printer dots at the given DPI (NIIMBOT printers are
  /// commonly 203 DPI; B31 print head is 203 DPI per public teardown info).
  /// TODO: verify DPI against your physical B31 unit if labels come out
  /// mis-scaled.
  int widthPx({int dpi = 203}) => (widthMm / 25.4 * dpi).round();
  int heightPx({int dpi = 203}) => (heightMm / 25.4 * dpi).round();
}

/// All the user-entered content needed to render + print one label.
class LabelData {
  final String productName;
  final String price;
  final String packageUnit;
  final String unitPrice;
  final String unitName;
  final String dateText;
  final String barcode; // barcode / SKU text
  final LabelSize size;
  final int copies;
  final LabelFontSizes fontSizes;

  const LabelData({
    required this.productName,
    required this.price,
    this.packageUnit = '',
    this.unitPrice = '',
    this.unitName = '',
    this.dateText = '',
    required this.barcode,
    required this.size,
    this.copies = 1,
    this.fontSizes = const LabelFontSizes(),
  });

  LabelData copyWith({
    String? productName,
    String? price,
    String? packageUnit,
    String? unitPrice,
    String? unitName,
    String? dateText,
    String? barcode,
    LabelSize? size,
    int? copies,
    LabelFontSizes? fontSizes,
  }) {
    return LabelData(
      productName: productName ?? this.productName,
      price: price ?? this.price,
      packageUnit: packageUnit ?? this.packageUnit,
      unitPrice: unitPrice ?? this.unitPrice,
      unitName: unitName ?? this.unitName,
      dateText: dateText ?? this.dateText,
      barcode: barcode ?? this.barcode,
      size: size ?? this.size,
      copies: copies ?? this.copies,
      fontSizes: fontSizes ?? this.fontSizes,
    );
  }

  bool get isValid => productName.trim().isNotEmpty && copies > 0;
}

/// Print-side font sizes for the standard price label template.
///
/// Preview widgets scale these numbers down for screen display, while
/// PrinterService sends them directly to NIIMBOT.
class LabelFontSizes {
  final double priceLabel;
  final double mainPrice;
  final double packageUnit;
  final double unitLabel;
  final double unitPrice;
  final double unitName;
  final double barcodeText;
  final double dateText;
  final double description;

  const LabelFontSizes({
    this.priceLabel = 13,
    this.mainPrice = 48,
    this.packageUnit = 18,
    this.unitLabel = 12,
    this.unitPrice = 28,
    this.unitName = 15,
    this.barcodeText = 11,
    this.dateText = 16,
    this.description = 16,
  });

  LabelFontSizes copyWith({
    double? priceLabel,
    double? mainPrice,
    double? packageUnit,
    double? unitLabel,
    double? unitPrice,
    double? unitName,
    double? barcodeText,
    double? dateText,
    double? description,
  }) {
    return LabelFontSizes(
      priceLabel: priceLabel ?? this.priceLabel,
      mainPrice: mainPrice ?? this.mainPrice,
      packageUnit: packageUnit ?? this.packageUnit,
      unitLabel: unitLabel ?? this.unitLabel,
      unitPrice: unitPrice ?? this.unitPrice,
      unitName: unitName ?? this.unitName,
      barcodeText: barcodeText ?? this.barcodeText,
      dateText: dateText ?? this.dateText,
      description: description ?? this.description,
    );
  }
}
