import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/custom_directory_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DefaultCustomDirectoryRepository implements CustomDirectoryRepository {
  static const _directoriesKey = 'customDirectories';
  static const _legacyPathKey = 'mediaRootPath';
  static const _migrationKey = 'customDirectoriesMigrated';

  final SharedPreferences prefs;

  DefaultCustomDirectoryRepository({
    required this.prefs,
  });

  @override
  Future<List<CustomDirectoryMediaSource>> getAll() async {
    await _migrateLegacyPath();

    return (prefs.getStringList(_directoriesKey) ?? [])
        .map(
          (directory) => CustomDirectoryMediaSource(
            directory: directory,
          ),
        )
        .toList();
  }

  @override
  Future<void> add(CustomDirectoryMediaSource source) async {
    final directories = prefs.getStringList(_directoriesKey) ?? [];

    if (directories.contains(source.directory)) {
      return;
    }

    directories.add(source.directory);
    await prefs.setStringList(_directoriesKey, directories);
  }

  @override
  Future<void> remove(String directory) async {
    final directories = prefs.getStringList(_directoriesKey) ?? [];

    directories.remove(directory);
    await prefs.setStringList(_directoriesKey, directories);
  }

  Future<void> _migrateLegacyPath() async {
    if (prefs.getBool(_migrationKey) ?? false) {
      return;
    }

    final legacyPath = prefs.getString(_legacyPathKey);

    if (legacyPath != null && legacyPath.isNotEmpty) {
      final directories = prefs.getStringList(_directoriesKey) ?? [];

      if (!directories.contains(legacyPath)) {
        directories.add(legacyPath);
        await prefs.setStringList(_directoriesKey, directories);
      }
    }

    await prefs.setBool(_migrationKey, true);
  }
}
