import 'package:material_ui/material_ui.dart';
import 'package:qr_jukebox/application/use_cases/load_audio_sources_use_case.dart';
import 'package:qr_jukebox/application/use_cases/process_scanned_url_use_case.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/screens/audio_sources_page.dart';
import 'package:qr_jukebox/screens/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path/path.dart' as path;

import 'package:qr_jukebox/app/qr_jukebox_app.dart';
import 'package:qr_jukebox/screens/scanner_page.dart';
import 'package:qr_jukebox/screens/player_page.dart';
import 'package:qr_jukebox/utils/url_parser.dart';

class HomePage extends StatefulWidget {
  final SharedPreferences prefs;
  final LoadAudioSourcesUseCase loadAudioSourcesUseCase;
  final ProcessScannedUrlUseCase processScannedUrlUseCase;
  final SettingsPageFactory createSettingsPage;
  final PlayerPageFactory createPlayerPage;
  final AudioSourcesPageFactory createAudioSourcesPage;

  const HomePage({
    super.key,
    required this.prefs,
    required this.loadAudioSourcesUseCase,
    required this.processScannedUrlUseCase,
    required this.createSettingsPage,
    required this.createPlayerPage,
    required this.createAudioSourcesPage,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _urlController = TextEditingController();
  AudioSources? _audioSources;

  List<MediaSource> get _activeSources =>
      _audioSources?.activeSources ?? [];

  bool get _hasActiveSources => _activeSources.isNotEmpty;

  List<String> get _activeSourceNames => _activeSources.map((source) {
    return switch (source) {
      CustomDirectoryMediaSource(:final directory) =>
        path.basename(directory),
      InstalledPackMediaSource(:final packId) =>
        _audioSources!.installedPacks
            .where((pack) => pack.id == packId)
            .map((pack) => pack.name)
            .firstOrNull ?? packId,
    };
  }).toList();

  bool _isInstallingPack = false;
  String? _installationProgress;

  @override
  void initState() {
    super.initState();
    _loadAudioSources();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final appState = QRJukeboxApp.of(context);
      if (appState?.pendingDeepLinkUrl != null) {
        final url = appState!.pendingDeepLinkUrl!;
        appState.pendingDeepLinkUrl = null;
        _processUrl(url);
      }
    });
  }

  Future<void> processDeepLink(String url) async {
    await _processUrl(url);
  }

  Future<void> _loadAudioSources() async {
    final audioSources = await widget.loadAudioSourcesUseCase.execute();

    if (!mounted) return;

    setState(() {
      _audioSources = audioSources;
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _startScanner() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerPage()),
    );

    if (result == null || !mounted) return;

    await _processUrl(result);
  }

  Future<void> _processUrl(String url) async {
    final parsed = parseUrl(url);
    if (parsed is ParsedPack) {
      final isAlreadyInstalled =
          await widget.processScannedUrlUseCase.isPackInstalled(parsed.data.id);

      if (!isAlreadyInstalled) {
        final shouldInstall = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Install Audio Pack?'),
            content: Text(
              'Do you really want to install the following audio pack?\n\n${parsed.data.url}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Install'),
              ),
            ],
          ),
        );

        if (shouldInstall != true) {
          return;
        }
      }
    }

    try {
      final outcome = await widget.processScannedUrlUseCase.execute(
        url,
        onPackInstallationChanged: (isInstalling) {
          if (mounted) {
            setState(() {
              _isInstallingPack = isInstalling;
              if (!isInstalling) _installationProgress = null;
            });
          }
        },
        onProgress: (progress) {
          if (mounted) {
            setState(() => _installationProgress = progress);
          }
        },
      );

      if (!mounted) return;

      _handleScanOutcome(outcome);

      if (outcome is PackActivated) {
        await _loadAudioSources();
      }
    } catch (error) {
      if (!mounted) return;

      _snack('Audiopack konnte nicht installiert werden: $error');
    }
  }

  void _handleScanOutcome(ScanOutcome outcome) {
    switch (outcome) {
      case TrackResolved(:final file, :final parsed, :final gameName, :final packCoverFile):
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => widget.createPlayerPage(
            file: file,
            trackId: parsed.trackId.toString(),
            gameName: gameName,
            packCoverFile: packCoverFile,
          ),
        ),
      );

      case PackActivated(:final pack):
        _snack('Audiopack "${pack.name}" enabled.');

      case InvalidUrl():
        _snack('Invalid URL-Format.');

      case TrackNotFound():
        _snack('No matching Track found.');

      case StoragePermissionDenied(:final permanentlyDenied):
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Storage Permission Required'),
            content: Text(
              permanentlyDenied
                  ? 'Storage permission has been permanently denied. Please enable storage access in your device settings to access tracks from custom directories.'
                  : 'Storage permission is required to access tracks from custom directories. Please grant storage access.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(context);
                  await openAppSettings();
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );

      case LocalNetworkPermissionDenied(:final permanentlyDenied):
        ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Local network permission required.'),
          action: permanentlyDenied
            ? SnackBarAction(label: 'Settings', onPressed: openAppSettings)
            : null,
        ),
      );
    }
  }

  void _showUrlDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter URL'),
        content: TextField(
          controller: _urlController,
          decoration: const InputDecoration(
            labelText: 'URL',
            hintText: 'example.com/de/aaaa0015/00015',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
          onSubmitted: (_) => _submitDialog(ctx),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => _submitDialog(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _submitDialog(BuildContext ctx) {
    final url = _urlController.text.trim();
    _urlController.clear();
    Navigator.pop(ctx);

    if (url.isNotEmpty) {
      _processUrl(url);
    }
  }

  Future<void> _openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => widget.createSettingsPage(),
      ),
    );

    if (mounted) {
      await _loadAudioSources();
    }
  }

  Future<void> _openAudioSources() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => widget.createAudioSourcesPage(),
      ),
    );

    if (mounted) {
      await _loadAudioSources();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (_isInstallingPack) {
      return Scaffold(
        appBar: AppBar(title: const Text('Installing pack')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                _installationProgress ?? 'Downloading and installing pack...',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cs.primaryContainer,
        foregroundColor: cs.onPrimaryContainer,
        title: const Text('QR Jukebox'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
            tooltip: 'Settings',
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/branding/app_icon_inapp.png',
                width: 128,
                height: 128,
                color: cs.primary,
              ),
              const SizedBox(height: 4),
              Text(
                'QR Jukebox',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: cs.primary,
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _openAudioSources,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _hasActiveSources ? Icons.folder_rounded : Icons.folder_off,
                        size: 16,
                        color: _hasActiveSources ? Colors.green : Colors.orange,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _hasActiveSources
                              ? (_activeSourceNames.length >= 2
                                  ? '${_activeSourceNames.length} active sources'
                                  : _activeSourceNames.first)
                              : 'No media source configured',
                          key: const Key('mediaFolderText'),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: _hasActiveSources ? Colors.green : Colors.orange,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 36),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _startScanner,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan QR Code'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _showUrlDialog,
                  icon: const Icon(Icons.edit),
                  label: const Text('Enter URL manually'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
              if (!_hasActiveSources) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _openAudioSources,
                    icon: const Icon(Icons.folder_open),
                    label: const Text('Setup Audio Sources'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      foregroundColor: Colors.orange,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
