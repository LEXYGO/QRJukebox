import 'package:flutter_test/flutter_test.dart';
import 'package:qr_jukebox/application/use_cases/activate_pack_use_case.dart';
import 'package:qr_jukebox/application/use_cases/process_scanned_url_use_case.dart';
import 'package:qr_jukebox/application/use_cases/resolve_track_use_case.dart';
import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/services/local_network_access.dart';
import 'package:qr_jukebox/services/track_finder.dart';

import '../../fakes/fake_installed_pack_repository.dart';
import '../../fakes/fake_local_network_access.dart';
import '../../fakes/fake_media_source_repository.dart';
import '../../fakes/fake_pack_install_service.dart';

void main() {
  late FakeInstalledPackRepository packs;
  late FakePackInstallService installer;
  late FakeLocalNetworkAccess network;
  late ProcessScannedUrlUseCase useCase;
  late List<bool> installingStates;

  const url = 'qrjukebox://pack?url=http%3A%2F%2F192.168.1.10%2Ftestpack.qrj'
      '&checksum=abc&pw=secret';

  final pack = InstalledPack(
    id: 'testpack',
    name: 'testpack',
    directory: '/packs/testpack',
    sourceUrl: Uri.parse('http://192.168.1.10/testpack.qrj'),
  );

  setUp(() {
    packs = FakeInstalledPackRepository();
    installer = FakePackInstallService()..installResult = pack;
    network = FakeLocalNetworkAccess();
    installingStates = [];
    final sources = FakeMediaSourceRepository();

    useCase = ProcessScannedUrlUseCase(
      resolveTrackUseCase: ResolveTrackUseCase(
        mediaSourceRepository: sources,
        installedPackRepository: packs,
        trackFileFinder: findTrackFile,
      ),
      activatePackUseCase: ActivatePackUseCase(
        installedPackRepository: packs,
        packInstallService: installer,
        mediaSourceRepository: sources,
      ),
      installedPackRepository: packs,
      localNetworkAccess: network,
    );
  });

  Future<ScanOutcome> scan() => useCase.execute(
    url,
    onPackInstallationChanged: installingStates.add,
  );

  test('installs the pack if access is ok', () async {
    final outcome = await scan();

    expect(outcome, isA<PackActivated>());
    expect(installer.installCalls, 1);
    expect(installingStates, [true, false]);
  });

  for (final (result, permanently) in [
    (LocalNetworkResult.denied, false),
    (LocalNetworkResult.permanentlyDenied, true),
  ]) {
    test('does not download if access is ${result.name}', () async {
      network.result = result;

      final outcome = await scan();

      expect(
        outcome,
        isA<LocalNetworkPermissionDenied>().having(
              (o) => o.permanentlyDenied,
          'permanentlyDenied',
          permanently,
        ),
      );
      expect(installer.installCalls, 0);
      expect(installingStates, isEmpty);
    });
  }

  test('does not ask if the pack is already installed', () async {
    packs.packs.add(pack);

    final outcome = await scan();

    expect(outcome, isA<PackActivated>());
    expect(network.calls, 0);
    expect(installer.installCalls, 0);
  });
}