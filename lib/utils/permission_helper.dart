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

/// Centralizes every permission needed for BLE scan/connect on Android.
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
/// permission_handler abstracts most of this, but we still request both
/// sets defensively since OEM Android builds vary.
class PermissionHelper {
  PermissionHelper._();

  static List<Permission> get _blePermissions => [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ];

  /// Requests everything needed for BLE scan + connect.
  /// Call this before starting a scan.
  static Future<PermissionCheckResult> requestBlePermissions() async {
    final statuses = await _blePermissions.request();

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
    for (final permission in _blePermissions) {
      final status = await permission.status;
      if (!status.isGranted) return false;
    }
    return true;
  }

  static Future<void> openSettings() => openAppSettings();
}
