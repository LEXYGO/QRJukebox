import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

class PermissionResult {
  final bool granted;
  final bool permanentlyDenied;

  const PermissionResult({
    required this.granted,
    required this.permanentlyDenied,
  });
}

Future<PermissionResult> checkAndRequestStoragePermission() async {
  if (!Platform.isAndroid) {
    return const PermissionResult(granted: true, permanentlyDenied: false);
  }

  if (await Permission.audio.isGranted || await Permission.storage.isGranted) {
    return const PermissionResult(granted: true, permanentlyDenied: false);
  }

  final audioStatus = await Permission.audio.request();
  if (audioStatus.isGranted) {
    return const PermissionResult(granted: true, permanentlyDenied: false);
  }

  final storageStatus = await Permission.storage.request();
  if (storageStatus.isGranted) {
    return const PermissionResult(granted: true, permanentlyDenied: false);
  }

  final permanentlyDenied = await Permission.audio.isPermanentlyDenied ||
      await Permission.storage.isPermanentlyDenied;

  return PermissionResult(granted: false, permanentlyDenied: permanentlyDenied);
}

Future<bool> ensureStoragePermission() async {
  final res = await checkAndRequestStoragePermission();
  return res.granted;
}
