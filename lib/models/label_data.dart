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

  String get label => '${widthMm.toStringAsFixed(0)}x${heightMm.toStringAsFixed(0)} mm';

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
  final String barcode; // barcode / SKU text
  final LabelSize size;
  final int copies;

  const LabelData({
    required this.productName,
    required this.price,
    required this.barcode,
    required this.size,
    this.copies = 1,
  });

  LabelData copyWith({
    String? productName,
    String? price,
    String? barcode,
    LabelSize? size,
    int? copies,
  }) {
    return LabelData(
      productName: productName ?? this.productName,
      price: price ?? this.price,
      barcode: barcode ?? this.barcode,
      size: size ?? this.size,
      copies: copies ?? this.copies,
    );
  }

  bool get isValid =>
      productName.trim().isNotEmpty && copies > 0;
}
