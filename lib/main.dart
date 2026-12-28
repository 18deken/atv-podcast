import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';
import 'player.dart';
import 'services.dart';
import 'store.dart';

late final PodcastStore store;
late final PodcastPlayerHandler handler;
final catalog = CatalogService();

const atvBlue = Color(0xFF2F6FDE);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  store = PodcastStore();
  await store.load();
  handler = await AudioService.init(
    builder: () => PodcastPlayerHandler(store),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'mx.atv.podcast.reproduccion',
      androidNotificationChannelName: 'Reproducción',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  runApp(const AtvPodcastApp());
}

class AtvPodcastApp extends StatelessWidget {
  const AtvPodcastApp({super.key});

  @override
  Widget build(BuildContext context) {
    final light = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: atvBlue,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: Colors.white,
    );
    final dark = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: atvBlue,
        brightness: Brightness.dark,
      ),
    );
    return MaterialApp(
      title: 'ATV Podcast',
      debugShowCheckedModeBanner: false,
      theme: light,
      darkTheme: dark,
      themeMode: ThemeMode.system,
      home: const HomeShell(),
    );
  }
}

// --------------------------------------------------------------- utilidades

Future<void> playWithPermission(
  BuildContext context,
  Episode episode,
  List<Episode> following,
) async {
  if (Platform.isAndroid) {
    await Permission.notification.request();
  }
  try {
    await handler.playEpisode(episode, following: following);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo reproducir este episodio')),
      );
    }
  }
}

class Artwork extends StatelessWidget {
  const Artwork(this.url, {super.key, this.size = 56, this.radius = 8});
  final String url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: atvBlue.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(Icons.podcasts, size: size * 0.5, color: atvBlue),
    );
    if (url.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : placeholder,
      ),
    );
  }
}

class EpisodeTile extends StatelessWidget {
  const EpisodeTile({
    super.key,
    required this.episode,
    this.following = const [],
    this.showPodcastTitle = true,
  });
  final Episode episode;
  final List<Episode> following;
  final bool showPodcastTitle;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, handler.uiTick]),
      builder: (context, _) {
        final isCurrent = handler.currentEpisode?.id == episode.id;
        final played = store.isPlayed(episode.id);
        final progress = store.progress[episode.id];
        final downloaded = store.isDownloaded(episode.id);
        final downloading = store.downloadProgress[episode.id];
        final meta = [
          if (showPodcastTitle) episode.podcastTitle,
          formatDate(episode.publishedAt),
          formatDuration(episode.duration),
        ].where((s) => s.isNotEmpty).join(' • ');
        return InkWell(
          onTap: () => showEpisodeSheet(context, episode, following),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Artwork(episode.artworkUrl, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        episode.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: played ? Theme.of(context).hintColor : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                      if (progress != null && progress.inProgress) ...[
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: progress.fraction,
                          minHeight: 3,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  children: [
                    _CirclePlayButton(
                      playing: isCurrent && handler.playing,
                      onPressed: () {
                        if (isCurrent) {
                          handler.playing ? handler.pause() : handler.play();
                        } else {
                          playWithPermission(context, episode, following);
                        }
                      },
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: downloaded
                          ? 'Descargado (toca para borrar)'
                          : 'Descargar para escuchar sin conexión',
                      icon: downloading != null
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                value: downloading > 0 ? downloading : null,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Icon(
                              downloaded
                                  ? Icons.download_done
                                  : Icons.download_outlined,
                              size: 22,
                              color: downloaded ? atvBlue : null,
                            ),
                      onPressed: downloading != null
                          ? null
                          : () async {
                              if (downloaded) {
                                await store.deleteDownload(episode.id);
                              } else {
                                try {
                                  await store.download(episode);
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('No se pudo descargar'),
                                      ),
                                    );
                                  }
                                }
                              }
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CirclePlayButton extends StatelessWidget {
  const _CirclePlayButton({required this.playing, required this.onPressed});
  final bool playing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      shape: CircleBorder(
        side: BorderSide(color: Theme.of(context).dividerColor, width: 1.4),
      ),
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            playing ? Icons.pause : Icons.play_arrow,
            size: 24,
            color: atvBlue,
          ),
        ),
      ),
    );
  }
}

void showEpisodeSheet(
  BuildContext context,
  Episode episode,
  List<Episode> following,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => ListenableBuilder(
      listenable: Listenable.merge([store, handler.uiTick]),
      builder: (context, _) {
        final isCurrent = handler.currentEpisode?.id == episode.id;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Artwork(episode.artworkUrl, size: 64, radius: 10),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            episode.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${episode.podcastTitle} • ${formatDate(episode.publishedAt)} • ${formatDuration(episode.duration)}',
                            style: TextStyle(
                              color: Theme.of(context).hintColor,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    if (isCurrent) {
                      handler.playing ? handler.pause() : handler.play();
                    } else {
                      playWithPermission(context, episode, following);
                    }
                  },
                  icon: Icon(
                    isCurrent && handler.playing
                        ? Icons.pause
                        : Icons.play_arrow,
                  ),
                  label: Text(
                    isCurrent && handler.playing ? 'Pausar' : 'Reproducir',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        store.addToQueue(episode);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Añadido a la cola')),
                        );
                      },
                      icon: const Icon(Icons.playlist_add),
                      label: const Text('A la cola'),
                    ),
                    TextButton.icon(
                      onPressed: () => store.toggleFavorite(episode),
                      icon: Icon(
                        store.isFavorite(episode.id)
                            ? Icons.favorite
                            : Icons.favorite_border,
                      ),
                      label: const Text('Favorito'),
                    ),
                    TextButton.icon(
                      onPressed: () => store.markPlayed(
                        episode,
                        !store.isPlayed(episode.id),
                      ),
                      icon: const Icon(Icons.done_all),
                      label: Text(
                        store.isPlayed(episode.id)
                            ? 'Marcar no reproducido'
                            : 'Marcar reproducido',
                      ),
                    ),
                  ],
                ),
                if (episode.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(
                        episode.description,
                        style: const TextStyle(height: 1.45),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

// --------------------------------------------------------------- shell

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _SearchBar(onTap: () => setState(() => _tab = 1)),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: const [InicioTab(), ExplorarTab(), ActividadTab()],
              ),
            ),
            const MiniPlayer(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Explorar',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            selectedIcon: Icon(Icons.history),
            label: 'Actividad',
          ),
        ],
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(28),
              child: InkWell(
                borderRadius: BorderRadius.circular(28),
                onTap: onTap,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 22),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Buscar podcasts',
                          style: TextStyle(fontSize: 15.5),
                        ),
                      ),
                      Icon(Icons.mic_none, size: 22),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const CircleAvatar(
            radius: 17,
            backgroundColor: atvBlue,
            child: Text(
              'A',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: handler.uiTick,
      builder: (context, _, _) {
        final episode = handler.currentEpisode;
        if (episode == null) return const SizedBox.shrink();
        final total = handler.duration;
        final fraction = (total == null || total.inSeconds == 0)
            ? 0.0
            : (handler.position.inSeconds / total.inSeconds).clamp(0.0, 1.0);
        return Material(
          elevation: 6,
          color: Theme.of(context).colorScheme.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: fraction, minHeight: 2.5),
              InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const PlayerScreen()),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Artwork(episode.artworkUrl, size: 46, radius: 6),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              episode.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 14.5,
                              ),
                            ),
                            Text(
                              episode.podcastTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Theme.of(context).hintColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.replay_10),
                        onPressed: handler.rewind,
                      ),
                      IconButton(
                        iconSize: 34,
                        icon: Icon(
                          handler.playing
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                          color: atvBlue,
                        ),
                        onPressed: () =>
                            handler.playing ? handler.pause() : handler.play(),
                      ),
                      IconButton(
                        icon: const Icon(Icons.forward_30),
                        onPressed: handler.fastForward,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------- Inicio

class InicioTab extends StatefulWidget {
  const InicioTab({super.key});
  @override
  State<InicioTab> createState() => _InicioTabState();
}

class _InicioTabState extends State<InicioTab> {
  List<Episode> _newEpisodes = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (store.subscriptions.isEmpty) {
      setState(() => _newEpisodes = []);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final feeds = await Future.wait([
        for (final p in store.subscriptions)
          catalog
              .fetchFeedXml(p.feedUrl)
              .then((xml) => parseRssFeed(xml, feedUrl: p.feedUrl))
              .catchError((_) => ParsedFeed(p, const [])),
      ]);
      final episodes = [for (final f in feeds) ...f.episodes.take(5)]
        ..sort(
          (a, b) => (b.publishedAt ?? DateTime(2000)).compareTo(
            a.publishedAt ?? DateTime(2000),
          ),
        );
      if (mounted) setState(() => _newEpisodes = episodes.take(30).toList());
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudieron cargar los episodios');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final continuing = store.continueListening;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (store.subscriptions.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 104,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: store.subscriptions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (context, i) {
                      final p = store.subscriptions[i];
                      return InkWell(
                        onTap: () => openPodcast(context, p),
                        child: SizedBox(
                          width: 72,
                          child: Column(
                            children: [
                              Artwork(p.artworkUrl, size: 72, radius: 12),
                              const SizedBox(height: 5),
                              Text(
                                p.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (continuing.isNotEmpty) ...[
                const _SectionTitle('Seguir escuchando'),
                for (final p in continuing.take(5))
                  EpisodeTile(episode: p.episode),
              ],
              const _SectionTitle('Episodios nuevos'),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                _EmptyMessage(_error!, icon: Icons.cloud_off)
              else if (store.subscriptions.isEmpty)
                const _EmptyMessage(
                  'Todavía no sigues ningún podcast.\nBusca en Explorar y suscríbete para ver aquí los episodios nuevos.',
                  icon: Icons.podcasts,
                )
              else if (_newEpisodes.isEmpty)
                const _EmptyMessage(
                  'No hay episodios recientes.',
                  icon: Icons.inbox_outlined,
                )
              else
                for (final e in _newEpisodes) EpisodeTile(episode: e),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
    ),
  );
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage(this.text, {required this.icon});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
    child: Column(
      children: [
        Icon(icon, size: 52, color: Theme.of(context).hintColor),
        const SizedBox(height: 14),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).hintColor, height: 1.45),
        ),
      ],
    ),
  );
}

Future<void> openPodcast(BuildContext context, Podcast podcast) async {
  var resolved = podcast;
  if (podcast.feedUrl.isEmpty) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      resolved = await catalog.resolveFeed(podcast);
    } catch (_) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir este podcast')),
        );
      }
      return;
    }
    if (context.mounted) Navigator.pop(context);
  }
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => PodcastScreen(podcast: resolved)),
  );
}

// --------------------------------------------------------------- Explorar

const _categories = <String, String>{
  'Comedia': 'comedia',
  'Noticias': 'noticias México',
  'Deportes': 'deportes',
  'Historias': 'historias',
  'Negocios': 'negocios emprendimiento',
  'Tecnología': 'tecnología',
  'Música': 'música',
  'Salud': 'salud bienestar',
  'Crimen real': 'crimen real',
  'Educación': 'educación',
};

class ExplorarTab extends StatefulWidget {
  const ExplorarTab({super.key});
  @override
  State<ExplorarTab> createState() => _ExplorarTabState();
}

class _ExplorarTabState extends State<ExplorarTab> {
  final _controller = TextEditingController();
  List<Podcast> _top = [];
  List<Podcast>? _results;
  String _heading = 'Top programas en México';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTop();
  }

  Future<void> _loadTop() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _top = await catalog.topMexico();
    } catch (_) {
      // Respaldo: búsqueda curada si el chart no responde.
      try {
        _top = await catalog.search('podcast México');
        _heading = 'Populares';
      } catch (_) {
        _error = 'Sin conexión. Revisa tu internet e inténtalo de nuevo.';
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _search(String term) async {
    if (term.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _heading = 'Resultados para “$term”';
    });
    try {
      _results = await catalog.search(term.trim());
    } catch (_) {
      _error = 'La búsqueda falló. Inténtalo de nuevo.';
      _results = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final list = _results ?? _top;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'Buscar podcasts',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _results == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _results = null;
                        _controller.clear();
                        _heading = 'Top programas en México';
                      }),
                    ),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            itemCount: _categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final entry = _categories.entries.elementAt(i);
              return ActionChip(
                label: Text(entry.key),
                onPressed: () {
                  _controller.text = entry.key;
                  _search(entry.value);
                },
              );
            },
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? _EmptyMessage(_error!, icon: Icons.cloud_off)
              : ListView(
                  children: [
                    _SectionTitle(_heading),
                    if (list.isEmpty)
                      const _EmptyMessage(
                        'Sin resultados.',
                        icon: Icons.search_off,
                      ),
                    for (var i = 0; i < list.length; i++)
                      _PodcastRow(
                        podcast: list[i],
                        rank: _results == null ? i + 1 : null,
                      ),
                    const SizedBox(height: 24),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PodcastRow extends StatelessWidget {
  const _PodcastRow({required this.podcast, this.rank});
  final Podcast podcast;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (rank != null)
            SizedBox(
              width: 26,
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).hintColor,
                ),
              ),
            ),
          Artwork(podcast.artworkUrl, size: 56, radius: 10),
        ],
      ),
      title: Text(
        podcast.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        [podcast.author, podcast.genre].where((s) => s.isNotEmpty).join(' • '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => openPodcast(context, podcast),
    );
  }
}

// --------------------------------------------------------------- Actividad

class ActividadTab extends StatelessWidget {
  const ActividadTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final continuing = store.continueListening;
        final downloads = store.downloadedEpisodes.values.toList();
        final favorites = store.favoriteEpisodes.values.toList();
        return ListView(
          children: [
            if (continuing.isNotEmpty) ...[
              const _SectionTitle('Seguir escuchando'),
              for (final p in continuing) EpisodeTile(episode: p.episode),
            ],
            if (store.queue.isNotEmpty) ...[
              const _SectionTitle('Cola'),
              for (final e in store.queue)
                ListTile(
                  leading: Artwork(e.artworkUrl, size: 48),
                  title: Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(e.podcastTitle),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => store.removeFromQueue(e.id),
                  ),
                  onTap: () => playWithPermission(context, e, const []),
                ),
            ],
            if (downloads.isNotEmpty) ...[
              const _SectionTitle('Descargas'),
              for (final e in downloads) EpisodeTile(episode: e),
            ],
            if (favorites.isNotEmpty) ...[
              const _SectionTitle('Favoritos'),
              for (final e in favorites) EpisodeTile(episode: e),
            ],
            const _SectionTitle('Tus suscripciones'),
            if (store.subscriptions.isEmpty)
              const _EmptyMessage(
                'Aún no sigues ningún podcast.',
                icon: Icons.subscriptions_outlined,
              )
            else
              for (final p in store.subscriptions)
                ListTile(
                  leading: Artwork(p.artworkUrl, size: 52, radius: 10),
                  title: Text(
                    p.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    p.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: 'Cancelar suscripción',
                    onPressed: () => store.unsubscribe(p.feedUrl),
                  ),
                  onTap: () => openPodcast(context, p),
                ),
            const Divider(height: 32),
            ListTile(
              leading: const Icon(Icons.add_link),
              title: const Text('Añadir podcast por URL RSS'),
              onTap: () => _addByUrl(context),
            ),
            ListTile(
              leading: const Icon(Icons.file_upload_outlined),
              title: const Text('Importar suscripciones (OPML)'),
              onTap: () => _importOpml(context),
            ),
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('Exportar suscripciones (OPML)'),
              onTap: () => _exportOpml(context),
            ),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Future<void> _addByUrl(BuildContext context) async {
    final controller = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Añadir por URL RSS'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: 'https://ejemplo.com/feed.xml',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Añadir'),
          ),
        ],
      ),
    );
    if (url == null || url.isEmpty || !context.mounted) return;
    try {
      final xml = await catalog.fetchFeedXml(url);
      final parsed = parseRssFeed(xml, feedUrl: url);
      store.subscribe(parsed.podcast);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Suscrito a ${parsed.podcast.title}')),
        );
        openPodcast(context, parsed.podcast);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Esa URL no parece un feed de podcast válido'),
          ),
        );
      }
    }
  }

  Future<void> _importOpml(BuildContext context) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Elige tu archivo OPML',
      type: FileType.custom,
      allowedExtensions: ['opml', 'xml'],
    );
    if (files.isEmpty || !context.mounted) return;
    try {
      final path = files.first.path;
      if (path == null) throw Exception('sin ruta');
      final text = await File(path).readAsString();
      final podcasts = parseOpml(text);
      var added = 0;
      for (final p in podcasts) {
        if (!store.isSubscribed(p.feedUrl)) {
          store.subscribe(p);
          added++;
        }
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Importadas $added suscripciones')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo leer ese archivo OPML')),
        );
      }
    }
  }

  Future<void> _exportOpml(BuildContext context) async {
    if (store.subscriptions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No tienes suscripciones para exportar')),
      );
      return;
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/atv-podcast-suscripciones.opml');
    await file.writeAsString(buildOpml(store.subscriptions), encoding: utf8);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Suscripciones de ATV Podcast',
      ),
    );
  }
}

// --------------------------------------------------------------- Ficha

class PodcastScreen extends StatefulWidget {
  const PodcastScreen({super.key, required this.podcast});
  final Podcast podcast;
  @override
  State<PodcastScreen> createState() => _PodcastScreenState();
}

class _PodcastScreenState extends State<PodcastScreen> {
  ParsedFeed? _feed;
  String? _error;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final xml = await catalog.fetchFeedXml(widget.podcast.feedUrl);
      final parsed = parseRssFeed(xml, feedUrl: widget.podcast.feedUrl);
      final merged = parsed.podcast.copyWith(
        artworkUrl: parsed.podcast.artworkUrl.isNotEmpty
            ? parsed.podcast.artworkUrl
            : widget.podcast.artworkUrl,
        author: parsed.podcast.author.isNotEmpty
            ? parsed.podcast.author
            : widget.podcast.author,
        genre: widget.podcast.genre,
        itunesId: widget.podcast.itunesId,
      );
      if (mounted) {
        setState(
          () => _feed = ParsedFeed(merged, [
            for (final e in parsed.episodes)
              Episode(
                id: e.id,
                feedUrl: e.feedUrl,
                podcastTitle: merged.title,
                title: e.title,
                audioUrl: e.audioUrl,
                description: e.description,
                artworkUrl: e.artworkUrl.isNotEmpty
                    ? e.artworkUrl
                    : merged.artworkUrl,
                publishedAt: e.publishedAt,
                duration: e.duration,
              ),
          ]),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No se pudieron cargar los episodios. Revisa tu conexión.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final podcast = _feed?.podcast ?? widget.podcast;
    return Scaffold(
      appBar: AppBar(title: Text(podcast.title, maxLines: 1)),
      body: Column(
        children: [
          Expanded(
            child: _error != null
                ? _EmptyMessage(_error!, icon: Icons.cloud_off)
                : _feed == null
                ? const Center(child: CircularProgressIndicator())
                : ListenableBuilder(
                    listenable: store,
                    builder: (context, _) {
                      final subscribed = store.isSubscribed(podcast.feedUrl);
                      final episodes = _feed!.episodes;
                      return ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Artwork(
                                  podcast.artworkUrl,
                                  size: 112,
                                  radius: 14,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        podcast.title,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        podcast.author,
                                        style: TextStyle(
                                          color: Theme.of(context).hintColor,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      FilledButton.tonalIcon(
                                        onPressed: () => subscribed
                                            ? store.unsubscribe(podcast.feedUrl)
                                            : store.subscribe(podcast),
                                        icon: Icon(
                                          subscribed ? Icons.check : Icons.add,
                                        ),
                                        label: Text(
                                          subscribed
                                              ? 'Suscrito'
                                              : 'Suscribirse',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (podcast.description.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    podcast.description,
                                    maxLines: _expanded ? null : 3,
                                    overflow: _expanded
                                        ? null
                                        : TextOverflow.ellipsis,
                                    style: const TextStyle(height: 1.45),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _expanded = !_expanded),
                                    child: Text(
                                      _expanded
                                          ? 'Mostrar menos'
                                          : 'Mostrar más',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const _SectionTitle('Episodios'),
                          for (var i = 0; i < episodes.length; i++)
                            EpisodeTile(
                              episode: episodes[i],
                              following: episodes.sublist(
                                (i + 1).clamp(0, episodes.length),
                              ),
                              showPodcastTitle: false,
                            ),
                          const SizedBox(height: 24),
                        ],
                      );
                    },
                  ),
          ),
          const MiniPlayer(),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- Reproductor

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down, size: 30),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('ATV Podcast'),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: handler.uiTick,
        builder: (context, _, _) {
          final episode = handler.currentEpisode;
          if (episode == null) {
            return const _EmptyMessage(
              'Nada reproduciéndose.',
              icon: Icons.podcasts,
            );
          }
          final total = handler.duration ?? episode.duration ?? Duration.zero;
          final position = handler.position > total && total > Duration.zero
              ? total
              : handler.position;
          return ListenableBuilder(
            listenable: store,
            builder: (context, _) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                children: [
                  const Spacer(),
                  Artwork(
                    episode.artworkUrl,
                    size: MediaQuery.of(context).size.width * 0.72,
                    radius: 16,
                  ),
                  const SizedBox(height: 28),
                  Text(
                    episode.title,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    episode.podcastTitle,
                    style: TextStyle(color: Theme.of(context).hintColor),
                  ),
                  const SizedBox(height: 18),
                  Slider(
                    value: total.inSeconds == 0
                        ? 0
                        : position.inSeconds / total.inSeconds,
                    onChanged: total.inSeconds == 0
                        ? null
                        : (v) => handler.seek(
                            Duration(seconds: (v * total.inSeconds).round()),
                          ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        formatClock(position),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      Text(
                        '-${formatClock(total - position)}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () => _speedSheet(context),
                        child: Text(
                          '${handler.speed}x',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Temporizador de apagado',
                        icon: Icon(
                          Icons.bedtime_outlined,
                          color: handler.sleepEndsAt != null ? atvBlue : null,
                        ),
                        onPressed: () => _sleepSheet(context),
                      ),
                      IconButton(
                        tooltip: 'Favorito',
                        icon: Icon(
                          store.isFavorite(episode.id)
                              ? Icons.favorite
                              : Icons.favorite_border,
                        ),
                        onPressed: () => store.toggleFavorite(episode),
                      ),
                      IconButton(
                        tooltip: 'Notas del episodio',
                        icon: const Icon(Icons.notes_outlined),
                        onPressed: () =>
                            showEpisodeSheet(context, episode, const []),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        iconSize: 40,
                        icon: const Icon(Icons.replay_10),
                        onPressed: handler.rewind,
                      ),
                      const SizedBox(width: 18),
                      Material(
                        color: atvBlue,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => handler.playing
                              ? handler.pause()
                              : handler.play(),
                          child: SizedBox(
                            width: 76,
                            height: 76,
                            child: Icon(
                              handler.playing ? Icons.pause : Icons.play_arrow,
                              size: 42,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      IconButton(
                        iconSize: 40,
                        icon: const Icon(Icons.forward_30),
                        onPressed: handler.fastForward,
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (handler.upNext.isNotEmpty || store.queue.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Text(
                        'Siguiente: ${(store.queue.isNotEmpty ? store.queue.first : handler.upNext.first).title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).hintColor,
                          fontSize: 13,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _speedSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Velocidad de reproducción')),
            for (final s in [0.5, 0.8, 1.0, 1.2, 1.5, 1.8, 2.0, 2.5, 3.0])
              ListTile(
                title: Text('${s}x'),
                trailing: handler.speed == s ? const Icon(Icons.check) : null,
                onTap: () {
                  handler.setSpeed(s);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _sleepSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Temporizador de apagado')),
            for (final m in [5, 10, 15, 30, 45, 60])
              ListTile(
                title: Text('$m minutos'),
                onTap: () {
                  handler.setSleepTimer(Duration(minutes: m));
                  Navigator.pop(context);
                },
              ),
            ListTile(
              title: const Text('Desactivado'),
              trailing: handler.sleepEndsAt == null
                  ? const Icon(Icons.check)
                  : null,
              onTap: () {
                handler.setSleepTimer(null);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}
