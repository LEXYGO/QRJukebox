import 'dart:io';

import 'package:path/path.dart' as p;

class InstalledPack {
  final String id;
  final String name;
  final String directory;
  final Uri sourceUrl;
  final String? packCoverPath;
  final Map<String, String> tracks;

  const InstalledPack({
    required this.id,
    required this.name,
    required this.directory,
    required this.sourceUrl,
    this.packCoverPath,
    this.tracks = const {},
  });

  File? get packCoverFile =>
      packCoverPath != null ? File(p.join(directory, packCoverPath!)) : null;
}
