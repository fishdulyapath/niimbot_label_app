import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show FontWeight;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' show BluetoothDevice;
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
/// NOTE on B31 support: as of writing this file, the package README lists
/// B1 / B21 / D110 / D11 as explicitly tested models, with "85+ models" via
/// auto-detection (`createPrintTask`). B31 is a label printer in the same
/// family and is LIKELY supported by auto-detection, but has not been
/// explicitly confirmed by the package author.
///
/// TODO(verify-B31): After wiring this up, test `client.createPrintTask()`
/// against a real B31. If it returns null ("Printer model not detected"),
/// check the package's GitHub issues / changelog for a B31-specific update,
/// or fall back to a different package (see pubspec.yaml comments) —
/// only the contents of this class need to change, thanks to [PrinterAdapter].
class NiimBlueAdapter implements PrinterAdapter {
  final niimbot.NiimbotBluetoothClient _client =
      niimbot.NiimbotBluetoothClient();

  void Function()? _onDisconnect;

  NiimBlueAdapter() {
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
              name: d.platformName.isNotEmpty ? d.platformName : 'NIIMBOT printer',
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

    final task = _client.createPrintTask(
      const niimbot.PrintOptions(
        totalPages: 1,
        density: 3,
        // TODO(verify-label-type): `labelType` is printer/label-stock
        // specific. withGaps works for many gap-detect labels; if prints
        // come out blank or mis-fed, consult niim_blue_flutter's docs /
        // niimblue wiki for the correct labelType for your B31 label roll.
        labelType: niimbot.LabelType.withGaps,
      ),
    );

    if (task == null) {
      _client.startHeartbeat();
      throw PrinterNotDetectedException(
        'ไม่พบรุ่นเครื่องพิมพ์ที่รองรับ (createPrintTask คืนค่า null) '
        'อาจเป็นเพราะ B31 ยังไม่ถูกรองรับใน niim_blue_flutter เวอร์ชันนี้',
      );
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

    // Product name — bold, top of label.
    await page.addText(
      data.productName,
      niimbot.TextOptions(
        x: w ~/ 2,
        y: (h * 0.22).round(),
        fontSize: 22,
        fontWeight: FontWeight.bold,
        align: niimbot.HAlignment.center,
        vAlign: niimbot.VAlignment.middle,
      ),
    );

    // Price — large, centered.
    if (data.price.trim().isNotEmpty) {
      await page.addText(
        data.price,
        niimbot.TextOptions(
          x: w ~/ 2,
          y: (h * 0.5).round(),
          fontSize: 30,
          fontWeight: FontWeight.bold,
          align: niimbot.HAlignment.center,
          vAlign: niimbot.VAlignment.middle,
        ),
      );
    }

    // Barcode/SKU — bottom of label.
    if (data.barcode.trim().isNotEmpty) {
      page.addBarcode(
        data.barcode,
        niimbot.BarcodeOptions(
          encoding: niimbot.BarcodeEncoding.code128,
          x: w ~/ 2,
          y: (h * 0.82).round(),
          width: (w * 0.85).round(),
          height: (h * 0.28).round(),
          align: niimbot.HAlignment.center,
          vAlign: niimbot.VAlignment.middle,
        ),
      );
    }

    return page;
  }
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
