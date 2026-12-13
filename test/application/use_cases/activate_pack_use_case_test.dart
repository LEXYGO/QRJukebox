import 'package:flutter_test/flutter_test.dart';
import 'package:qr_jukebox/application/use_cases/activate_pack_use_case.dart';
import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';

import '../../fakes/fake_installed_pack_repository.dart';
import '../../fakes/fake_media_source_repository.dart';
import '../../fakes/fake_pack_install_service.dart';

void main() {
  late FakeInstalledPackRepository installedPackRepository;
  late FakePackInstallService packInstallService;
  late FakeMediaSourceRepository mediaSourceRepository;
  late ActivatePackUseCase useCase;

  final installedPack = InstalledPack(
    id: 'testpack',
    name: 'testpack',
    directory: '/packs/testpack',
    sourceUrl: Uri.parse('https://example.com/testpack.qrj'),
  );

  final parsedPack = (
    id: 'testpack',
    url: Uri.parse('https://example.com/testpack.qrj'),
    expectedChecksum: 'testChecksum',
    password: 'testPassword',
  );

  setUp(() {
    installedPackRepository = FakeInstalledPackRepository();
    packInstallService = FakePackInstallService();
    mediaSourceRepository = FakeMediaSourceRepository();

    useCase = ActivatePackUseCase(
      installedPackRepository: installedPackRepository,
      packInstallService: packInstallService,
      mediaSourceRepository: mediaSourceRepository,
    );
  });

  test('activates an already installed pack without downloading it', () async {
    installedPackRepository.packs.add(installedPack);

    final result = await useCase.execute(parsedPack);

    expect(result, installedPack);
    expect(packInstallService.installCalls, 0);
    expect(
      mediaSourceRepository.activeSources,
      contains(
        isA<InstalledPackMediaSource>().having(
          (source) => source.packId,
          'packId',
          'testpack',
        ),
      ),
    );
  });

  test('installs and activates a pack that is not yet installed', () async {
    packInstallService.installResult = installedPack;

    final result = await useCase.execute(parsedPack);

    expect(result, installedPack);
    expect(packInstallService.installCalls, 1);
    expect(packInstallService.lastUrl, parsedPack.url);
    expect(
      packInstallService.lastExpectedChecksum,
      parsedPack.expectedChecksum,
    );
    expect(packInstallService.lastPassword, parsedPack.password);

    expect(
      mediaSourceRepository.activeSources,
      contains(
        isA<InstalledPackMediaSource>().having(
          (source) => source.packId,
          'packId',
          'testpack',
        ),
      ),
    );
  });

  test('does not activate a pack if installation fails', () async {
    final error = Exception('Download failed');
    packInstallService.installError = error;

    await expectLater(
      useCase.execute(parsedPack),
      throwsA(same(error)),
    );

    expect(mediaSourceRepository.activeSources, isEmpty);
  });
}
