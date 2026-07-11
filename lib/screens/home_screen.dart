import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/printer_device.dart';
import '../services/printer_service.dart';
import '../utils/permission_helper.dart';
import '../widgets/printer_list_item.dart';
import 'label_editor_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _connectingId = false;
  String? _connectingDeviceId;

  @override
  void initState() {
    super.initState();
    // Surface a permission banner proactively, without prompting on launch.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPermissions());
  }

  Future<void> _checkPermissions() async {
    final has = await PermissionHelper.hasBlePermissions();
    if (!has && mounted) {
      setState(() {}); // triggers banner via FutureBuilder below if desired
    }
  }

  Future<void> _onScanPressed() async {
    final result = await PermissionHelper.requestBlePermissions();

    if (!result.granted) {
      if (!mounted) return;
      _showPermissionDialog(result.permanentlyDenied);
      return;
    }

    if (!mounted) return;
    await context.read<PrinterService>().scanPrinters();
  }

  void _showPermissionDialog(bool permanentlyDenied) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ต้องการสิทธิ์ Bluetooth'),
        content: Text(
          permanentlyDenied
              ? 'แอปถูกปฏิเสธสิทธิ์ Bluetooth/ตำแหน่งแบบถาวร กรุณาเปิดสิทธิ์ในหน้าตั้งค่าแอป'
              : 'แอปต้องการสิทธิ์ Bluetooth (และตำแหน่งบนบางรุ่น) เพื่อค้นหาเครื่องพิมพ์',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ปิด'),
          ),
          if (permanentlyDenied)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                PermissionHelper.openSettings();
              },
              child: const Text('เปิดตั้งค่า'),
            ),
        ],
      ),
    );
  }

  Future<void> _onConnect(PrinterDevice device) async {
    setState(() {
      _connectingId = true;
      _connectingDeviceId = device.id;
    });
    final ok = await context.read<PrinterService>().connectPrinter(device);
    if (mounted) {
      setState(() {
        _connectingId = false;
        _connectingDeviceId = null;
      });
      if (!ok) {
        final err = context.read<PrinterService>().lastError;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err ?? 'เชื่อมต่อไม่สำเร็จ')),
        );
      }
    }
  }

  Future<void> _onDisconnect() async {
    await context.read<PrinterService>().disconnectPrinter();
  }

  @override
  Widget build(BuildContext context) {
    final printerService = context.watch<PrinterService>();
    final state = printerService.state;
    final isScanning = state == PrinterConnectionState.scanning;
    final isConnected = printerService.isConnected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('NIIMBOT Label Printer'),
      ),
      body: Column(
        children: [
          _StatusBanner(state: state, error: printerService.lastError),
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: isScanning ? null : _onScanPressed,
              icon: isScanning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bluetooth_searching),
              label: Text(isScanning ? 'กำลังค้นหา...' : 'ค้นหาเครื่องพิมพ์'),
            ),
          ),
          Expanded(
            child: printerService.discovered.isEmpty
                ? Center(
                    child: Text(
                      isScanning
                          ? 'กำลังค้นหาอุปกรณ์บลูทูธ...'
                          : 'ยังไม่พบเครื่องพิมพ์ กด "ค้นหาเครื่องพิมพ์" เพื่อเริ่ม',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    itemCount: printerService.discovered.length,
                    itemBuilder: (context, index) {
                      final device = printerService.discovered[index];
                      final isThisConnected = isConnected &&
                          printerService.connectedDevice?.id == device.id;
                      final isThisBusy =
                          _connectingId && _connectingDeviceId == device.id;
                      return PrinterListItem(
                        device: device,
                        isConnected: isThisConnected,
                        isBusy: isThisBusy,
                        onConnect: () => _onConnect(device),
                        onDisconnect: _onDisconnect,
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const LabelEditorScreen()),
          );
        },
        icon: const Icon(Icons.label),
        label: const Text('ออกแบบฉลาก'),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final PrinterConnectionState state;
  final String? error;

  const _StatusBanner({required this.state, this.error});

  @override
  Widget build(BuildContext context) {
    late final Color color;
    late final String text;
    late final IconData icon;

    switch (state) {
      case PrinterConnectionState.connected:
        color = Colors.green;
        text = 'เชื่อมต่อแล้ว';
        icon = Icons.check_circle;
        break;
      case PrinterConnectionState.connecting:
        color = Colors.orange;
        text = 'กำลังเชื่อมต่อ...';
        icon = Icons.sync;
        break;
      case PrinterConnectionState.scanning:
        color = Colors.blue;
        text = 'กำลังค้นหาเครื่องพิมพ์...';
        icon = Icons.bluetooth_searching;
        break;
      case PrinterConnectionState.error:
        color = Colors.red;
        text = error ?? 'เกิดข้อผิดพลาด';
        icon = Icons.error;
        break;
      case PrinterConnectionState.disconnected:
        color = Colors.grey;
        text = 'ไม่ได้เชื่อมต่อ';
        icon = Icons.bluetooth_disabled;
        break;
    }

    return Container(
      width: double.infinity,
      color: color.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
