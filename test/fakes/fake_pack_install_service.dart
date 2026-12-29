import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/services/pack_install_service.dart';

class FakePackInstallService implements PackInstallService {
  int installCalls = 0;
  Uri? lastUrl;
  String? lastExpectedChecksum;
  String? lastPassword;

  InstalledPack? installResult;
  Object? installError;

  @override
  Future<InstalledPack> install({
    required Uri url,
    required String expectedChecksum,
    required String password,
    InstallProgressCallback? onProgress,
  }) async {
    installCalls++;
    lastUrl = url;
    lastExpectedChecksum = expectedChecksum;
    lastPassword = password;

    if (installError != null) throw installError!;

    return installResult!;
  }
}
