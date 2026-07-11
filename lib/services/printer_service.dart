import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show FontWeight;
import 'package:flutter_blue_plus/flutter_blue_plus.dart'
    show BluetoothDevice, BluetoothService, BluetoothCharacteristic;
import 'package:niim_blue_flutter/niim_blue_flutter.dart' as niimbot;

import '../models/label_data.dart';
import '../models/printer_device.dart';

/// ---------------------------------------------------------------------------
/// PrinterAdapter
/// ---------------------------------------------------------------------------
/// Every NIIMBOT Flutter package on pub.dev has a slightly different API
/// (see comments in pubspec.yaml). To keep the rest of the app stable even
/// if `niim_blue_flutter` needs to be swapped for another package later,
/// all direct calls into the third-party package are isolated behind this
/// interface. If you switch packages, you only need to write a new class
/// that implements [PrinterAdapter] and change one line in [PrinterService].
abstract class PrinterAdapter {
  Future<List<PrinterDevice>> scan({Duration timeout});
  Future<void> connect(PrinterDevice device);
  Future<void> disconnect();
  bool get isConnected;
  void setOnDisconnect(void Function() onDisconnect);

  /// Renders label fields directly using the printer package's own drawing
  /// primitives (text/barcode), producing print-ready encoded image data.
  Future<void> printLabel({
    required LabelData data,
    required int copies,
  });
}

/// ---------------------------------------------------------------------------
/// NiimBlueAdapter — implementation backed by `niim_blue_flutter`.
/// ---------------------------------------------------------------------------
/// NOTE on B31 support: `niim_blue_flutter` knows the B31 model metadata, but
/// does not map B31/B3-series devices to a print task. The adapter therefore
/// lets auto-detection work for supported models and falls back to [B1PrintTask]
/// when the connected B31 returns no task.
class NiimBlueAdapter implements PrinterAdapter {
  /// Label stock type sent on every print job.
  ///
  /// B31 reports "Print error 2 = lackPaper" when this doesn't match the roll
  /// physically loaded (the gap/mark sensor can't find the label edges). B31
  /// supports: `withGaps` (die-cut gap labels — the common NIIMBOT stock),
  /// `black` (black-mark), `perforated`. If prints fail with "no paper" even
  /// though a roll is loaded, switch this to match the actual labels.
  static const niimbot.LabelType _labelType = niimbot.LabelType.withGaps;

  final niimbot.NiimbotBluetoothClient _client =
      niimbot.NiimbotBluetoothClient();

  void Function()? _onDisconnect;

  NiimBlueAdapter() {
    // Verbose protocol logging: prints every packet sent/received and the BLE
    // negotiation. Needed to diagnose B31, which currently answers no command.
    _client.debug = true;
    _client.setOnDisconnect(() => _onDisconnect?.call());
  }

  @override
  void setOnDisconnect(void Function() onDisconnect) {
    _onDisconnect = onDisconnect;
  }

  @override
  Future<List<PrinterDevice>> scan({
    Duration timeout = const Duration(seconds: 6),
  }) async {
    // `listDevices` is a static method on NiimbotBluetoothClient that scans
    // via flutter_blue_plus and returns matching BluetoothDevice objects.
    final devices =
        await niimbot.NiimbotBluetoothClient.listDevices(timeout: timeout);

    return devices
        .map<PrinterDevice>((d) => PrinterDevice(
              name: d.platformName.isNotEmpty
                  ? d.platformName
                  : 'NIIMBOT printer',
              id: d.remoteId.str,
              rawDevice: d,
            ))
        .toList();
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    // `connect()` takes no arguments; the target device must be set first
    // via `setDevice()`. We use the BluetoothDevice captured during scan().
    final rawDevice = device.rawDevice;
    if (rawDevice is BluetoothDevice) {
      _client.setDevice(rawDevice);
    }
    await _client.connect();

    if (rawDevice is BluetoothDevice) {
      await _dumpGattTable(rawDevice);
    }
  }

  /// Logs every BLE service + characteristic (UUID and properties) the printer
  /// exposes. The niim_blue_flutter client hard-codes the NIIMBOT service UUID
  /// and picks the *last* write/notify characteristic it sees — if B31 lays out
  /// its GATT table differently (extra characteristics, response on a different
  /// one), commands go out but no reply is parsed, which is the "everything
  /// times out" symptom we're seeing. This tells us exactly what B31 offers.
  Future<void> _dumpGattTable(BluetoothDevice device) async {
    try {
      final services = await device.discoverServices();
      for (final BluetoothService s in services) {
        debugPrint('BLE service ${s.uuid}');
        for (final BluetoothCharacteristic c in s.characteristics) {
          final p = c.properties;
          final flags = [
            if (p.write) 'write',
            if (p.writeWithoutResponse) 'writeNR',
            if (p.notify) 'notify',
            if (p.indicate) 'indicate',
            if (p.read) 'read',
          ].join(',');
          debugPrint('  char ${c.uuid}  [$flags]');
        }
      }
    } catch (e) {
      debugPrint('GATT dump failed: $e');
    }
  }

  @override
  Future<void> disconnect() async {
    await _client.disconnect();
  }

  @override
  bool get isConnected => _client.isConnected();

  @override
  Future<void> printLabel({
    required LabelData data,
    required int copies,
  }) async {
    _client.stopHeartbeat();
    _client.setPacketInterval(0);

    final options = niimbot.PrintOptions(
      totalPages: copies,
      density: 3,
      // See [_labelType]: change that constant to match the loaded roll if the
      // printer rejects jobs with "Print error 2 = lackPaper".
      labelType: _labelType,
    );

    // Auto-detection handles the models the package maps to a print task
    // (B1/B21/D110/D11...). For those, this returns the correct task.
    var task = _client.createPrintTask(options);

    if (task == null) {
      // B31 — and the whole B3 series — is present in the model registry but is
      // NOT mapped to any print task; even upstream niimbluelib omits it. The
      // firmware still speaks the modern "B1" packet protocol, so we fall back
      // to the B1 print task, constructed directly (the auto-detect map can't
      // reach it). If B31 turns out to need a different protocol, swapping this
      // for niimbot.D110MV4PrintTask is the next thing to try.
      final info = _client.getPrinterInfo();
      debugPrint(
        'printLabel: no auto print-task for modelId=${info.modelId} '
        '(meta=${_client.getModelMetadata()?.model}); '
        'falling back to B1PrintTask.',
      );
      task = niimbot.B1PrintTask(_client.abstraction, options);
    }

    final page = await _buildPage(data);

    try {
      await task.printInit();
      for (var i = 0; i < copies; i++) {
        await task.printPage(page.toEncodedImage(), 1);
      }
      await task.waitForFinished();
    } finally {
      _client.startHeartbeat();
    }
  }

  Future<niimbot.PrintPage> _buildPage(LabelData data) async {
    final w = data.size.widthPx();
    final h = data.size.heightPx();
    final page = niimbot.PrintPage(w, h);

    final topSectionBottom = (h * 0.72).round();
    final rightSectionLeft = (w * 0.63).round();
    final lineThickness = w >= 500 ? 3 : 2;
    final edge = lineThickness;
    final leftWidth = rightSectionLeft - edge;
    final rightWidth = w - rightSectionLeft - edge;
    final topHeight = topSectionBottom - edge;
    final fontSizes = data.fontSizes;

    _addLabelGrid(
      page,
      width: w,
      height: h,
      topSectionBottom: topSectionBottom,
      rightSectionLeft: rightSectionLeft,
      thickness: lineThickness,
      edge: edge,
    );

    // Left price panel.
    await page.addText(
      'ราคา',
      niimbot.TextOptions(
        x: edge + 12,
        y: edge + 12,
        fontSize: _font(fontSizes.priceLabel),
        fontWeight: FontWeight.bold,
      ),
    );
    await page.addText(
      'Price',
      niimbot.TextOptions(
        x: edge + 12,
        y: edge + 27,
        fontSize: _font(fontSizes.priceLabel),
        fontWeight: FontWeight.bold,
      ),
    );

    final priceText = data.price.trim().isEmpty ? '0' : data.price.trim();
    await page.addText(
      priceText,
      niimbot.TextOptions(
        x: (leftWidth * 0.43).round(),
        y: (topHeight * 0.38).round(),
        fontSize: _font(fontSizes.mainPrice),
        fontWeight: FontWeight.bold,
        align: niimbot.HAlignment.center,
        vAlign: niimbot.VAlignment.middle,
      ),
    );

    if (data.packageUnit.trim().isNotEmpty) {
      await page.addText(
        data.packageUnit.trim(),
        niimbot.TextOptions(
          x: (leftWidth * 0.64).round(),
          y: (topHeight * 0.39).round(),
          fontSize: _font(fontSizes.packageUnit),
          fontWeight: FontWeight.bold,
          vAlign: niimbot.VAlignment.middle,
        ),
      );
    }

    await page.addText(
      'ราคา (มูล) ต่อหน่วย',
      niimbot.TextOptions(
        x: edge + 12,
        y: (topHeight * 0.62).round(),
        fontSize: _font(fontSizes.unitLabel),
        fontWeight: FontWeight.bold,
      ),
    );
    await page.addText(
      'Price/Unit :',
      niimbot.TextOptions(
        x: edge + 12,
        y: (topHeight * 0.70).round(),
        fontSize: _font(fontSizes.unitLabel),
        fontWeight: FontWeight.bold,
      ),
    );

    final unitPrice = data.unitPrice.trim();
    if (unitPrice.isNotEmpty) {
      await page.addText(
        unitPrice,
        niimbot.TextOptions(
          x: (leftWidth * 0.59).round(),
          y: (topHeight * 0.80).round(),
          fontSize: _font(fontSizes.unitPrice),
          fontWeight: FontWeight.bold,
          align: niimbot.HAlignment.center,
          vAlign: niimbot.VAlignment.middle,
        ),
      );
    }

    if (data.unitName.trim().isNotEmpty) {
      await page.addText(
        data.unitName.trim(),
        niimbot.TextOptions(
          x: (leftWidth * 0.75).round(),
          y: (topHeight * 0.81).round(),
          fontSize: _font(fontSizes.unitName),
          fontWeight: FontWeight.bold,
          vAlign: niimbot.VAlignment.middle,
        ),
      );
    }

    // Right QR panel.
    final barcode = data.barcode.trim();
    if (barcode.isNotEmpty) {
      final qrSize = (rightWidth * 0.48).round();
      final qrCenterX = rightSectionLeft + (rightWidth / 2).round();
      final qrCenterY = edge + (topHeight * 0.34).round();

      page.addQR(
        barcode,
        niimbot.QROptions(
          x: qrCenterX,
          y: qrCenterY,
          width: qrSize,
          height: qrSize,
          align: niimbot.HAlignment.center,
          vAlign: niimbot.VAlignment.middle,
          ecl: niimbot.QRErrorCorrection.medium,
        ),
      );

      await page.addText(
        barcode,
        niimbot.TextOptions(
          x: qrCenterX,
          y: edge + (topHeight * 0.72).round(),
          fontSize: _font(fontSizes.barcodeText),
          align: niimbot.HAlignment.center,
          vAlign: niimbot.VAlignment.middle,
        ),
      );
    }

    if (data.dateText.trim().isNotEmpty) {
      await page.addText(
        data.dateText.trim(),
        niimbot.TextOptions(
          x: rightSectionLeft + (rightWidth / 2).round(),
          y: edge + (topHeight * 0.83).round(),
          fontSize: _font(fontSizes.dateText),
          fontWeight: FontWeight.bold,
          align: niimbot.HAlignment.center,
          vAlign: niimbot.VAlignment.middle,
        ),
      );
    }

    // Bottom product description panel.
    final descriptionLines = _splitDescription(data.productName);
    final descriptionLineHeight = (fontSizes.description * 1.5).round();
    for (var i = 0; i < descriptionLines.length; i++) {
      await page.addText(
        descriptionLines[i],
        niimbot.TextOptions(
          x: edge + 15,
          y: topSectionBottom + 22 + (i * descriptionLineHeight),
          fontSize: _font(fontSizes.description),
          fontWeight: FontWeight.bold,
        ),
      );
    }

    return page;
  }

  void _addLabelGrid(
    niimbot.PrintPage page, {
    required int width,
    required int height,
    required int topSectionBottom,
    required int rightSectionLeft,
    required int thickness,
    required int edge,
  }) {
    void line(int x, int y, int endX, int endY) {
      page.addLine(
        niimbot.LineOptions(
          x: x,
          y: y,
          endX: endX,
          endY: endY,
          thickness: thickness,
        ),
      );
    }

    final right = width - edge - 1;
    final bottom = height - edge - 1;

    line(edge, edge, right, edge);
    line(edge, bottom, right, bottom);
    line(edge, edge, edge, bottom);
    line(right, edge, right, bottom);
    line(edge, topSectionBottom, right, topSectionBottom);
    line(rightSectionLeft, edge, rightSectionLeft, topSectionBottom);
  }

  List<String> _splitDescription(String text) {
    final value = text.trim();
    if (value.isEmpty) {
      return const ['ชื่อสินค้า'];
    }

    final normalized = value.replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.length <= 34) {
      return [normalized];
    }

    final slashBreak = normalized.indexOf(' /');
    if (slashBreak > 12 && slashBreak < normalized.length - 6) {
      return [
        normalized.substring(0, slashBreak + 1).trimRight(),
        normalized.substring(slashBreak + 1).trimLeft(),
      ];
    }

    var splitAt = normalized.lastIndexOf(' ', 34);
    if (splitAt < 14) {
      splitAt = 34;
    }

    return [
      normalized.substring(0, splitAt).trimRight(),
      normalized.substring(splitAt).trimLeft(),
    ];
  }

  int _font(double value) => value.round();
}

/// Thrown when the connected hardware could not be matched to a known
/// NIIMBOT print-task profile (e.g. an unsupported/undetected B31 unit).
class PrinterNotDetectedException implements Exception {
  final String message;
  PrinterNotDetectedException(this.message);
  @override
  String toString() => message;
}

/// ---------------------------------------------------------------------------
/// PrinterService — app-facing ChangeNotifier consumed via Provider.
/// ---------------------------------------------------------------------------
/// UI code (home_screen.dart, label_editor_screen.dart) only talks to this
/// class — never to `niim_blue_flutter` directly. This keeps screens
/// testable and keeps the adapter swap-friendly.
class PrinterService extends ChangeNotifier {
  PrinterService({PrinterAdapter? adapter})
      : _adapter = adapter ?? NiimBlueAdapter() {
    _adapter.setOnDisconnect(_handleUnexpectedDisconnect);
  }

  final PrinterAdapter _adapter;

  PrinterConnectionState _state = PrinterConnectionState.disconnected;
  PrinterConnectionState get state => _state;

  PrinterDevice? _connectedDevice;
  PrinterDevice? get connectedDevice => _connectedDevice;

  List<PrinterDevice> _discovered = [];
  List<PrinterDevice> get discovered => List.unmodifiable(_discovered);

  String? _lastError;
  String? get lastError => _lastError;

  bool get isConnected => _state == PrinterConnectionState.connected;

  Future<void> scanPrinters() async {
    _state = PrinterConnectionState.scanning;
    _lastError = null;
    _discovered = [];
    notifyListeners();

    try {
      final results = await _adapter.scan();
      _discovered = results;
      _state = _connectedDevice != null
          ? PrinterConnectionState.connected
          : PrinterConnectionState.disconnected;
    } catch (e) {
      _lastError = 'ค้นหาเครื่องพิมพ์ไม่สำเร็จ: $e';
      _state = PrinterConnectionState.error;
    }
    notifyListeners();
  }

  Future<bool> connectPrinter(PrinterDevice device) async {
    _state = PrinterConnectionState.connecting;
    _lastError = null;
    notifyListeners();

    try {
      await _adapter.connect(device);
      _connectedDevice = device;
      _state = PrinterConnectionState.connected;
      notifyListeners();
      return true;
    } catch (e) {
      _lastError = 'เชื่อมต่อเครื่องพิมพ์ไม่สำเร็จ: $e';
      _state = PrinterConnectionState.error;
      _connectedDevice = null;
      notifyListeners();
      return false;
    }
  }

  Future<void> disconnectPrinter() async {
    try {
      await _adapter.disconnect();
    } catch (_) {
      // Ignore disconnect errors — we're tearing down the connection anyway.
    }
    _connectedDevice = null;
    _state = PrinterConnectionState.disconnected;
    notifyListeners();
  }

  bool isConnectedCheck() => isConnected;

  Future<void> printLabel(LabelData data, int copies) async {
    if (!isConnected) {
      throw StateError('ยังไม่ได้เชื่อมต่อเครื่องพิมพ์');
    }
    _lastError = null;
    try {
      await _adapter.printLabel(data: data, copies: copies);
    } catch (e) {
      _lastError = 'พิมพ์ไม่สำเร็จ: $e';
      notifyListeners();
      rethrow;
    }
  }

  void _handleUnexpectedDisconnect() {
    _connectedDevice = null;
    _state = PrinterConnectionState.disconnected;
    _lastError = 'การเชื่อมต่อกับเครื่องพิมพ์หลุด';
    notifyListeners();
  }

  @override
  void dispose() {
    _adapter.disconnect();
    super.dispose();
  }
}
