import 'dart:convert';

import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DefaultMediaSourceRepository implements MediaSourceRepository {
  static const _activeSourcesKey = 'activeMediaSources';

  // Preferences used by previous versions.
  static const _typeKey = 'mediaSourceType';
  static const _valueKey = 'mediaSourceValue';
  static const _legacyPathKey = 'mediaRootPath';

  final SharedPreferences prefs;

  DefaultMediaSourceRepository({
    required this.prefs,
  });

  @override
  Future<List<MediaSource>> getActive() async {
    if (prefs.containsKey(_activeSourcesKey)) {
      return _decodeSources(prefs.getString(_activeSourcesKey));
    }

    return _migrateLegacyPreferences();
  }

  @override
  Future<void> activate(MediaSource source) async {
    final activeSources = await getActive();

    if (activeSources.contains(source)) {
      return;
    }

    await _saveSources([...activeSources, source]);
  }

  @override
  Future<void> deactivate(MediaSource source) async {
    final activeSources = await getActive();
    final remainingSources = [...activeSources]..remove(source);

    if (remainingSources.length == activeSources.length) {
      return;
    }

    await _saveSources(remainingSources);
  }

  List<MediaSource> _decodeSources(String? encodedSources) {
    if (encodedSources == null || encodedSources.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(encodedSources);
      if (decoded is! List) {
        return [];
      }

      final sources = <MediaSource>[];

      for (final entry in decoded) {
        final source = _decodeSource(entry);
        if (source == null || sources.contains(source)) {
          continue;
        }

        sources.add(source);
      }

      return sources;
    } on FormatException {
      // A malformed preference must not prevent other app functionality.
      return [];
    }
  }

  MediaSource? _decodeSource(Object? entry) {
    if (entry is! Map) {
      return null;
    }

    final type = entry['type'];
    final value = entry['value'];

    if (type is! String || value is! String || value.isEmpty) {
      return null;
    }

    return switch (type) {
      'customDirectory' => CustomDirectoryMediaSource(directory: value),
      'installedPack' => InstalledPackMediaSource(packId: value),
      _ => null,
    };
  }

  Future<void> _saveSources(List<MediaSource> sources) async {
    final encodedSources = sources.map(_encodeSource).toList();
    await prefs.setString(_activeSourcesKey, jsonEncode(encodedSources));
  }

  Map<String, String> _encodeSource(MediaSource source) {
    return switch (source) {
      CustomDirectoryMediaSource(:final directory) => {
          'type': 'customDirectory',
          'value': directory,
        },
      InstalledPackMediaSource(:final packId) => {
          'type': 'installedPack',
          'value': packId,
        },
    };
  }

  Future<List<MediaSource>> _migrateLegacyPreferences() async {
    final migratedSources = <MediaSource>[];

    // Prefer the newer single-source representation if it is valid.
    final type = prefs.getString(_typeKey);
    final value = prefs.getString(_valueKey);

    if (type != null && value != null && value.isNotEmpty) {
      final source = _decodeSource({
        'type': type,
        'value': value,
      });

      if (source != null) {
        migratedSources.add(source);
      }
    }

    // Fall back to the original mediaRootPath preference when there is no
    // valid source in the intermediate representation.
    if (migratedSources.isEmpty) {
      final legacyPath = prefs.getString(_legacyPathKey);
      if (legacyPath != null && legacyPath.isNotEmpty) {
        migratedSources.add(
          CustomDirectoryMediaSource(directory: legacyPath),
        );
      }
    }

    if (migratedSources.isNotEmpty) {
      await _saveSources(migratedSources);
    }

    await prefs.remove(_typeKey);
    await prefs.remove(_valueKey);
    await prefs.remove(_legacyPathKey);

    return migratedSources;
  }
}
