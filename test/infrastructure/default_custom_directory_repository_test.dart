import 'package:flutter_test/flutter_test.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/infrastructure/default_custom_directory_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late DefaultCustomDirectoryRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();

    repository = DefaultCustomDirectoryRepository(
      prefs: prefs,
    );
  });

  group('getAll', () {
    test('returns an empty list when no directories are stored', () async {
      final result = await repository.getAll();

      expect(result, isEmpty);
    });

    test('returns stored directories as media sources', () async {
      await prefs.setStringList('customDirectories', [
        '/home/user/Music',
        '/home/user/Audiobooks',
      ]);

      final result = await repository.getAll();

      expect(result, hasLength(2));
      expect(result[0].directory, '/home/user/Music');
      expect(result[1].directory, '/home/user/Audiobooks');
    });
  });

  group('add', () {
    test('stores a directory', () async {
      await repository.add(
        const CustomDirectoryMediaSource(
          directory: '/home/user/Music',
        ),
      );

      expect(
        prefs.getStringList('customDirectories'),
        ['/home/user/Music'],
      );
    });

    test('does not add a directory twice', () async {
      const source = CustomDirectoryMediaSource(
        directory: '/home/user/Music',
      );

      await repository.add(source);
      await repository.add(source);

      expect(
        prefs.getStringList('customDirectories'),
        ['/home/user/Music'],
      );
    });

    test('preserves existing directories', () async {
      await repository.add(
        const CustomDirectoryMediaSource(
          directory: '/home/user/Music',
        ),
      );

      await repository.add(
        const CustomDirectoryMediaSource(
          directory: '/home/user/Audiobooks',
        ),
      );

      expect(
        prefs.getStringList('customDirectories'),
        [
          '/home/user/Music',
          '/home/user/Audiobooks',
        ],
      );
    });
  });

  group('remove', () {
    test('removes a directory', () async {
      await prefs.setStringList('customDirectories', [
        '/home/user/Music',
        '/home/user/Audiobooks',
      ]);

      await repository.remove('/home/user/Music');

      expect(
        prefs.getStringList('customDirectories'),
        ['/home/user/Audiobooks'],
      );
    });

    test('does nothing when directory does not exist', () async {
      await prefs.setStringList('customDirectories', [
        '/home/user/Music',
      ]);

      await repository.remove('/home/user/Audiobooks');

      expect(
        prefs.getStringList('customDirectories'),
        ['/home/user/Music'],
      );
    });
  });

  group('migration', () {
    test('migrates legacy mediaRootPath', () async {
      await prefs.setString('mediaRootPath', '/home/user/Music');

      final result = await repository.getAll();

      expect(result, hasLength(1));
      expect(result[0].directory, '/home/user/Music');
    });

    test('does not migrate legacy path twice', () async {
      await prefs.setString('mediaRootPath', '/home/user/Music');

      await repository.getAll();
      await repository.remove('/home/user/Music');

      final result = await repository.getAll();

      expect(result, isEmpty);
    });

    test('does not duplicate an already stored legacy path', () async {
      await prefs.setString('mediaRootPath', '/home/user/Music');
      await prefs.setStringList('customDirectories', [
        '/home/user/Music',
      ]);

      final result = await repository.getAll();

      expect(result, hasLength(1));
    });

    test('does not migrate an empty legacy path', () async {
      await prefs.setString('mediaRootPath', '');

      final result = await repository.getAll();

      expect(result, isEmpty);
    });
  });
}
