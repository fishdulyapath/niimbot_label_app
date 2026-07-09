/// Represents a Bluetooth printer discovered during a scan.
///
/// This is a thin, package-agnostic model. [rawDevice] holds a reference to
/// whatever device object the underlying BLE package returned (for
/// niim_blue_flutter this will typically be a BluetoothDevice from
/// flutter_blue_plus, re-exported / wrapped by niim_blue_flutter).
/// Keeping it as `Object?` here means the rest of the app (UI, models)
/// never needs to import the printer package directly.
class PrinterDevice {
  final String name;
  final String id; // MAC address or platform device id
  final int? rssi;
  final Object? rawDevice;

  const PrinterDevice({
    required this.name,
    required this.id,
    this.rssi,
    this.rawDevice,
  });

  @override
  String toString() => 'PrinterDevice(name: $name, id: $id, rssi: $rssi)';

  @override
  bool operator ==(Object other) =>
      other is PrinterDevice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Connection lifecycle used by the UI to render status text/colors.
enum PrinterConnectionState {
  disconnected,
  scanning,
  connecting,
  connected,
  error,
}
