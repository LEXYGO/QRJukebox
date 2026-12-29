import 'package:qr_jukebox/domain/entities/installed_pack.dart';

typedef InstallProgressCallback = void Function(String statusMessage);

abstract interface class PackInstallService {
  Future<InstalledPack> install({
    required Uri url,
    required String expectedChecksum,
    required String password,
    InstallProgressCallback? onProgress,
  });
}
