import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_jukebox/application/use_cases/activate_media_source_use_case.dart';
import 'package:qr_jukebox/application/use_cases/activate_pack_use_case.dart';
import 'package:qr_jukebox/application/use_cases/add_custom_directory_use_case.dart';
import 'package:qr_jukebox/application/use_cases/deactivate_media_source_use_case.dart';
import 'package:qr_jukebox/application/use_cases/load_audio_sources_use_case.dart';
import 'package:qr_jukebox/application/use_cases/process_scanned_url_use_case.dart';
import 'package:qr_jukebox/application/use_cases/remove_custom_directory_use_case.dart';
import 'package:qr_jukebox/application/use_cases/remove_installed_pack_use_case.dart';
import 'package:qr_jukebox/application/use_cases/resolve_track_use_case.dart';
import 'package:qr_jukebox/domain/repositories/custom_directory_repository.dart';
import 'package:qr_jukebox/domain/repositories/installed_pack_repository.dart';
import 'package:qr_jukebox/domain/repositories/media_source_repository.dart';
import 'package:qr_jukebox/domain/services/pack_storage.dart';
import 'package:qr_jukebox/infrastructure/android_local_network_access.dart';
import 'package:qr_jukebox/infrastructure/default_custom_directory_repository.dart';
import 'package:qr_jukebox/infrastructure/default_installed_pack_repository.dart';
import 'package:qr_jukebox/infrastructure/default_media_source_repository.dart';
import 'package:qr_jukebox/infrastructure/default_pack_install_service.dart';
import 'package:qr_jukebox/infrastructure/http_client_pack_download_service.dart';
import 'package:qr_jukebox/screens/audio_sources_page.dart';
import 'package:qr_jukebox/screens/home_page.dart';
import 'package:qr_jukebox/screens/player_page.dart';
import 'package:qr_jukebox/screens/scanner_page.dart';
import 'package:qr_jukebox/screens/settings_page.dart';
import 'package:qr_jukebox/services/deep_link_service.dart';
import 'package:qr_jukebox/services/track_finder.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QRJukeboxApp extends StatefulWidget {
  final SharedPreferences prefs;
  final PackStorage packStorage;

  const QRJukeboxApp({
    super.key,
    required this.prefs,
    required this.packStorage,
  });

  static QRJukeboxAppState? of(BuildContext context) =>
      context.findAncestorStateOfType<QRJukeboxAppState>();

  @override
  State<QRJukeboxApp> createState() => QRJukeboxAppState();
}

class QRJukeboxAppState extends State<QRJukeboxApp> {
  late final MediaSourceRepository _mediaSourceRepository;
  late final CustomDirectoryRepository _customDirectoryRepository;
  late final InstalledPackRepository _installedPackRepository;

  late final ActivatePackUseCase _activatePackUseCase;
  late final LoadAudioSourcesUseCase _loadAudioSourcesUseCase;
  late final ActivateMediaSourceUseCase _activateMediaSourceUseCase;
  late final DeactivateMediaSourceUseCase _deactivateMediaSourceUseCase;
  late final AddCustomDirectoryUseCase _addCustomDirectoryUseCase;
  late final ProcessScannedUrlUseCase _processScannedUrlUseCase;
  late final RemoveCustomDirectoryUseCase _removeCustomDirectoryUseCase;
  late final RemoveInstalledPackUseCase _removeInstalledPackUseCase;
  late final ResolveTrackUseCase _resolveTrackUseCase;

  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _deepLinkService = DeepLinkService();

  bool _dependenciesReady = false;

  static const _defaultSeedColor = Color(0xFF6750A4);

  @override
  void initState() {
    super.initState();
    _initializeDependencies();
    _initDeepLinkListener();
  }

  void _initDeepLinkListener() {
    _deepLinkService.listen(onDeepLink: (uri) async {
      await _handleDeepLink(uri);
    });

    _deepLinkService.getInitialUri().then((uri) {
      if (uri != null && uri.isNotEmpty) {
        Future.doWhile(() async {
          if (_dependenciesReady) {
            await _handleDeepLink(uri);
            return false;
          }
          await Future.delayed(const Duration(milliseconds: 100));
          return true;
        });
      }
    });
  }

  String? pendingDeepLinkUrl;
  final homePageKey = GlobalKey<State<HomePage>>();

  Future<void> _handleDeepLink(String url) async {
    final homeState = homePageKey.currentState;
    if (homeState != null) {
      await (homeState as dynamic).processDeepLink(url);
    } else {
      pendingDeepLinkUrl = url;
    }
  }

  Future<void> _initializeDependencies() async {
    _mediaSourceRepository = DefaultMediaSourceRepository(
      prefs: widget.prefs,
    );

    _customDirectoryRepository = DefaultCustomDirectoryRepository(
      prefs: widget.prefs,
    );

    final packsDirectory = await widget.packStorage.getPacksDirectory();
    final downloadDirectory = await getTemporaryDirectory();

    if (!mounted) {
      return;
    }

    _installedPackRepository = DefaultInstalledPackRepository(
      packsDirectory: packsDirectory,
    );

    final packDownloadService = HttpClientPackDownloadService(
      downloadDirectory: downloadDirectory,
    );

    final packInstallService = DefaultPackInstallService(
      downloadService: packDownloadService,
      packsDirectory: packsDirectory,
    );

    _activatePackUseCase = ActivatePackUseCase(
      installedPackRepository: _installedPackRepository,
      packInstallService: packInstallService,
      mediaSourceRepository: _mediaSourceRepository,
    );

    _loadAudioSourcesUseCase = LoadAudioSourcesUseCase(
      installedPackRepository: _installedPackRepository,
      customDirectoryRepository: _customDirectoryRepository,
      mediaSourceRepository: _mediaSourceRepository,
    );

    _activateMediaSourceUseCase = ActivateMediaSourceUseCase(
      mediaSourceRepository: _mediaSourceRepository,
    );

    _deactivateMediaSourceUseCase = DeactivateMediaSourceUseCase(
      mediaSourceRepository: _mediaSourceRepository,
    );

    _addCustomDirectoryUseCase = AddCustomDirectoryUseCase(
      customDirectoryRepository: _customDirectoryRepository,
    );

    _resolveTrackUseCase = ResolveTrackUseCase(
      mediaSourceRepository: _mediaSourceRepository,
      installedPackRepository: _installedPackRepository,
      trackFileFinder: findTrackFile
    );

    _processScannedUrlUseCase = ProcessScannedUrlUseCase(
      resolveTrackUseCase: _resolveTrackUseCase,
      activatePackUseCase: _activatePackUseCase,
      installedPackRepository: _installedPackRepository,
      localNetworkAccess: AndroidLocalNetworkAccess(),
    );

    _removeCustomDirectoryUseCase = RemoveCustomDirectoryUseCase(
      customDirectoryRepository: _customDirectoryRepository,
      mediaSourceRepository: _mediaSourceRepository,
    );

    _removeInstalledPackUseCase = RemoveInstalledPackUseCase(
      installedPackRepository: _installedPackRepository,
      mediaSourceRepository: _mediaSourceRepository,
    );

    setState(() {
      _dependenciesReady = true;
    });
  }

  void reloadTheme() {
    setState(() {});
  }

  ColorScheme _toFlutterColorScheme(dynamic scheme) {
    return ColorScheme(
      brightness: scheme.brightness == Brightness.dark
          ? Brightness.dark
          : Brightness.light,
      primary: scheme.primary,
      onPrimary: scheme.onPrimary,
      primaryContainer: scheme.primaryContainer,
      onPrimaryContainer: scheme.onPrimaryContainer,
      secondary: scheme.secondary,
      onSecondary: scheme.onSecondary,
      secondaryContainer: scheme.secondaryContainer,
      onSecondaryContainer: scheme.onSecondaryContainer,
      tertiary: scheme.tertiary,
      onTertiary: scheme.onTertiary,
      tertiaryContainer: scheme.tertiaryContainer,
      onTertiaryContainer: scheme.onTertiaryContainer,
      error: scheme.error,
      onError: scheme.onError,
      errorContainer: scheme.errorContainer,
      onErrorContainer: scheme.onErrorContainer,
      surface: scheme.surface,
      onSurface: scheme.onSurface,
      outline: scheme.outline,
      outlineVariant: scheme.outlineVariant,
      shadow: scheme.shadow,
      scrim: scheme.scrim,
      inverseSurface: scheme.inverseSurface,
      onInverseSurface: scheme.onInverseSurface,
      inversePrimary: scheme.inversePrimary,
      surfaceTint: scheme.surfaceTint,
    );
  }

  Future<void> _processAudiopackScan(
    String url,
    void Function(bool isInstalling) onInstallationChanged, {
    void Function(String progressMessage)? onProgress,
  }) async {
    try {
      final outcome = await _processScannedUrlUseCase.execute(
        url,
        onPackInstallationChanged: onInstallationChanged,
        onProgress: onProgress,
      );

      if (!mounted) return;

      final message = switch (outcome) {
        PackActivated(:final pack) =>
        'Audiopack "${pack.name}" enabled.',
        TrackResolved() =>
        'This is a Track-QR-Code, not an Audiopack-Code.',
        InvalidUrl() =>
        'Invalit QR-Audiopack-Format',
        TrackNotFound() =>
        'No matching track found.',
        StoragePermissionDenied(:final permanentlyDenied) =>
        permanentlyDenied
            ? 'Storage permission permanently denied. Please enable in settings.'
            : 'Storage permission required.',

        LocalNetworkPermissionDenied(:final permanentlyDenied) =>
        permanentlyDenied
            ? 'Local network permission permanently denied. Please enable in settings.'
            : 'Local network permission required.',
        };

      _scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (!mounted) return;

      _scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text('Audiopack could not be installed: $error'),
        ),
      );
    } finally {
      onInstallationChanged(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_dependenciesReady) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final themeModeStr = widget.prefs.getString('themeMode') ?? 'system';
    final ThemeMode themeMode;

    switch (themeModeStr) {
      case 'light':
        themeMode = ThemeMode.light;
        break;
      case 'dark':
        themeMode = ThemeMode.dark;
        break;
      case 'system':
      default:
        themeMode = ThemeMode.system;
        break;
    }

    final useDynamicColor = widget.prefs.getBool('useDynamicColor') ?? true;

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        ColorScheme lightColorScheme;
        ColorScheme darkColorScheme;

        if (useDynamicColor && lightDynamic != null && darkDynamic != null) {
          lightColorScheme = _toFlutterColorScheme(lightDynamic.harmonized());
          darkColorScheme = _toFlutterColorScheme(darkDynamic.harmonized());
        } else {
          lightColorScheme = ColorScheme.fromSeed(
            seedColor: _defaultSeedColor,
            brightness: Brightness.light,
          );
          darkColorScheme = ColorScheme.fromSeed(
            seedColor: _defaultSeedColor,
            brightness: Brightness.dark,
          );
        }

        darkColorScheme = darkColorScheme.copyWith(
          surface: Colors.black,
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: const Color(0xFF0C0C0C),
          surfaceContainer: const Color(0xFF141414),
          surfaceContainerHigh: const Color(0xFF1C1C1C),
          surfaceContainerHighest: const Color(0xFF242424),
        );

        PlayerPage createPlayerPage({
          required file,
          required trackId,
          gameName,
          packCoverFile,
        }) => PlayerPage(
          file: file,
          prefs: widget.prefs,
          processScannedUrlUseCase: _processScannedUrlUseCase,
          trackId: trackId,
          gameName: gameName,
          packCoverFile: packCoverFile,
        );

        AudioSourcesPage createAudioSourcesPage() => AudioSourcesPage(
          loadAudioSources: _loadAudioSourcesUseCase,
          activateMediaSource: _activateMediaSourceUseCase,
          deactivateMediaSource: _deactivateMediaSourceUseCase,
          addCustomDirectory: _addCustomDirectoryUseCase,
          removeCustomDirectory: _removeCustomDirectoryUseCase,
          removeInstalledPack: _removeInstalledPackUseCase,
          scanAudiopack: (context) => Navigator.push<String>(
            context,
            MaterialPageRoute(
              builder: (_) => const ScannerPage(),
            ),
          ),
          onAudiopackScanned: _processAudiopackScan,
          // ignore: deprecated_member_use
          pickDirectory: () => FilePicker.getDirectoryPath(),
          prefs: widget.prefs,
        );

        SettingsPage createSettingsPage() => SettingsPage(
          prefs: widget.prefs,
          createAudioSourcesPage: createAudioSourcesPage,
        );

        return MaterialApp(
          title: 'QR Jukebox',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          scaffoldMessengerKey: _scaffoldMessengerKey,
          theme: ThemeData(
            colorScheme: lightColorScheme,
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: darkColorScheme,
            scaffoldBackgroundColor: Colors.black,
            canvasColor: Colors.black,
            useMaterial3: true,
          ),
          themeMode: themeMode,
          home: HomePage(
            key: homePageKey,
            prefs: widget.prefs,
            processScannedUrlUseCase: _processScannedUrlUseCase,
            loadAudioSourcesUseCase: _loadAudioSourcesUseCase,
            createSettingsPage: createSettingsPage,
            createPlayerPage: createPlayerPage,
            createAudioSourcesPage: createAudioSourcesPage,
          ),
        );
      },
    );
  }
}
