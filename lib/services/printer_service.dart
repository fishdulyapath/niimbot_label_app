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
  /// NIIMBOT model id for the B31 (from the package's model registry). Used to
  /// seed printer metadata when the printer doesn't report its own model.
  static const int _b31ModelId = 5632;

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

    // B31 doesn't answer the model-id query during connect, so modelId comes
    // back null and printer metadata (crucially printheadPixels) is unavailable
    // — the print task would then default to 384px and clip a 70mm (≈559px)
    // label. Seed the B31 model id so getModelMetadata() resolves to the real
    // 600px print head. Only do this when detection genuinely failed, so a
    // printer that DOES report its model is left untouched.
    if (_client.info.modelId == null) {
      _client.info.modelId = _b31ModelId;
      debugPrint('Seeded modelId=$_b31ModelId (B31) after failed auto-detect.');
    }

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

    const options = niimbot.PrintOptions(
      totalPages: 1,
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
      await _waitForFinished(task);
    } finally {
      _client.startHeartbeat();
    }
  }

  /// Waits for the print job to physically complete.
  ///
  /// We deliberately do NOT use `task.waitForFinished()`: on B1PrintTask it
  /// polls the printer status command (0xa3), which B31 never answers, and the
  /// package's poller has a race that completes its Future twice — spamming
  /// "Bad state: Future already completed". Instead we poll `printEnd()`
  /// ourselves, strictly sequentially (no overlapping timers), which returns
  /// true once the printer reports the job finished. The page data is already
  /// sent by this point, so if the printer never confirms we simply stop after
  /// a cap rather than hang or crash.
  Future<void> _waitForFinished(niimbot.AbstractPrintTask task) async {
    const maxAttempts = 20; // ~10s at 500ms spacing
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        if (await task.printEnd()) return; // printer confirmed finished
      } catch (_) {
        // No/late response — keep polling; the image was already transferred.
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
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
