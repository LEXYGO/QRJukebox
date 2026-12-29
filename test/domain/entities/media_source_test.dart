import 'package:flutter_test/flutter_test.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';

void main() {
  test('two custom directory sources with same directory are equal', () {
    final source1 = CustomDirectoryMediaSource(directory: '/music');
    final source2 = CustomDirectoryMediaSource(directory: '/music');

    expect(source1, equals(source2));
    expect(source1.hashCode, equals(source2.hashCode));
  });

  test('different media source types are not equal', () {
    final directory = CustomDirectoryMediaSource(directory: '/music');
    final pack = InstalledPackMediaSource(packId: '/music');

    expect(directory, isNot(equals(pack)));
  });
}
