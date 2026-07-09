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
  final _barcodeCtrl = TextEditingController();
  final _copiesCtrl = TextEditingController(text: '1');

  LabelSize _size = LabelSize.mm70x40;
  bool _showPreview = false;
  bool _isPrinting = false;

  @override
  void dispose() {
    _productNameCtrl.dispose();
    _priceCtrl.dispose();
    _barcodeCtrl.dispose();
    _copiesCtrl.dispose();
    super.dispose();
  }

  LabelData _currentData() {
    final copies = int.tryParse(_copiesCtrl.text.trim()) ?? 1;
    return LabelData(
      productName: _productNameCtrl.text,
      price: _priceCtrl.text,
      barcode: _barcodeCtrl.text,
      size: _size,
      copies: copies < 1 ? 1 : copies,
    );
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
        const SnackBar(content: Text('ยังไม่ได้เชื่อมต่อเครื่องพิมพ์ กรุณาเชื่อมต่อก่อน')),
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
                  color: Colors.orange.withOpacity(0.12),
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
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'ราคา',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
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
                        .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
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
