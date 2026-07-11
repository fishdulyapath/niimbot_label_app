import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/label_data.dart';
import '../services/printer_service.dart';
import '../widgets/label_preview.dart';

class LabelEditorScreen extends StatefulWidget {
  const LabelEditorScreen({super.key});

  @override
  State<LabelEditorScreen> createState() => _LabelEditorScreenState();
}

class _LabelEditorScreenState extends State<LabelEditorScreen> {
  final _productNameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _packageUnitCtrl = TextEditingController(text: 'ลัง24');
  final _unitPriceCtrl = TextEditingController();
  final _unitNameCtrl = TextEditingController(text: 'ชิ้น');
  final _dateCtrl = TextEditingController(text: '07/07/2569');
  final _barcodeCtrl = TextEditingController();
  final _copiesCtrl = TextEditingController(text: '1');

  LabelSize _size = LabelSize.mm70x40;
  LabelFontSizes _fontSizes = const LabelFontSizes();
  bool _showPreview = false;
  bool _isPrinting = false;

  @override
  void dispose() {
    _productNameCtrl.dispose();
    _priceCtrl.dispose();
    _packageUnitCtrl.dispose();
    _unitPriceCtrl.dispose();
    _unitNameCtrl.dispose();
    _dateCtrl.dispose();
    _barcodeCtrl.dispose();
    _copiesCtrl.dispose();
    super.dispose();
  }

  LabelData _currentData() {
    final copies = int.tryParse(_copiesCtrl.text.trim()) ?? 1;
    return LabelData(
      productName: _productNameCtrl.text,
      price: _priceCtrl.text,
      packageUnit: _packageUnitCtrl.text,
      unitPrice: _unitPriceCtrl.text,
      unitName: _unitNameCtrl.text,
      dateText: _dateCtrl.text,
      barcode: _barcodeCtrl.text,
      size: _size,
      copies: copies < 1 ? 1 : copies,
      fontSizes: _fontSizes,
    );
  }

  void _updateFontSizes(LabelFontSizes value) {
    setState(() => _fontSizes = value);
  }

  Future<void> _onPrint() async {
    final data = _currentData();

    if (!data.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณากรอกชื่อสินค้าและจำนวนที่ถูกต้อง')),
      );
      return;
    }

    final printerService = context.read<PrinterService>();
    if (!printerService.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('ยังไม่ได้เชื่อมต่อเครื่องพิมพ์ กรุณาเชื่อมต่อก่อน')),
      );
      return;
    }

    setState(() => _isPrinting = true);
    try {
      await printerService.printLabel(data, data.copies);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('พิมพ์สำเร็จ ${data.copies} ใบ')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('พิมพ์ไม่สำเร็จ: $e')),
      );
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final printerService = context.watch<PrinterService>();
    final isConnected = printerService.isConnected;

    return Scaffold(
      appBar: AppBar(title: const Text('ออกแบบฉลาก')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isConnected)
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.orange),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'ยังไม่ได้เชื่อมต่อเครื่องพิมพ์ — กลับไปหน้าแรกเพื่อเชื่อมต่อก่อนพิมพ์',
                        style: TextStyle(color: Colors.orange),
                      ),
                    ),
                  ],
                ),
              ),
            TextField(
              controller: _productNameCtrl,
              decoration: const InputDecoration(
                labelText: 'ชื่อสินค้า',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'ราคา',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _packageUnitCtrl,
                    decoration: const InputDecoration(
                      labelText: 'หน่วยแพ็ก',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _unitPriceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'ราคาต่อหน่วย',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _unitNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'หน่วยย่อย',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _dateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'วันที่',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _barcodeCtrl,
              decoration: const InputDecoration(
                labelText: 'Barcode / SKU',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<LabelSize>(
                    initialValue: _size,
                    decoration: const InputDecoration(
                      labelText: 'ขนาดฉลาก',
                      border: OutlineInputBorder(),
                    ),
                    items: LabelSize.values
                        .map((s) =>
                            DropdownMenuItem(value: s, child: Text(s.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _size = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 100,
                  child: TextField(
                    controller: _copiesCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'จำนวน',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('ปรับขนาดตัวหนังสือ'),
              subtitle: const Text('ใช้กับ preview และตอนพิมพ์จริง'),
              children: [
                _FontSizeSlider(
                  label: 'หัวข้อ ราคา / Price',
                  value: _fontSizes.priceLabel,
                  min: 8,
                  max: 18,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(priceLabel: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'ราคาหลัก',
                  value: _fontSizes.mainPrice,
                  min: 32,
                  max: 64,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(mainPrice: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'หน่วยแพ็ก',
                  value: _fontSizes.packageUnit,
                  min: 10,
                  max: 28,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(packageUnit: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'หัวข้อ Price/Unit',
                  value: _fontSizes.unitLabel,
                  min: 8,
                  max: 18,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(unitLabel: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'ราคาต่อหน่วย',
                  value: _fontSizes.unitPrice,
                  min: 18,
                  max: 40,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(unitPrice: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'หน่วยย่อย',
                  value: _fontSizes.unitName,
                  min: 10,
                  max: 24,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(unitName: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'เลขใต้ QR',
                  value: _fontSizes.barcodeText,
                  min: 8,
                  max: 18,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(barcodeText: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'วันที่',
                  value: _fontSizes.dateText,
                  min: 10,
                  max: 24,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(dateText: value),
                  ),
                ),
                _FontSizeSlider(
                  label: 'รายละเอียดสินค้า',
                  value: _fontSizes.description,
                  min: 10,
                  max: 26,
                  onChanged: (value) => _updateFontSizes(
                    _fontSizes.copyWith(description: value),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _updateFontSizes(const LabelFontSizes()),
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('รีเซ็ตมาตรฐาน'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => setState(() => _showPreview = true),
              icon: const Icon(Icons.visibility),
              label: const Text('Preview Label'),
            ),
            if (_showPreview) ...[
              const SizedBox(height: 16),
              Center(child: LabelPreview(data: _currentData())),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _isPrinting ? null : _onPrint,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: isConnected ? null : Colors.grey,
              ),
              icon: _isPrinting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print),
              label: Text(_isPrinting ? 'กำลังพิมพ์...' : 'Print'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FontSizeSlider extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _FontSizeSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        Expanded(
          flex: 5,
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: (max - min).round(),
            label: value.round().toString(),
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            value.round().toString(),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}
