import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:qr_jukebox/app/fullscreen_cover.dart';
import 'package:qr_jukebox/application/use_cases/activate_media_source_use_case.dart';
import 'package:qr_jukebox/application/use_cases/add_custom_directory_use_case.dart';
import 'package:qr_jukebox/application/use_cases/deactivate_media_source_use_case.dart';
import 'package:qr_jukebox/application/use_cases/load_audio_sources_use_case.dart';
import 'package:qr_jukebox/application/use_cases/remove_custom_directory_use_case.dart';
import 'package:qr_jukebox/application/use_cases/remove_installed_pack_use_case.dart';
import 'package:qr_jukebox/domain/entities/installed_pack.dart';
import 'package:qr_jukebox/domain/entities/media_source.dart';
import 'package:qr_jukebox/utils/permissions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

typedef AudioSourcesPageFactory = Widget Function();

class AudioSourcesPage extends StatefulWidget {
  final LoadAudioSourcesUseCase loadAudioSources;
  final ActivateMediaSourceUseCase activateMediaSource;
  final DeactivateMediaSourceUseCase deactivateMediaSource;
  final AddCustomDirectoryUseCase addCustomDirectory;
  final RemoveCustomDirectoryUseCase removeCustomDirectory;
  final RemoveInstalledPackUseCase removeInstalledPack;

  final Future<String?> Function(BuildContext context) scanAudiopack;

  /// Opens the existing QR scanner and returns when the scanner flow finishes.
  final Future<void> Function(
    String url,
    void Function(bool isInstalling) onInstallationChanged, {
    void Function(String progressMessage)? onProgress,
  }) onAudiopackScanned;

  /// Opens the platform directory picker and returns the selected path.
  /// Returns null when the user cancels.
  final Future<String?> Function() pickDirectory;

  final SharedPreferences prefs;

  const AudioSourcesPage({
    super.key,
    required this.loadAudioSources,
    required this.activateMediaSource,
    required this.deactivateMediaSource,
    required this.addCustomDirectory,
    required this.removeCustomDirectory,
    required this.removeInstalledPack,
    required this.scanAudiopack,
    required this.onAudiopackScanned,
    required this.pickDirectory,
    required this.prefs,
  });

  @override
  State<AudioSourcesPage> createState() => _AudioSourcesPageState();
}

class _AudioSourcesPageState extends State<AudioSourcesPage> {
  AudioSources? _sources;
  bool _isLoading = true;
  bool _hasError = false;
  static const _showFolderStructureKey = 'showFolderStructure';
  bool _isInstallingPack = false;
  String? _installationProgressMessage;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final sources = await widget.loadAudioSources.execute();
      if (mounted) {
        setState(() {
          _sources = sources;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  Future<void> _refresh() async {
    try {
      final sources = await widget.loadAudioSources.execute();
      if (mounted) {
        setState(() {
          _sources = sources;
          _hasError = false;
        });
      }
    } catch (_) {}
  }

  Future<void> _activate(MediaSource source) async {
    try {
      await widget.activateMediaSource.execute(source);
      await _refresh();
    } catch (error) {
      _showError('Could not activate audio source', error);
    }
  }

  bool _isActive(MediaSource source, List<MediaSource> activeSources) {
    return activeSources.contains(source);
  }

  Future<void> _deactivate(MediaSource source) async {
    await widget.deactivateMediaSource.execute(source);
    await _refresh();
  }
  
  Future<void> _addDirectory() async {
    final showInfo = widget.prefs.getBool(_showFolderStructureKey) ?? true;

    if (showInfo) {
      final dontShowAgain = await _showFolderStructureDialog();

      if (!mounted || dontShowAgain == null) return;

      if (dontShowAgain) {
        await widget.prefs.setBool(_showFolderStructureKey, false);
      }
    }

    if (!mounted) return;

    if (Platform.isAndroid) {
      final granted = await ensureStoragePermission();
      if (!granted) {
        if (mounted) {
          _showError(
            'Storage permission required to access custom directories',
            Exception('Permission denied'),
          );
        }
        return;
      }
    }

    if (!mounted) return;

    final directory = await widget.pickDirectory();

    if (directory != null) {
      await widget.addCustomDirectory.execute(directory);

      await widget.activateMediaSource.execute(
        CustomDirectoryMediaSource(directory: directory),
      );

      await _refresh();
    }
  }

  Future<void> _removeDirectory(String directory) async {
    try {
      await widget.removeCustomDirectory.execute(directory);
      await _refresh();
    } catch (error) {
      _showError('Could not remove directory', error);
    }
  }

  Future<void> _removePack(String packId, String packName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove audio pack?'),
        content: Text(
          'Remove "$packName"? All audio files belonging to this pack '
          'will be deleted from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    try {
      await widget.removeInstalledPack.execute(packId);
      await _refresh();
    } catch (error) {
      _showError('Could not remove audio pack', error);
    }
  }

  void _showPackDetails(InstalledPack pack) {
    final packCover = pack.packCoverFile;
    final hasCover = packCover != null;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(pack.name),
        content: SingleChildScrollView(
          child: ListBody(
            children: [
              if (hasCover)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FullscreenCover(
                            imageBytes: packCover.readAsBytesSync(),
                          ),
                        ),
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        packCover,
                        height: 150,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              _detailRow('Pack ID', pack.id),
              _detailRow('Tracks', '${pack.tracks.length} tracks'),
              _detailRow('Source URL', pack.sourceUrl.toString()),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(value, style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }

  Future<void> _scanAudiopack() async {
    final result = await widget.scanAudiopack(context);

    if (!mounted || result == null) return;

    try {
      await widget.onAudiopackScanned(
        result,
        (isInstalling) {
          if (mounted) {
            setState(() {
              _isInstallingPack = isInstalling;
              if (!isInstalling) _installationProgressMessage = null;
            });
          }
        },
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _installationProgressMessage = progress;
            });
          }
        },
      );

      if (mounted) {
        await _refresh();
      }
    } catch (error) {
      _showError('Could not scan audio pack', error);
    } finally {
      if (mounted) {
        setState(() {
          _isInstallingPack = false;
        });
      }
    }
  }

  void _showError(String message, Object error) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$message: $error')),
    );
  }

  Future<bool?> _showFolderStructureDialog() async {
    var dontShowAgain = false;

    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final cs = Theme.of(dialogContext).colorScheme;

        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Expected folder structure'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Audio files must follow this directory structure:',
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      '<Media Folder>/\n'
                      '└── example.com/\n'
                      '    └── de_original-game-edition/\n'
                      '        ├── 00015_Song Title.mp3\n'
                      '        └── 00016_Another Song.mp3\n'
                      '    └── Superhits-Extension/\n'
                      '        ├── 00015_Song Title.mp3\n'
                      '        └── 00016_Another Song.mp3',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: dontShowAgain,
                    onChanged: (value) {
                      setDialogState(() {
                        dontShowAgain = value ?? false;
                      });
                    },
                    title: const Text("Don't show this again"),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, null),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, dontShowAgain),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {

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
                _installationProgressMessage ?? 'Downloading and installing pack...',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: cs.primaryContainer,
        foregroundColor: cs.onPrimaryContainer,
        title: const Text('Audio Sources'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _hasError
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load audio sources.'),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _loadInitial,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: _buildListContent(_sources!),
                ),
    );
  }

  List<Widget> _buildListContent(AudioSources sources) {
    return [
      _SectionHeader(
        title: 'Installed Packs',
        subtitle: 'Downloaded audio packs',
      ),
      if (sources.installedPacks.isEmpty)
        const _EmptySectionMessage(
          message: 'No audio packs installed yet.',
        )
      else
        ...sources.installedPacks.map((pack) {
          final source = InstalledPackMediaSource(packId: pack.id);
          final isActive = _isActive(source, sources.activeSources);
          final colorScheme = Theme.of(context).colorScheme;
          final hasCover = pack.packCoverFile != null &&
              pack.packCoverFile!.existsSync();

          return Card(
            child: ListTile(
              onTap: () => _showPackDetails(pack),
              leading: hasCover
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        pack.packCoverFile!,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                      ),
                    )
                  : const Icon(Icons.library_music),
              title: Text(pack.name),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: isActive
                        ? 'Deactivate pack'
                        : 'Activate pack',
                    icon: Icon(
                      isActive
                          ? Icons.check_circle
                          : Icons.add_circle_outline,
                      color: isActive
                          ? Colors.green
                          : colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      if (isActive) {
                        _deactivate(source);
                      } else {
                        _activate(source);
                      }
                    },
                  ),
                  IconButton(
                    tooltip: 'Remove pack',
                    icon: const Icon(Icons.delete_outline),
                    style: IconButton.styleFrom(
                      foregroundColor: colorScheme.error,
                    ),
                    onPressed: () => _removePack(pack.id, pack.name),
                  ),
                ],
              ),
            ),
          );
        }),

      const SizedBox(height: 20),

      _SectionHeader(
        title: 'Custom Directories',
        subtitle: 'Your own audio folders',
      ),
      if (sources.customDirectories.isEmpty)
        const _EmptySectionMessage(
          message: 'No custom directories added yet.',
        )
      else
        ...sources.customDirectories.map((directorySource) {
          final directory = directorySource.directory;
          final isActive =
              _isActive(directorySource, sources.activeSources);
          final colorScheme = Theme.of(context).colorScheme;

          return Card(
            child: ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(_directoryName(directory)),
              subtitle: Text(
                directory,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: isActive
                        ? 'Deactivate directory'
                        : 'Activate directory',
                    icon: Icon(
                      isActive
                          ? Icons.check_circle
                          : Icons.add_circle_outline,
                      color: isActive
                          ? Colors.green
                          : colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      if (isActive) {
                        _deactivate(directorySource);
                      } else {
                        _activate(directorySource);
                      }
                    },
                  ),
                  IconButton(
                    tooltip: 'Remove directory',
                    icon: const Icon(Icons.close),
                    style: IconButton.styleFrom(
                      foregroundColor: colorScheme.error,
                    ),
                    onPressed: () => _removeDirectory(directory),
                  ),
                ],
              ),
            ),
          );
        }),

      const SizedBox(height: 24),

      const _SectionHeader(title: 'Add Audio Source'),
      const SizedBox(height: 8),

      FilledButton.icon(
        onPressed: _scanAudiopack,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan Audiopack Code'),
      ),
      const SizedBox(height: 8),

      OutlinedButton.icon(
        onPressed: _addDirectory,
        icon: const Icon(Icons.create_new_folder_outlined),
        label: const Text('Add Directory'),
      ),
      const SizedBox(height: 24),
      Card(
        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'New Feature: Audiopacks',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'The audiopack feature is new in v1.2.0! You can easily try it out with the official demopack.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('https://github.com/LEXYGO/QRJukebox-demopack'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new),
                label: const Text('View Demopack on GitHub'),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      Card(
        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                      Icons.volunteer_activism,
                      color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Thanks!',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'The audiopack system was @winston-smith\'s idea and was mainly developed by him. Huge thanks for your contributions to this project!',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('https://github.com/winston-smith'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Have a look at his profile on GitHub'),
              ),
            ],
          )
        )
      )
    ];
  }

  String _directoryName(String directory) {
    final normalized = directory.replaceAll(r'\', '/');
    final parts = normalized.split('/').where((part) => part.isNotEmpty);
    return parts.isEmpty ? directory : parts.last;
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _SectionHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (subtitle != null)
            Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _EmptySectionMessage extends StatelessWidget {
  final String message;

  const _EmptySectionMessage({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}
