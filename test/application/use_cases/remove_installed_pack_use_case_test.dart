import 'package:flutter_test/flutter_test.dart';

import 'package:qr_jukebox/application/use_cases/remove_installed_pack_use_case.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';

import '../../fakes/fake_installed_pack_repository.dart';
import '../../fakes/fake_media_source_repository.dart';

void main() {
  late FakeInstalledPackRepository installedPackRepository;
  late FakeMediaSourceRepository mediaSourceRepository;
  late RemoveInstalledPackUseCase useCase;

  const testPackId = 'testpack';
  const otherPackId = 'mozart';
  const directory = '/home/user/Music';

  setUp(() {
    installedPackRepository = FakeInstalledPackRepository();
    mediaSourceRepository = FakeMediaSourceRepository();

    useCase = RemoveInstalledPackUseCase(
      installedPackRepository: installedPackRepository,
      mediaSourceRepository: mediaSourceRepository,
    );
  });

  test('deactivates the pack and removes it', () async {
    final source = const InstalledPackMediaSource(
      packId: testPackId,
    );

    mediaSourceRepository.activeSources.add(source);

    await useCase.execute(testPackId);

    expect(mediaSourceRepository.deactivateCalls, 1);
    expect(mediaSourceRepository.activeSources, isEmpty);
    expect(await installedPackRepository.getById(testPackId), isNull);
  });

  test('preserves other active sources when removing a pack', () async {
    const directorySource = CustomDirectoryMediaSource(
      directory: directory,
    );

    mediaSourceRepository.activeSources.addAll([
      const InstalledPackMediaSource(packId: testPackId),
      directorySource,
    ]);

    await useCase.execute(testPackId);

    expect(mediaSourceRepository.deactivateCalls, 1);
    expect(
      mediaSourceRepository.activeSources,
      equals([directorySource]),
    );
    expect(await installedPackRepository.getById(testPackId), isNull);
  });

  test('does not deactivate a different active pack', () async {
    const otherPack = InstalledPackMediaSource(
      packId: otherPackId,
    );

    mediaSourceRepository.activeSources.add(otherPack);

    await useCase.execute(testPackId);

    expect(mediaSourceRepository.deactivateCalls, 0);
    expect(
      mediaSourceRepository.activeSources,
      equals([otherPack]),
    );
    expect(await installedPackRepository.getById(testPackId), isNull);
  });

  test('preserves an active directory when removing a pack', () async {
    const directorySource = CustomDirectoryMediaSource(
      directory: directory,
    );

    mediaSourceRepository.activeSources.add(directorySource);

    await useCase.execute(testPackId);

    expect(mediaSourceRepository.deactivateCalls, 0);
    expect(
      mediaSourceRepository.activeSources,
      equals([directorySource]),
    );
    expect(await installedPackRepository.getById(testPackId), isNull);
  });

  test('removes an unknown pack without deactivating any source', () async {
    const directorySource = CustomDirectoryMediaSource(
      directory: directory,
    );

    mediaSourceRepository.activeSources.add(directorySource);

    await useCase.execute(testPackId);

    expect(mediaSourceRepository.deactivateCalls, 0);
    expect(
      mediaSourceRepository.activeSources,
      equals([directorySource]),
    );
    expect(await installedPackRepository.getById(testPackId), isNull);
  });
}
