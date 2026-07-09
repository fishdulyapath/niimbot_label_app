import 'dart:io' show Platform;

import 'package:permission_handler/permission_handler.dart';

/// Result of a permission check, so callers can show a precise dialog
/// instead of a generic "permission denied" message.
class PermissionCheckResult {
  final bool granted;
  final List<Permission> missing;
  final bool permanentlyDenied;

  const PermissionCheckResult({
    required this.granted,
    required this.missing,
    required this.permanentlyDenied,
  });
}

/// Centralizes every permission needed for BLE scan/connect, per platform.
///
/// Android version behavior:
/// - Android 12+ (API 31+): BLUETOOTH_SCAN + BLUETOOTH_CONNECT are runtime
///   permissions. Because AndroidManifest declares BLUETOOTH_SCAN with
///   `neverForLocation`, location permission is NOT required on these
///   devices for scanning.
/// - Android <12: classic BLUETOOTH/BLUETOOTH_ADMIN are normal (manifest-only)
///   permissions, but BLE scan results are gated behind location permission
///   at the OS level, so ACCESS_FINE_LOCATION must be requested at runtime.
///
/// iOS behavior:
/// - There is NO runtime permission to request up-front for BLE. CoreBluetooth
///   (via flutter_blue_plus) shows the system Bluetooth prompt automatically the
///   first time a scan starts, driven by NSBluetoothAlwaysUsageDescription in
///   Info.plist. Location is not needed.
/// - permission_handler's `Permission.bluetooth` on iOS is unreliable: for a
///   not-yet-determined status its `request()` frequently reports
///   `permanentlyDenied`, which is exactly what produced the false "ปฏิเสธถาวร"
///   dialog. So on iOS we do NOT gate the scan behind permission_handler — we
///   let flutter_blue_plus surface the native prompt, and only treat an
///   *already explicitly denied* status as blocking.
class PermissionHelper {
  PermissionHelper._();

  static const List<Permission> _androidBlePermissions = [
    Permission.bluetoothScan,
    Permission.bluetoothConnect,
    Permission.locationWhenInUse,
  ];

  /// Requests everything needed for BLE scan + connect.
  /// Call this before starting a scan.
  static Future<PermissionCheckResult> requestBlePermissions() async {
    if (Platform.isIOS) {
      // Only block if the user has *explicitly* denied Bluetooth before (iOS
      // never re-prompts in that case). Otherwise let the scan proceed so
      // CoreBluetooth can show the native prompt.
      final status = await Permission.bluetooth.status;
      if (status.isPermanentlyDenied || status.isRestricted) {
        return const PermissionCheckResult(
          granted: false,
          missing: [Permission.bluetooth],
          permanentlyDenied: true,
        );
      }
      return const PermissionCheckResult(
        granted: true,
        missing: [],
        permanentlyDenied: false,
      );
    }

    final statuses = await _androidBlePermissions.request();

    final missing = <Permission>[];
    var permanentlyDenied = false;

    statuses.forEach((permission, status) {
      if (!status.isGranted) {
        missing.add(permission);
      }
      if (status.isPermanentlyDenied) {
        permanentlyDenied = true;
      }
    });

    return PermissionCheckResult(
      granted: missing.isEmpty,
      missing: missing,
      permanentlyDenied: permanentlyDenied,
    );
  }

  /// Quick check (no prompt) — useful for deciding whether to show a
  /// "permission needed" banner on the Home screen without nagging the user.
  static Future<bool> hasBlePermissions() async {
    if (Platform.isIOS) {
      // No banner on iOS: the prompt is handled inline by the first scan.
      // Only report "missing" if Bluetooth was explicitly denied.
      final status = await Permission.bluetooth.status;
      return !(status.isPermanentlyDenied || status.isRestricted);
    }

    for (final permission in _androidBlePermissions) {
      final status = await permission.status;
      if (!status.isGranted) return false;
    }
    return true;
  }

  static Future<void> openSettings() => openAppSettings();
}
