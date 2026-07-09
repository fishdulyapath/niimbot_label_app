import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';

import '../models/label_data.dart';

/// Visual, on-screen approximation of the physical label. This widget is
/// used purely for the "Preview Label" screen — actual print rendering is
/// done natively inside PrinterService/NiimBlueAdapter via
/// PrintPage.addText/addBarcode (sharper output than rasterizing a Flutter
/// widget). Keeping both in sync: if you change layout proportions here,
/// mirror the change in `NiimBlueAdapter._buildPage`.
class LabelPreview extends StatelessWidget {
  final LabelData data;

  /// Pixels-per-mm used only for on-screen sizing (not print resolution).
  final double screenScale;

  const LabelPreview({
    super.key,
    required this.data,
    this.screenScale = 6,
  });

  @override
  Widget build(BuildContext context) {
    final width = data.size.widthMm * screenScale;
    final height = data.size.heightMm * screenScale;

    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black87, width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            data.productName.isEmpty ? 'ชื่อสินค้า' : data.productName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: Colors.black,
            ),
          ),
          if (data.price.trim().isNotEmpty)
            Text(
              data.price,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: Colors.black,
              ),
            ),
          if (data.barcode.trim().isNotEmpty)
            SizedBox(
              width: width * 0.85,
              height: height * 0.28,
              child: BarcodeWidget(
                barcode: Barcode.code128(),
                data: data.barcode,
                drawText: true,
                style: const TextStyle(fontSize: 8),
                errorBuilder: (context, error) => Text(
                  data.barcode,
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
