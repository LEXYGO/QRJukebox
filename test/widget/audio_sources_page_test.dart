import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_jukebox/application/use_cases/activate_media_source_use_case.dart';
import 'package:qr_jukebox/application/use_cases/add_custom_directory_use_case.dart';
import 'package:qr_jukebox/application/use_cases/deactivate_media_source_use_case.dart';
import 'package:qr_jukebox/application/use_cases/load_audio_sources_use_case.dart';
import 'package:qr_jukebox/application/use_cases/remove_custom_directory_use_case.dart';
import 'package:qr_jukebox/application/use_cases/remove_installed_pack_use_case.dart';
import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/screens/audio_sources_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late _FakeLoadAudioSourcesUseCase loadAudioSources;
  late _FakeAddCustomDirectoryUseCase addDirectory;
  late _FakeActivateMediaSourceUseCase activateMediaSource;
  late _FakeDeactivateMediaSourceUseCase deactivateMediaSource;
  late _FakeRemoveCustomDirectoryUseCase removeDirectory;
  late _FakeRemoveInstalledPackUseCase removePack;
  late int pickerCalls;
  late int scanCalls;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();

    loadAudioSources = _FakeLoadAudioSourcesUseCase();
    addDirectory = _FakeAddCustomDirectoryUseCase();
    activateMediaSource = _FakeActivateMediaSourceUseCase();
    deactivateMediaSource = _FakeDeactivateMediaSourceUseCase();
    removeDirectory = _FakeRemoveCustomDirectoryUseCase();
    removePack = _FakeRemoveInstalledPackUseCase();
    pickerCalls = 0;
    scanCalls = 0;
  });

  Widget createPage({
    Future<String?> Function()? pickDirectory,
  }) {
    return MaterialApp(
      home: AudioSourcesPage(
        prefs: prefs,
        loadAudioSources: loadAudioSources,
        activateMediaSource: activateMediaSource,
        deactivateMediaSource: deactivateMediaSource,
        addCustomDirectory: addDirectory,
        removeCustomDirectory: removeDirectory,
        removeInstalledPack: removePack,
        scanAudiopack: (_) async => 'test-url',
        onAudiopackScanned: (url, onInstallationChanged, {onProgress}) async {
          scanCalls++;
          onInstallationChanged(true);
          onInstallationChanged(false);
        },
        pickDirectory: pickDirectory ?? () async {
          pickerCalls++;
          return '/music';
        },
      ),
    );
}

  testWidgets('shows installed packs and custom directories', (tester) async {
    loadAudioSources.sources = AudioSources(
      installedPacks: [
        _pack(id: 'mozart', name: 'Mozart'),
      ],
      customDirectories: [
        const CustomDirectoryMediaSource(directory: '/home/user/music'),
      ],
      activeSources: [],
    );

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    expect(find.text('Installed Packs'), findsOneWidget);
    expect(find.text('Mozart'), findsOneWidget);
    expect(find.text('mozart'), findsOneWidget);

    expect(find.text('Custom Directories'), findsOneWidget);
    expect(find.text('music'), findsOneWidget);
    expect(find.text('/home/user/music'), findsOneWidget);
  });

  testWidgets('activates audio source and reloads list', (tester) async {
    final pack = _pack(id: 'mozart', name: 'Mozart');

    loadAudioSources.sources = AudioSources(
      installedPacks: [pack],
      customDirectories: [],
      activeSources: [],
    );

    activateMediaSource.activeSources =
        loadAudioSources.sources.activeSources;

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    // Vorher ist der Pack inaktiv.
    expect(find.byTooltip('Activate pack'), findsOneWidget);

    await tester.tap(find.byTooltip('Activate pack'));
    await tester.pumpAndSettle();

    expect(
      activateMediaSource.activatedSources,
      contains(
        isA<InstalledPackMediaSource>().having(
          (source) => source.packId,
          'packId',
          'mozart',
        ),
      ),
    );

    expect(loadAudioSources.calls, 2);

    // Nach dem Neuladen ist der Pack aktiv.
    expect(find.byTooltip('Deactivate pack'), findsOneWidget);
    expect(find.byTooltip('Activate pack'), findsNothing);
  });

  testWidgets('deactivates an active pack and reloads list', (tester) async {
    loadAudioSources.sources = AudioSources(
      installedPacks: [
        _pack(id: 'mozart', name: 'Mozart'),
      ],
      customDirectories: [],
      activeSources: [
        InstalledPackMediaSource(packId: 'mozart'),
      ],
    );

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Deactivate pack'));
    await tester.pumpAndSettle();

    expect(
      deactivateMediaSource.deactivatedSources,
      contains(
        isA<InstalledPackMediaSource>().having(
          (source) => source.packId,
          'packId',
          'mozart',
        ),
      ),
    );

    expect(loadAudioSources.calls, 2);
  });

  testWidgets('activates custom directory and reloads list', (tester) async {
    const directory = CustomDirectoryMediaSource(
      directory: '/home/user/music',
    );

    loadAudioSources.sources = AudioSources(
      installedPacks: [],
      customDirectories: [directory],
      activeSources: [],
    );

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    expect(find.byTooltip('Activate directory'), findsOneWidget);

    await tester.tap(find.byTooltip('Activate directory'));
    await tester.pumpAndSettle();

    expect(
      activateMediaSource.activatedSources,
      contains(directory),
    );

    expect(loadAudioSources.calls, 2);
  });

  testWidgets('deactivates an active directory and reloads list',
      (tester) async {
    loadAudioSources.sources = AudioSources(
      installedPacks: [],
      customDirectories: [
        const CustomDirectoryMediaSource(directory: '/home/user/music'),
      ],
      activeSources: [
        const CustomDirectoryMediaSource(directory: '/home/user/music'),
      ],
    );

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Deactivate directory'));
    await tester.pumpAndSettle();

    expect(
      deactivateMediaSource.deactivatedSources,
      contains(
        isA<CustomDirectoryMediaSource>().having(
          (source) => source.directory,
          'directory',
          '/home/user/music',
        ),
      ),
    );

    expect(loadAudioSources.calls, 2);
  });

  testWidgets('shows folder structure before picking directory',
      (tester) async {
    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Directory'));
    await tester.pumpAndSettle();

    expect(find.text('Expected folder structure'), findsOneWidget);
    expect(find.text("Don't show this again"), findsOneWidget);
    expect(pickerCalls, 0);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(pickerCalls, 1);
    expect(addDirectory.addedDirectories, ['/music']);

    expect(
      activateMediaSource.activatedSources,
      contains(
        const CustomDirectoryMediaSource(directory: '/music'),
      ),
    );
    expect(loadAudioSources.calls, 2);
  });

  testWidgets('shows multiple active sources independently', (tester) async {
    loadAudioSources.sources = AudioSources(
      installedPacks: [
        _pack(id: 'mozart', name: 'Mozart'),
      ],
      customDirectories: [
        const CustomDirectoryMediaSource(directory: '/home/user/music'),
      ],
      activeSources: [
        InstalledPackMediaSource(packId: 'mozart'),
        const CustomDirectoryMediaSource(directory: '/home/user/music'),
      ],
    );

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    expect(find.byTooltip('Deactivate pack'), findsOneWidget);
    expect(find.byTooltip('Deactivate directory'), findsOneWidget);

    expect(find.byTooltip('Activate pack'), findsNothing);
    expect(find.byTooltip('Activate directory'), findsNothing);
  });

  testWidgets('shows active and inactive packs independently', (tester) async {
    loadAudioSources.sources = AudioSources(
      installedPacks: [
        _pack(id: 'mozart', name: 'Mozart'),
        _pack(id: 'beethoven', name: 'Beethoven'),
      ],
      customDirectories: [],
      activeSources: [
        InstalledPackMediaSource(packId: 'mozart'),
      ],
    );

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    // Mozart is active, Beethoven is not.
    expect(find.byTooltip('Deactivate pack'), findsOneWidget);
    expect(find.byTooltip('Activate pack'), findsOneWidget);
  });

  testWidgets("Don't show again suppresses the dialog", (tester) async {
    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Directory'));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Don't show this again"));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(prefs.getBool('showFolderStructure'), false);
    expect(pickerCalls, 1);

    await tester.tap(find.text('Add Directory'));
    await tester.pumpAndSettle();

    expect(find.text('Expected folder structure'), findsNothing);
    expect(pickerCalls, 2);
  });

  testWidgets('canceling folder structure does not open picker',
      (tester) async {
    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Directory'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(pickerCalls, 0);
    expect(addDirectory.addedDirectories, isEmpty);
  });

  testWidgets('canceling directory picker does not add directory',
      (tester) async {
    await prefs.setBool('showFolderStructure', false);

    await tester.pumpWidget(
      createPage(pickDirectory: () async => null),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Directory'));
    await tester.pumpAndSettle();

    expect(addDirectory.addedDirectories, isEmpty);
    expect(loadAudioSources.calls, 1);
  });

  testWidgets('scans audiopack and reloads list', (tester) async {
    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scan Audiopack Code'));
    await tester.pumpAndSettle();

    expect(scanCalls, 1);
    expect(loadAudioSources.calls, 2);
  });

  testWidgets('removing pack requires confirmation', (tester) async {
    loadAudioSources.sources = AudioSources(
      installedPacks: [
        _pack(id: 'mozart', name: 'Mozart'),
      ],
      customDirectories: [],
      activeSources: [],
    );

    await tester.pumpWidget(createPage());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Remove pack'));
    await tester.pumpAndSettle();

    expect(find.text('Remove audio pack?'), findsOneWidget);
    expect(removePack.removedPackIds, isEmpty);

    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();

    expect(removePack.removedPackIds, isEmpty);

    await tester.tap(find.byTooltip('Remove pack'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();

    expect(removePack.removedPackIds, ['mozart']);
    expect(loadAudioSources.calls, 2);
  });
}

InstalledPack _pack({
  required String id,
  required String name,
}) {
  return InstalledPack(
    id: id,
    name: name,
    directory: '/packs/$id',
    sourceUrl: Uri.parse('https://example.com/$id.qrj'),
  );
}

class _FakeLoadAudioSourcesUseCase implements LoadAudioSourcesUseCase {
  int calls = 0;

  AudioSources sources = AudioSources(
    installedPacks: [],
    customDirectories: [],
    activeSources: [],
  );

  @override
  Future<AudioSources> execute() async {
    calls++;
    return sources;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeActivateMediaSourceUseCase
    implements ActivateMediaSourceUseCase {
  final List<MediaSource> activatedSources = [];

  List<MediaSource>? activeSources;

  @override
  Future<void> execute(MediaSource source) async {
    activatedSources.add(source);

    if (activeSources != null && !activeSources!.contains(source)) {
      activeSources!.add(source);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDeactivateMediaSourceUseCase
    implements DeactivateMediaSourceUseCase {
  final List<MediaSource> deactivatedSources = [];

  @override
  Future<void> execute(MediaSource source) async {
    deactivatedSources.add(source);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAddCustomDirectoryUseCase implements AddCustomDirectoryUseCase {
  final List<String> addedDirectories = [];

  @override
  Future<void> execute(String directory) async {
    addedDirectories.add(directory);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRemoveCustomDirectoryUseCase
    implements RemoveCustomDirectoryUseCase {
  final List<String> removedDirectories = [];

  @override
  Future<void> execute(String directory) async {
    removedDirectories.add(directory);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRemoveInstalledPackUseCase implements RemoveInstalledPackUseCase {
  final List<String> removedPackIds = [];

  @override
  Future<void> execute(String packId) async {
    removedPackIds.add(packId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
