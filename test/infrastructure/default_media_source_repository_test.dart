import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/infrastructure/default_media_source_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late DefaultMediaSourceRepository repository;

  const musicDirectory = CustomDirectoryMediaSource(directory: '/music');
  const otherDirectory = CustomDirectoryMediaSource(directory: '/other-music');
  const mozartPack = InstalledPackMediaSource(packId: 'mozart');
  const bachPack = InstalledPackMediaSource(packId: 'bach');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    repository = DefaultMediaSourceRepository(prefs: prefs);
  });

  group('getActive', () {
    test('returns an empty list if no media source is configured', () async {
      expect(await repository.getActive(), isEmpty);
    });

    test('returns a custom directory', () async {
      await prefs.setString(
        'activeMediaSources',
        jsonEncode([
          {'type': 'customDirectory', 'value': '/music'},
        ]),
      );
      repository = DefaultMediaSourceRepository(prefs: prefs);

      expect(await repository.getActive(), [musicDirectory]);
    });

    test('returns an installed pack', () async {
      await prefs.setString(
        'activeMediaSources',
        jsonEncode([
          {'type': 'installedPack', 'value': 'mozart'},
        ]),
      );

      expect(await repository.getActive(), [mozartPack]);
    });

    test('returns multiple active sources', () async {
      await prefs.setString(
        'activeMediaSources',
        jsonEncode([
          {'type': 'customDirectory', 'value': '/music'},
          {'type': 'installedPack', 'value': 'mozart'},
          {'type': 'customDirectory', 'value': '/other-music'},
        ]),
      );

      expect(
        await repository.getActive(),
        [musicDirectory, mozartPack, otherDirectory],
      );
    });

    test('returns an empty list for malformed JSON', () async {
      await prefs.setString('activeMediaSources', '[not valid JSON');

      expect(await repository.getActive(), isEmpty);
    });

    test('ignores invalid entries and keeps valid entries', () async {
      await prefs.setString(
        'activeMediaSources',
        jsonEncode([
          {'type': 'customDirectory', 'value': '/music'},
          {'type': 'unknown', 'value': 'something'},
          {'type': 'installedPack'},
          'not an object',
          {'type': 'installedPack', 'value': 'mozart'},
          {'type': 'customDirectory', 'value': ''},
        ]),
      );

      expect(await repository.getActive(), [musicDirectory, mozartPack]);
    });

    test('returns an empty list if the JSON root is not a list', () async {
      await prefs.setString(
        'activeMediaSources',
        jsonEncode({'type': 'customDirectory', 'value': '/music'}),
      );

      expect(await repository.getActive(), isEmpty);
    });

    test('does not return duplicate sources from stored JSON', () async {
      await prefs.setString(
        'activeMediaSources',
        jsonEncode([
          {'type': 'customDirectory', 'value': '/music'},
          {'type': 'customDirectory', 'value': '/music'},
          {'type': 'installedPack', 'value': 'mozart'},
          {'type': 'installedPack', 'value': 'mozart'},
        ]),
      );

      expect(await repository.getActive(), [musicDirectory, mozartPack]);
    });

    test('does not migrate legacy preferences when the new key exists',
        () async {
      await prefs.setString('activeMediaSources', '[]');
      await prefs.setString('mediaSourceType', 'customDirectory');
      await prefs.setString('mediaSourceValue', '/old/music');

      expect(await repository.getActive(), isEmpty);
      expect(prefs.getString('mediaSourceType'), 'customDirectory');
    });
  });

  group('activate', () {
    test('stores a custom directory', () async {
      await repository.activate(musicDirectory);

      expect(
        jsonDecode(prefs.getString('activeMediaSources')!),
        [
          {'type': 'customDirectory', 'value': '/music'},
        ],
      );
      expect(await repository.getActive(), [musicDirectory]);
    });

    test('stores an installed pack', () async {
      await repository.activate(mozartPack);

      expect(
        jsonDecode(prefs.getString('activeMediaSources')!),
        [
          {'type': 'installedPack', 'value': 'mozart'},
        ],
      );
      expect(await repository.getActive(), [mozartPack]);
    });

    test('preserves previously active sources', () async {
      await repository.activate(musicDirectory);
      await repository.activate(mozartPack);

      expect(await repository.getActive(), [musicDirectory, mozartPack]);
    });

    test('does not add the same source twice', () async {
      await repository.activate(musicDirectory);
      await repository.activate(musicDirectory);

      expect(await repository.getActive(), [musicDirectory]);
    });

    test('distinguishes sources of different types with similar values',
        () async {
      await repository.activate(
        const CustomDirectoryMediaSource(directory: 'mozart'),
      );
      await repository.activate(mozartPack);

      expect(
        await repository.getActive(),
        [
          const CustomDirectoryMediaSource(directory: 'mozart'),
          mozartPack,
        ],
      );
    });

    test('can activate multiple custom directories', () async {
      await repository.activate(musicDirectory);
      await repository.activate(otherDirectory);

      expect(await repository.getActive(), [musicDirectory, otherDirectory]);
    });

    test('persists multiple sources across repository instances', () async {
      await repository.activate(musicDirectory);
      await repository.activate(mozartPack);

      final newRepository = DefaultMediaSourceRepository(prefs: prefs);

      expect(
        await newRepository.getActive(),
        [musicDirectory, mozartPack],
      );
    });
  });

  group('deactivate', () {
    test('deactivates only the specified source', () async {
      await repository.activate(musicDirectory);
      await repository.activate(mozartPack);

      await repository.deactivate(musicDirectory);

      expect(await repository.getActive(), [mozartPack]);
    });

    test('deactivates an installed pack without affecting directories',
        () async {
      await repository.activate(musicDirectory);
      await repository.activate(mozartPack);
      await repository.activate(bachPack);

      await repository.deactivate(mozartPack);

      expect(await repository.getActive(), [musicDirectory, bachPack]);
    });

    test('does nothing when deactivating an inactive source', () async {
      await repository.activate(musicDirectory);

      await repository.deactivate(mozartPack);

      expect(await repository.getActive(), [musicDirectory]);
    });

    test('does nothing when deactivating a source from an empty list',
        () async {
      await repository.deactivate(musicDirectory);

      expect(await repository.getActive(), isEmpty);
    });

    test('stores an empty list when the last source is deactivated', () async {
      await repository.activate(musicDirectory);

      await repository.deactivate(musicDirectory);

      expect(await repository.getActive(), isEmpty);
      expect(prefs.getString('activeMediaSources'), '[]');
    });
  });

  group('legacy preference migration', () {
    test('migrates the previous single-source preferences', () async {
      await prefs.setString('mediaSourceType', 'customDirectory');
      await prefs.setString('mediaSourceValue', '/music');

      expect(await repository.getActive(), [musicDirectory]);

      expect(
        jsonDecode(prefs.getString('activeMediaSources')!),
        [
          {'type': 'customDirectory', 'value': '/music'},
        ],
      );
      expect(prefs.getString('mediaSourceType'), isNull);
      expect(prefs.getString('mediaSourceValue'), isNull);
    });

    test('migrates an installed pack from the previous preferences',
        () async {
      await prefs.setString('mediaSourceType', 'installedPack');
      await prefs.setString('mediaSourceValue', 'mozart');

      expect(await repository.getActive(), [mozartPack]);
      expect(prefs.getString('mediaSourceType'), isNull);
      expect(prefs.getString('mediaSourceValue'), isNull);
    });

    test('migrates the legacy mediaRootPath preference', () async {
      await prefs.setString('mediaRootPath', '/old/music');

      expect(
        await repository.getActive(),
        [const CustomDirectoryMediaSource(directory: '/old/music')],
      );

      expect(
        jsonDecode(prefs.getString('activeMediaSources')!),
        [
          {'type': 'customDirectory', 'value': '/old/music'},
        ],
      );
      expect(prefs.getString('mediaRootPath'), isNull);
    });

    test('prefers valid previous single-source preferences over mediaRootPath',
        () async {
      await prefs.setString('mediaSourceType', 'installedPack');
      await prefs.setString('mediaSourceValue', 'mozart');
      await prefs.setString('mediaRootPath', '/old/music');

      expect(await repository.getActive(), [mozartPack]);
      expect(prefs.getString('mediaRootPath'), isNull);
    });

    test('falls back to mediaRootPath if previous source preferences are invalid',
        () async {
      await prefs.setString('mediaSourceType', 'unknown');
      await prefs.setString('mediaSourceValue', 'something');
      await prefs.setString('mediaRootPath', '/old/music');

      expect(
        await repository.getActive(),
        [const CustomDirectoryMediaSource(directory: '/old/music')],
      );
    });

    test('returns an empty list and removes legacy keys if no legacy source '
        'exists', () async {
      await prefs.setString('mediaSourceType', 'customDirectory');
      await prefs.setString('mediaRootPath', '');

      expect(await repository.getActive(), isEmpty);
      expect(prefs.getString('mediaSourceType'), isNull);
      expect(prefs.getString('mediaSourceValue'), isNull);
      expect(prefs.getString('mediaRootPath'), isNull);
    });

    test('does not migrate an empty legacy path', () async {
      await prefs.setString('mediaRootPath', '');

      expect(await repository.getActive(), isEmpty);
      expect(prefs.getString('activeMediaSources'), isNull);
      expect(prefs.getString('mediaRootPath'), isNull);
    });
  });
}
