import 'package:flutter/material.dart';

import '../models/printer_device.dart';

class PrinterListItem extends StatelessWidget {
  final PrinterDevice device;
  final bool isConnected;
  final bool isBusy;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  const PrinterListItem({
    super.key,
    required this.device,
    required this.isConnected,
    required this.isBusy,
    required this.onConnect,
    required this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: Icon(
          Icons.print,
          color: isConnected ? Colors.green : Colors.grey,
        ),
        title: Text(
          device.name.isNotEmpty ? device.name : 'ไม่ทราบชื่ออุปกรณ์',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          device.id.isNotEmpty
              ? device.id
              : (device.rssi != null ? 'RSSI: ${device.rssi}' : '-'),
        ),
        trailing: isBusy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : FilledButton.tonal(
                onPressed: isConnected ? onDisconnect : onConnect,
                style: FilledButton.styleFrom(
                  backgroundColor: isConnected
                      ? Colors.red.withOpacity(0.1)
                      : null,
                  foregroundColor: isConnected ? Colors.red : null,
                ),
                child: Text(isConnected ? 'Disconnect' : 'Connect'),
              ),
      ),
    );
  }
}
