import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qr_jukebox/application/use_cases/resolve_track_use_case.dart';
import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/utils/url_parser.dart';

import '../../fakes/fake_installed_pack_repository.dart';
import '../../fakes/fake_media_source_repository.dart';

void main() {
  late Directory tempDirectory;
  late FakeInstalledPackRepository installedPackRepository;
  late FakeMediaSourceRepository mediaSourceRepository;
  late ResolveTrackUseCase useCase;

  late int finderCalls;
  File? finderResult;

  const trackUrl = 'example.com/de/aaaa0015/00015';
  const trackKey = 'example.com/de/aaaa0015/00015';
  const directorySource = CustomDirectoryMediaSource(directory: '/music');

  ParsedTrackUrl parsedTrack() => (parseUrl(trackUrl) as ParsedTrack).data;

  Future<InstalledPack> createPack({
    required String id,
    required String name,
    Map<String, String> tracks = const {trackKey: 'audio/00015.mp3'},
  }) async {
    final directory = Directory(p.join(tempDirectory.path, 'packs', id));

    for (final relativePath in tracks.values) {
      await File(p.join(directory.path, relativePath)).create(recursive: true);
    }

    final pack = InstalledPack(
      id: id,
      name: name,
      directory: directory.path,
      sourceUrl: Uri.parse('https://example.com/$id.qrj'),
      tracks: tracks,
    );

    installedPackRepository.packs.add(pack);
    return pack;
  }

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'resolve-track-use-case-test-',
    );

    installedPackRepository = FakeInstalledPackRepository();
    mediaSourceRepository = FakeMediaSourceRepository();

    finderCalls = 0;
    finderResult = File(
      p.join(
        tempDirectory.path,
        'music/example.com/de_folder-game/00015_Song.mp3',
      ),
    );

    useCase = ResolveTrackUseCase(
      mediaSourceRepository: mediaSourceRepository,
      installedPackRepository: installedPackRepository,
      trackFileFinder: ({
        required String mediaRoot,
        required String host,
        required List<String> folders,
        required String trackId,
      }) async {
        finderCalls++;
        return finderResult;
      },
    );
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('prefers the pack even if the directory was activated first', () async {
    final pack = await createPack(id: 'mozart', name: 'Mozart Edition');

    mediaSourceRepository.activeSources.addAll([
      directorySource,
      InstalledPackMediaSource(packId: pack.id),
    ]);

    final result = await useCase.execute(parsedTrack());

    expect(result, isNotNull);
    expect(result!.gameName, 'Mozart Edition');
    expect(
      result.file.path,
      p.join(pack.directory, 'audio/00015.mp3'),
    );
  });

  test('does not scan custom directories when a pack contains the track',
          () async {
        final pack = await createPack(id: 'mozart', name: 'Mozart Edition');

        mediaSourceRepository.activeSources.addAll([
          directorySource,
          InstalledPackMediaSource(packId: pack.id),
        ]);

        await useCase.execute(parsedTrack());

        expect(finderCalls, 0);
      });

  test('returns packCoverFile when resolved track comes from a pack with packcover',
          () async {
        final packDir = Directory(p.join(tempDirectory.path, 'packs', 'mozart_cover'));
        await File(p.join(packDir.path, 'audio/00015.mp3')).create(recursive: true);
        await File(p.join(packDir.path, 'packcover.png')).create(recursive: true);

        final pack = InstalledPack(
          id: 'mozart_cover',
          name: 'Mozart Edition',
          directory: packDir.path,
          sourceUrl: Uri.parse('https://example.com/mozart_cover.qrj'),
          packCoverPath: 'packcover.png',
          tracks: {trackKey: 'audio/00015.mp3'},
        );
        installedPackRepository.packs.add(pack);

        mediaSourceRepository.activeSources.add(
          InstalledPackMediaSource(packId: pack.id),
        );

        final result = await useCase.execute(parsedTrack());

        expect(result, isNotNull);
        expect(result!.packCoverFile, isNotNull);
        expect(result.packCoverFile!.path, p.join(packDir.path, 'packcover.png'));
      });

  test('falls back to the directory if no active pack has the track',
          () async {
        final pack = await createPack(
          id: 'mozart',
          name: 'Mozart Edition',
          tracks: {'example.com/de/aaaa0015/00099': 'audio/00099.mp3'},
        );

        mediaSourceRepository.activeSources.addAll([
          directorySource,
          InstalledPackMediaSource(packId: pack.id),
        ]);

        final result = await useCase.execute(parsedTrack());

        expect(result, isNotNull);
        expect(result!.file.path, finderResult!.path);
        expect(result.gameName, 'folder-game');
        expect(finderCalls, 1);
      });

  test('ignores installed packs that are not active', () async {
    await createPack(id: 'mozart', name: 'Mozart Edition');

    mediaSourceRepository.activeSources.add(directorySource);

    final result = await useCase.execute(parsedTrack());

    expect(result, isNotNull);
    expect(result!.file.path, finderResult!.path);
    expect(result.gameName, 'folder-game');
  });

  test('keeps the activation order between multiple packs', () async {
    final first = await createPack(id: 'first', name: 'First Pack');
    final second = await createPack(id: 'second', name: 'Second Pack');

    mediaSourceRepository.activeSources.addAll([
      InstalledPackMediaSource(packId: first.id),
      InstalledPackMediaSource(packId: second.id),
    ]);

    final result = await useCase.execute(parsedTrack());

    expect(result!.gameName, 'First Pack');
  });

  test('returns null if neither packs nor directories contain the track',
          () async {
        finderResult = null;

        mediaSourceRepository.activeSources.add(directorySource);

        expect(await useCase.execute(parsedTrack()), isNull);
      });
}