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
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black87, width: 2),
      ),
      child: Column(
        children: [
          Expanded(
            flex: 72,
            child: Row(
              children: [
                Expanded(
                  flex: 63,
                  child: _PricePanel(data: data),
                ),
                const VerticalDivider(
                  width: 2,
                  thickness: 2,
                  color: Colors.black87,
                ),
                Expanded(
                  flex: 37,
                  child: _QrPanel(data: data),
                ),
              ],
            ),
          ),
          const Divider(height: 2, thickness: 2, color: Colors.black87),
          Expanded(
            flex: 28,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  data.productName.isEmpty ? 'ชื่อสินค้า' : data.productName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: _previewFont(data.fontSizes.description),
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PricePanel extends StatelessWidget {
  final LabelData data;

  const _PricePanel({required this.data});

  @override
  Widget build(BuildContext context) {
    final unitPrice = data.unitPrice.trim();
    final unitName = data.unitName.trim();
    final fontSizes = data.fontSizes;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ราคา\nPrice',
            style: TextStyle(
              fontSize: _previewFont(fontSizes.priceLabel),
              height: 0.95,
              fontWeight: FontWeight.w800,
              color: Colors.black,
            ),
          ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    data.price.trim().isEmpty ? '0' : data.price.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: _previewFont(fontSizes.mainPrice),
                      height: 0.95,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    data.packageUnit.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: _previewFont(fontSizes.packageUnit),
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Text(
            'ราคา (มูล) ต่อหน่วย\nPrice/Unit :',
            style: TextStyle(
              fontSize: _previewFont(fontSizes.unitLabel),
              height: 0.95,
              fontWeight: FontWeight.w800,
              color: Colors.black,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: RichText(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(
                  style: const TextStyle(color: Colors.black),
                  children: [
                    TextSpan(
                      text: unitPrice.isEmpty ? '0.00' : unitPrice,
                      style: TextStyle(
                        fontSize: _previewFont(fontSizes.unitPrice),
                        height: 1,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (unitName.isNotEmpty)
                      TextSpan(
                        text: ' $unitName',
                        style: TextStyle(
                          fontSize: _previewFont(fontSizes.unitName),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QrPanel extends StatelessWidget {
  final LabelData data;

  const _QrPanel({required this.data});

  @override
  Widget build(BuildContext context) {
    final barcode = data.barcode.trim();
    final date = data.dateText.trim();
    final fontSizes = data.fontSizes;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: 56,
                height: 56,
                child: barcode.isEmpty
                    ? const SizedBox.shrink()
                    : BarcodeWidget(
                        barcode: Barcode.qrCode(),
                        data: barcode,
                        drawText: false,
                        errorBuilder: (context, error) => const SizedBox(),
                      ),
              ),
            ),
          ),
          Text(
            barcode.isEmpty ? 'Barcode' : barcode,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: _previewFont(fontSizes.barcodeText),
              height: 1,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            date,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: _previewFont(fontSizes.dateText),
              height: 1,
              fontWeight: FontWeight.w800,
              color: Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}

double _previewFont(double printFontSize) => printFontSize * 0.625;
