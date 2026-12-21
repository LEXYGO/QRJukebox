import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

Future<bool> ensureStoragePermission() async {
  if (!Platform.isAndroid) return true;
  if (await Permission.audio.isGranted || await Permission.storage.isGranted) {
    return true;
  }
  final audioStatus = await Permission.audio.request();
  if (audioStatus.isGranted) return true;

  final storageStatus = await Permission.storage.request();
  return storageStatus.isGranted;
}
