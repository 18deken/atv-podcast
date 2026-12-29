import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';
import 'player.dart';
import 'services.dart';
import 'store.dart';
import 'web/platform.dart';

late PodcastStore store;
late PodcastPlayerHandler handler;
final catalog = CatalogService();

/// Morado/magenta de la marca ATV PODCAST.
const atvPurple = Color(0xFF8B00FF);
const atvMagenta = Color(0xFFC026D3);
const atvGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [atvMagenta, atvPurple],
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  store = PodcastStore();
  await store.load();
  handler = await initAudio(store);
  runApp(const AtvPodcastApp());
}

/// Arranca el servicio de audio (notificación y controles del sistema).
Future<PodcastPlayerHandler> initAudio(PodcastStore store) => AudioService.init(
  builder: () => PodcastPlayerHandler(store),
  config: const AudioServiceConfig(
    androidNotificationChannelId: 'mx.atv.podcast.reproduccion',
    androidNotificationChannelName: 'Reproducción',
    androidNotificationChannelDescription:
        'Controles del episodio que está sonando',
    // Icono pequeño monocromo (el adaptivo del launcher no sirve aquí).
    androidNotificationIcon: 'drawable/ic_stat_atv',
    androidNotificationOngoing: true,
    androidStopForegroundOnPause: true,
  ),
);

ThemeData _theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: atvPurple,
        brightness: brightness,
      ).copyWith(
        primary: atvPurple,
        onPrimary: Colors.white,
        secondary: atvMagenta,
        surface: dark ? Colors.black : Colors.white,
        onSurface: dark ? Colors.white : const Color(0xFF111111),
        surfaceContainerHighest: dark
            ? const Color(0xFF1C1C1E)
            : const Color(0xFFF2F2F7),
        surfaceContainer: dark
            ? const Color(0xFF141414)
            : const Color(0xFFF7F7FA),
        outlineVariant: dark
            ? const Color(0xFF2C2C2E)
            : const Color(0xFFE3E3E8),
      );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? Colors.black : Colors.white,
    dividerColor: scheme.outlineVariant,
    hintColor: dark ? const Color(0xFF9A9AA3) : const Color(0xFF6E6E76),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Colors.black : Colors.white,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? Colors.black : Colors.white,
      indicatorColor: atvPurple.withValues(alpha: dark ? 0.28 : 0.14),
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? atvPurple
              : scheme.onSurface.withValues(alpha: 0.65),
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? atvPurple
              : scheme.onSurface.withValues(alpha: 0.65),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: atvPurple,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: atvPurple),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: atvPurple,
      inactiveTrackColor: scheme.outlineVariant,
      thumbColor: atvPurple,
      overlayColor: atvPurple.withValues(alpha: 0.14),
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: atvPurple),
    chipTheme: base.chipTheme.copyWith(
      selectedColor: atvPurple.withValues(alpha: dark ? 0.30 : 0.14),
      side: BorderSide(color: scheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      hintStyle: TextStyle(color: base.hintColor),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: const BorderSide(color: atvPurple, width: 1.6),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? const Color(0xFF141414) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? const Color(0xFF26262A) : const Color(0xFF1C1C1E),
      contentTextStyle: const TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

class AtvPodcastApp extends StatelessWidget {
  const AtvPodcastApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'ATV Podcast',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: switch (store.themeMode) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        home: store.welcomeSeen ? const HomeShell() : const WelcomeScreen(),
      ),
    );
  }
}

// --------------------------------------------------------------- logo ATV

/// Imágenes de la marca (ver tool/prepare_logo.py).
const atvLogoAsset = 'assets/branding/logo.png';
const atvMarkAsset = 'assets/branding/mark.png';
const atvWordmarkDarkAsset = 'assets/branding/wordmark_dark.png';
const atvWordmarkLightAsset = 'assets/branding/wordmark_light.png';

/// Morado de fondo del logo ATV PODCAST.
const atvLogoPurple = Color(0xFF4D0172);

/// Proporción ancho/alto del texto "ATV PODCAST".
const _wordmarkAspect = 1007 / 122;

/// Cuadro morado con las barras blancas (marca de ATV Podcast).
class AtvLogoMark extends StatelessWidget {
  const AtvLogoMark({super.key, this.size = 36, this.radius});
  final double size;

  /// Radio de las esquinas; por defecto un 22 % del tamaño.
  final double? radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius ?? size * 0.22),
    child: Image.asset(
      atvMarkAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'ATV Podcast',
    ),
  );
}

/// Logo ATV PODCAST. Completo: el cuadro morado con barras y texto.
/// Compacto (barras de título): el cuadro con barras y el texto al lado,
/// en blanco para el tema oscuro y en morado para el claro.
class AtvLogo extends StatelessWidget {
  const AtvLogo({super.key, this.scale = 1, this.compact = false});
  final double scale;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!compact) {
      final size = 150 * scale;
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.2),
        child: Image.asset(
          atvLogoAsset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          semanticLabel: 'ATV Podcast',
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textHeight = 15 * scale;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AtvLogoMark(size: 28 * scale),
        SizedBox(width: 8 * scale),
        Image.asset(
          dark ? atvWordmarkDarkAsset : atvWordmarkLightAsset,
          height: textHeight,
          width: textHeight * _wordmarkAspect,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          semanticLabel: 'ATV Podcast',
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- utilidades

Future<void> playWithPermission(
  BuildContext context,
  Episode episode,
  List<Episode> following,
) async {
  if (!kIsWeb && Platform.isAndroid) {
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

/// Duración corta para la pastilla de play: "43 min", "1 h 2 min".
String pillDuration(Duration? d) {
  if (d == null || d.inSeconds <= 0) return '';
  if (d.inHours > 0) {
    final m = d.inMinutes.remainder(60);
    return m == 0 ? '${d.inHours} h' : '${d.inHours} h $m min';
  }
  return '${d.inMinutes} min';
}

class Artwork extends StatelessWidget {
  const Artwork(this.url, {super.key, this.size = 56, this.radius = 8});
  final String url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final placeholder = AtvLogoMark(size: size, radius: radius);
    if (url.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        // En web muchas portadas no mandan permiso CORS: entonces se
        // muestran como <img> del navegador en vez de fallar.
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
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

/// Pastilla circular de play con duración, como en la referencia.
class PlayPill extends StatelessWidget {
  const PlayPill({
    super.key,
    required this.playing,
    required this.label,
    required this.onPressed,
  });
  final bool playing;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: scheme.outlineVariant, width: 1.3),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                playing ? Icons.pause_circle_filled : Icons.play_circle_outline,
                size: 21,
                color: atvPurple,
              ),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface.withValues(alpha: 0.8),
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

Future<void> toggleDownload(BuildContext context, Episode episode) async {
  if (store.isDownloaded(episode.id)) {
    await store.deleteDownload(episode.id);
    return;
  }
  try {
    await store.download(episode);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No se pudo descargar')));
    }
  }
}

class EpisodeTile extends StatelessWidget {
  const EpisodeTile({
    super.key,
    required this.episode,
    this.following = const [],
    this.showPodcastTitle = true,
    this.headerText,
  });
  final Episode episode;
  final List<Episode> following;
  final bool showPodcastTitle;

  /// Encabezado alternativo (p. ej. la fecha en la ficha del programa).
  final String? headerText;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, handler.uiTick]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final isCurrent = handler.currentEpisode?.id == episode.id;
        final played = store.isPlayed(episode.id);
        final progress = store.progress[episode.id];
        final downloaded = store.isDownloaded(episode.id);
        final downloading = store.downloadProgress[episode.id];
        final inQueue = store.isInQueue(episode.id);
        final header =
            headerText ??
            [
              if (showPodcastTitle) episode.podcastTitle,
              formatDate(episode.publishedAt),
            ].where((s) => s.isNotEmpty).join('  •  ');
        final remaining = (progress != null && progress.inProgress)
            ? (progress.total ?? episode.duration) == null
                  ? null
                  : (progress.total ?? episode.duration)! - progress.position
            : null;
        final pillLabel = remaining != null && remaining > Duration.zero
            ? '${pillDuration(remaining)} restantes'
            : pillDuration(episode.duration);
        return InkWell(
          onTap: () => showEpisodeSheet(context, episode, following),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Artwork(episode.artworkUrl, size: 44, radius: 6),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (header.isNotEmpty)
                        Text(
                          header,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.hintColor,
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        episode.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: played
                              ? theme.hintColor
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (episode.description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          episode.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: theme.hintColor,
                          ),
                        ),
                      ],
                      if (progress != null && progress.inProgress) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: progress.fraction,
                          minHeight: 3,
                          borderRadius: BorderRadius.circular(2),
                          backgroundColor: theme.colorScheme.outlineVariant,
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          PlayPill(
                            playing: isCurrent && handler.playing,
                            label: pillLabel,
                            onPressed: () {
                              if (isCurrent) {
                                handler.playing
                                    ? handler.pause()
                                    : handler.play();
                              } else {
                                playWithPermission(context, episode, following);
                              }
                            },
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: inQueue
                                ? 'En tu cola (toca para quitar)'
                                : 'Añadir a la cola',
                            icon: Icon(
                              inQueue
                                  ? Icons.playlist_add_check
                                  : Icons.playlist_add,
                              size: 23,
                              color: inQueue ? atvPurple : theme.hintColor,
                            ),
                            onPressed: () {
                              if (inQueue) {
                                store.removeFromQueue(episode.id);
                              } else {
                                store.addToQueue(episode);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Añadido a tu cola'),
                                  ),
                                );
                              }
                            },
                          ),
                          if (store.supportsDownloads)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: downloaded
                                  ? 'Descargado (toca para borrar)'
                                  : 'Descargar',
                              icon: downloading != null
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        value: downloading > 0
                                            ? downloading
                                            : null,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : Icon(
                                      downloaded
                                          ? Icons.download_done
                                          : Icons.download_outlined,
                                      size: 22,
                                      color: downloaded
                                          ? atvPurple
                                          : theme.hintColor,
                                    ),
                              onPressed: downloading != null
                                  ? null
                                  : () => toggleDownload(context, episode),
                            ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Más opciones',
                            icon: Icon(
                              Icons.more_vert,
                              size: 22,
                              color: theme.hintColor,
                            ),
                            onPressed: () =>
                                showEpisodeSheet(context, episode, following),
                          ),
                          if (played)
                            Padding(
                              padding: const EdgeInsets.only(left: 2),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle,
                                    size: 16,
                                    color: theme.hintColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Completado',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.hintColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
        final downloaded = store.isDownloaded(episode.id);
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
                              fontWeight: FontWeight.w700,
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
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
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
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 2,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        store.addToQueue(episode);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Añadido a tu cola')),
                        );
                      },
                      icon: const Icon(Icons.playlist_add),
                      label: const Text('A la cola'),
                    ),
                    if (store.supportsDownloads)
                      TextButton.icon(
                        onPressed: () => toggleDownload(context, episode),
                        icon: Icon(
                          downloaded
                              ? Icons.download_done
                              : Icons.download_outlined,
                        ),
                        label: Text(downloaded ? 'Descargado' : 'Descargar'),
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
                    TextButton.icon(
                      onPressed: () => SharePlus.instance.share(
                        ShareParams(
                          text:
                              '${episode.title} — ${episode.podcastTitle}\n'
                              '${episode.audioUrl}',
                          subject: episode.title,
                        ),
                      ),
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Compartir'),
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

// --------------------------------------------------------------- bienvenida

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            children: [
              const Spacer(flex: 3),
              const AtvLogo(scale: 1.05),
              const SizedBox(height: 36),
              Text(
                kIsWeb
                    ? 'Descubre y escucha los podcasts del mundo. '
                          'Suscríbete gratis a tus programas favoritos y '
                          'escúchalos desde el navegador.'
                    : 'Descubre y escucha los podcasts del mundo. '
                          'Suscríbete gratis a tus programas favoritos y descarga '
                          'episodios para escucharlos sin conexión.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15.5,
                  height: 1.5,
                  color: theme.hintColor,
                ),
              ),
              const Spacer(flex: 4),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: store.markWelcomeSeen,
                  child: const Text('EMPEZAR'),
                ),
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- shell

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final titles = ['Inicio', 'Explorar', 'Actividad'];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _TopBar(
              title: titles[_tab],
              showLogo: _tab == 0,
              onAvatar: () => showSettingsSheet(context),
            ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  InicioTab(onExplore: () => setState(() => _tab = 1)),
                  const ExplorarTab(),
                  const ActividadTab(),
                ],
              ),
            ),
            const MiniPlayer(),
          ],
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Inicio',
            ),
            NavigationDestination(
              icon: Icon(Icons.search),
              selectedIcon: Icon(Icons.search),
              label: 'Explorar',
            ),
            NavigationDestination(
              icon: Icon(Icons.list_alt_outlined),
              selectedIcon: Icon(Icons.list_alt),
              label: 'Actividad',
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.showLogo,
    required this.onAvatar,
  });
  final String title;
  final bool showLogo;
  final VoidCallback onAvatar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.cast_outlined, size: 23),
            onPressed: onAvatar,
          ),
          Expanded(
            child: Center(
              child: showLogo
                  ? const AtvLogo(compact: true)
                  : Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
          InkWell(
            customBorder: const CircleBorder(),
            onTap: onAvatar,
            child: const AtvLogoMark(size: 34),
          ),
        ],
      ),
    );
  }
}

void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: AtvLogo(scale: 0.62)),
              const SizedBox(height: 20),
              const Text(
                'Tema',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'system',
                    label: Text('Sistema'),
                    icon: Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment(
                    value: 'light',
                    label: Text('Claro'),
                    icon: Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: 'dark',
                    label: Text('Oscuro'),
                    icon: Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {store.themeMode},
                onSelectionChanged: (s) => store.setThemeMode(s.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: atvPurple.withValues(alpha: 0.16),
                  selectedForegroundColor: atvPurple,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.add_link),
                title: const Text('Añadir podcast por URL RSS'),
                onTap: () {
                  Navigator.pop(context);
                  addPodcastByUrl(context);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.file_upload_outlined),
                title: const Text('Importar suscripciones (OPML)'),
                onTap: () {
                  Navigator.pop(context);
                  importOpml(context);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.file_download_outlined),
                title: const Text('Exportar suscripciones (OPML)'),
                onTap: () {
                  Navigator.pop(context);
                  exportOpml(context);
                },
              ),
              const SizedBox(height: 4),
              Text(
                'ATV Podcast 1.1.0 · Sin cuentas, todo se guarda en tu teléfono.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context).hintColor,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
          color: Theme.of(context).colorScheme.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: fraction,
                minHeight: 2.5,
                backgroundColor: Theme.of(context).dividerColor,
              ),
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
                      Artwork(episode.artworkUrl, size: 44, radius: 6),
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
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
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
                        iconSize: 34,
                        icon: Icon(
                          handler.playing ? Icons.pause : Icons.play_arrow,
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
  const InicioTab({super.key, this.onExplore});
  final VoidCallback? onExplore;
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
        if (store.subscriptions.isEmpty && continuing.isEmpty) {
          return _FavoritesEmpty(onExplore: widget.onExplore);
        }
        return RefreshIndicator(
          color: atvPurple,
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (store.subscriptions.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: store.subscriptions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final p = store.subscriptions[i];
                      return Tooltip(
                        message: p.title,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => openPodcast(context, p),
                          child: Artwork(p.artworkUrl, size: 72, radius: 10),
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

class _FavoritesEmpty extends StatelessWidget {
  const _FavoritesEmpty({this.onExplore});
  final VoidCallback? onExplore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 36),
      child: Column(
        children: [
          const Spacer(flex: 3),
          const AtvLogoMark(size: 92),
          const SizedBox(height: 26),
          const Text(
            'Añade tus favoritos',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Text(
            'Toca Suscribirse en los podcasts que te gusten. Aquí verás '
            'los episodios más recientes de todos tus programas favoritos '
            'en un solo lugar.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              height: 1.5,
              color: theme.hintColor,
            ),
          ),
          const Spacer(flex: 3),
          OutlinedButton(
            onPressed: onExplore,
            style: OutlinedButton.styleFrom(
              foregroundColor: atvPurple,
              side: BorderSide(color: theme.dividerColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            ),
            child: const Text(
              'Explorar programas populares\npara tus favoritos',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 36),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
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
        Icon(icon, size: 48, color: Theme.of(context).hintColor),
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

const _categories = <String, String?>{
  'Para ti': null,
  'Noticias': 'noticias México',
  'Negocios': 'negocios emprendimiento',
  'Artes': 'arte cultura',
  'Comedia': 'comedia',
  'Deportes': 'deportes',
  'Historias': 'historias',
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
  String _category = 'Para ti';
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
      try {
        _top = await catalog.search('podcast México');
      } catch (_) {
        _error = 'Sin conexión. Revisa tu internet e inténtalo de nuevo.';
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _search(String term, {String? category}) async {
    if (term.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      if (category != null) _category = category;
    });
    try {
      _results = await catalog.search(term.trim());
    } catch (_) {
      _error = 'La búsqueda falló. Inténtalo de nuevo.';
      _results = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  void _selectCategory(String name) {
    final term = _categories[name];
    if (term == null) {
      setState(() {
        _category = name;
        _results = null;
        _controller.clear();
      });
    } else {
      _search(term, category: name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = _results ?? _top;
    final isTop = _results == null;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
          child: TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => _search(v),
            decoration: InputDecoration(
              hintText: 'Buscar',
              prefixIcon: Icon(Icons.search, color: theme.hintColor),
              suffixIcon: _results == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => _selectCategory('Para ti'),
                    ),
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 22),
            itemBuilder: (context, i) {
              final name = _categories.keys.elementAt(i);
              final selected = name == _category;
              return InkWell(
                onTap: () => _selectCategory(name),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: selected ? atvPurple : Colors.transparent,
                        width: 2.4,
                      ),
                    ),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? atvPurple : theme.hintColor,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Divider(height: 1, color: theme.dividerColor),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? _EmptyMessage(_error!, icon: Icons.cloud_off)
              : ListView(
                  children: [
                    if (isTop && list.isNotEmpty) ...[
                      const _SectionTitle('Populares y en tendencia'),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 196,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: list.length.clamp(0, 10),
                          separatorBuilder: (_, _) => const SizedBox(width: 14),
                          itemBuilder: (context, i) {
                            final p = list[i];
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => openPodcast(context, p),
                              child: SizedBox(
                                width: 128,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Artwork(
                                      p.artworkUrl,
                                      size: 128,
                                      radius: 12,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      p.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.25,
                                      ),
                                    ),
                                    Text(
                                      p.author,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.hintColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const _SectionTitle('Top programas en México'),
                    ] else
                      _SectionTitle(
                        _category == 'Para ti'
                            ? 'Resultados'
                            : 'Programas de $_category',
                      ),
                    if (list.isEmpty)
                      const _EmptyMessage(
                        'Sin resultados.',
                        icon: Icons.search_off,
                      ),
                    for (var i = 0; i < list.length; i++)
                      _PodcastRow(podcast: list[i], rank: isTop ? i + 1 : null),
                    const SizedBox(height: 24),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PodcastRow extends StatelessWidget {
  const _PodcastRow({required this.podcast, this.rank, this.trailing});
  final Podcast podcast;
  final int? rank;
  final Widget? trailing;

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
                  fontWeight: FontWeight.w700,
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
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [podcast.author, podcast.genre].where((s) => s.isNotEmpty).join(' • '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trailing,
      onTap: () => openPodcast(context, podcast),
    );
  }
}

// --------------------------------------------------------------- Actividad

class ActividadTab extends StatefulWidget {
  const ActividadTab({super.key});
  @override
  State<ActividadTab> createState() => _ActividadTabState();
}

class _ActividadTabState extends State<ActividadTab> {
  int _section = 0;
  static const _sections = [
    'Tu cola',
    'Descargas',
    'Historial',
    'Suscripciones',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _sections.length,
            separatorBuilder: (_, _) => const SizedBox(width: 22),
            itemBuilder: (context, i) {
              final selected = i == _section;
              return InkWell(
                onTap: () => setState(() => _section = i),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: selected ? atvPurple : Colors.transparent,
                        width: 2.4,
                      ),
                    ),
                  ),
                  child: Text(
                    _sections[i],
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? atvPurple : theme.hintColor,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Divider(height: 1, color: theme.dividerColor),
        Expanded(
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) => switch (_section) {
              0 => _queueList(context),
              1 => _downloadsList(context),
              2 => _historyList(context),
              _ => _subscriptionsList(context),
            },
          ),
        ),
      ],
    );
  }

  Widget _queueList(BuildContext context) {
    if (store.queue.isEmpty) {
      return const _EmptyMessage(
        'Tu cola está vacía.\nAñade episodios con el botón de cola y '
        'sonarán uno tras otro.',
        icon: Icons.playlist_play_outlined,
      );
    }
    return ListView(
      children: [
        const SizedBox(height: 6),
        for (final e in store.queue)
          Dismissible(
            key: ValueKey('cola-${e.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              color: atvPurple,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              child: const Icon(Icons.delete_outline, color: Colors.white),
            ),
            onDismissed: (_) => store.removeFromQueue(e.id),
            child: EpisodeTile(episode: e),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _downloadsList(BuildContext context) {
    if (!store.supportsDownloads) {
      return const _EmptyMessage(
        'Las descargas sin conexión están en la app de Android.\n'
        'En la web los episodios se escuchan en línea.',
        icon: Icons.download_outlined,
      );
    }
    final downloads = store.downloadedEpisodes.values.toList();
    if (downloads.isEmpty) {
      return const _EmptyMessage(
        'No tienes descargas.\nDescarga episodios para escucharlos '
        'sin conexión.',
        icon: Icons.download_outlined,
      );
    }
    return ListView(
      children: [
        const SizedBox(height: 6),
        for (final e in downloads) EpisodeTile(episode: e),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _historyList(BuildContext context) {
    final history = store.history;
    if (history.isEmpty) {
      return const _EmptyMessage(
        'Aún no escuchas nada.\nTu historial aparecerá aquí.',
        icon: Icons.history,
      );
    }
    return ListView(
      children: [
        const SizedBox(height: 6),
        for (final p in history) _HistoryRow(progress: p),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _subscriptionsList(BuildContext context) {
    final favorites = store.favoriteEpisodes.values.toList();
    return ListView(
      children: [
        const SizedBox(height: 6),
        if (store.subscriptions.isEmpty)
          const _EmptyMessage(
            'Aún no sigues ningún podcast.',
            icon: Icons.subscriptions_outlined,
          )
        else
          for (final p in store.subscriptions)
            _PodcastRow(
              podcast: p,
              trailing: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                tooltip: 'Cancelar suscripción',
                onPressed: () => store.unsubscribe(p.feedUrl),
              ),
            ),
        if (favorites.isNotEmpty) ...[
          const _SectionTitle('Favoritos'),
          for (final e in favorites) EpisodeTile(episode: e),
        ],
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.add_link),
          title: const Text('Añadir podcast por URL RSS'),
          onTap: () => addPodcastByUrl(context),
        ),
        ListTile(
          leading: const Icon(Icons.file_upload_outlined),
          title: const Text('Importar suscripciones (OPML)'),
          onTap: () => importOpml(context),
        ),
        ListTile(
          leading: const Icon(Icons.file_download_outlined),
          title: const Text('Exportar suscripciones (OPML)'),
          onTap: () => exportOpml(context),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.progress});
  final EpisodeProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = progress.episode;
    final total = progress.total ?? e.duration;
    final remaining = total == null ? null : total - progress.position;
    final status = progress.played
        ? 'Completado'
        : remaining != null && remaining > Duration.zero
        ? '${pillDuration(remaining)} restantes'
        : 'En curso';
    return InkWell(
      onTap: () => showEpisodeSheet(context, e, const []),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Artwork(e.artworkUrl, size: 44, radius: 6),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatDate(progress.updatedAt),
                    style: TextStyle(fontSize: 12.5, color: theme.hintColor),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: progress.played
                          ? theme.hintColor
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        progress.played
                            ? Icons.check_circle
                            : Icons.schedule_outlined,
                        size: 16,
                        color: progress.played ? theme.hintColor : atvPurple,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        status,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.hintColor,
                        ),
                      ),
                      const SizedBox(width: 14),
                      PlayPill(
                        playing:
                            handler.currentEpisode?.id == e.id &&
                            handler.playing,
                        label: pillDuration(e.duration),
                        onPressed: () {
                          if (handler.currentEpisode?.id == e.id) {
                            handler.playing ? handler.pause() : handler.play();
                          } else {
                            playWithPermission(context, e, const []);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Añadir a la cola',
              icon: Icon(Icons.playlist_add, color: theme.hintColor),
              onPressed: () {
                store.addToQueue(e);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Añadido a tu cola')),
                );
              },
            ),
            if (store.supportsDownloads)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: store.isDownloaded(e.id) ? 'Descargado' : 'Descargar',
                icon: Icon(
                  store.isDownloaded(e.id)
                      ? Icons.download_done
                      : Icons.download_outlined,
                  color: store.isDownloaded(e.id) ? atvPurple : theme.hintColor,
                ),
                onPressed: () => toggleDownload(context, e),
              ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- OPML / RSS

Future<void> addPodcastByUrl(BuildContext context) async {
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

Future<void> importOpml(BuildContext context) async {
  final files = await FilePicker.pickFiles(
    dialogTitle: 'Elige tu archivo OPML',
    type: FileType.custom,
    allowedExtensions: ['opml', 'xml'],
  );
  if (files.isEmpty || !context.mounted) return;
  try {
    final String text;
    if (kIsWeb) {
      // En web no hay ruta de archivo: se lee el contenido directo.
      final bytes = await files.first.readAsBytes();
      text = utf8.decode(bytes, allowMalformed: true);
    } else {
      final path = files.first.path;
      if (path == null) throw Exception('sin ruta');
      text = await File(path).readAsString();
    }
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

Future<void> exportOpml(BuildContext context) async {
  if (store.subscriptions.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No tienes suscripciones para exportar')),
    );
    return;
  }
  if (kIsWeb) {
    // En el navegador se baja como archivo a la carpeta de descargas.
    saveFileInBrowser(
      Uint8List.fromList(utf8.encode(buildOpml(store.subscriptions))),
      'atv-podcast-suscripciones.opml',
      'text/x-opml',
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
  bool _oldestFirst = false;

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
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const SizedBox.shrink(),
        actions: [
          IconButton(
            tooltip: 'Compartir programa',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    '${podcast.title} — ${podcast.author}\n'
                    '${podcast.feedUrl}',
                subject: podcast.title,
              ),
            ),
          ),
        ],
      ),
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
                      final episodes = _oldestFirst
                          ? _feed!.episodes.reversed.toList()
                          : _feed!.episodes;
                      return ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        podcast.title,
                                        style: const TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.w700,
                                          height: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        podcast.author,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          color: theme.hintColor,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Row(
                                        children: [
                                          if (subscribed)
                                            OutlinedButton.icon(
                                              onPressed: () => store
                                                  .unsubscribe(podcast.feedUrl),
                                              icon: const Icon(
                                                Icons.check_circle,
                                                size: 19,
                                              ),
                                              label: const Text('Suscrito'),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: atvPurple,
                                                side: BorderSide(
                                                  color: theme.dividerColor,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(24),
                                                ),
                                              ),
                                            )
                                          else
                                            FilledButton.icon(
                                              onPressed: () =>
                                                  store.subscribe(podcast),
                                              icon: const Icon(
                                                Icons.add,
                                                size: 19,
                                              ),
                                              label: const Text('Suscribirse'),
                                            ),
                                          IconButton(
                                            tooltip: 'Compartir',
                                            icon: Icon(
                                              Icons.share_outlined,
                                              color: theme.hintColor,
                                            ),
                                            onPressed: () =>
                                                SharePlus.instance.share(
                                                  ShareParams(
                                                    text:
                                                        '${podcast.title} — '
                                                        '${podcast.author}\n'
                                                        '${podcast.feedUrl}',
                                                    subject: podcast.title,
                                                  ),
                                                ),
                                          ),
                                          if (store.supportsDownloads)
                                            IconButton(
                                              tooltip: 'Descargar episodio más reciente',
                                              icon: Icon(
                                                Icons.download_outlined,
                                                color: theme.hintColor,
                                              ),
                                              onPressed: episodes.isEmpty
                                                  ? null
                                                  : () => toggleDownload(
                                                      context,
                                                      episodes.first,
                                                    ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Artwork(
                                  podcast.artworkUrl,
                                  size: 104,
                                  radius: 10,
                                ),
                              ],
                            ),
                          ),
                          if (podcast.description.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    podcast.description,
                                    maxLines: _expanded ? null : 3,
                                    overflow: _expanded
                                        ? null
                                        : TextOverflow.ellipsis,
                                    style: TextStyle(
                                      height: 1.45,
                                      fontSize: 14,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.85),
                                    ),
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(0, 32),
                                    ),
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
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Episodios disponibles',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: _oldestFirst
                                      ? 'Más antiguos primero'
                                      : 'Más recientes primero',
                                  icon: Icon(
                                    Icons.sort,
                                    color: _oldestFirst
                                        ? atvPurple
                                        : theme.hintColor,
                                  ),
                                  onPressed: () => setState(
                                    () => _oldestFirst = !_oldestFirst,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (var i = 0; i < episodes.length; i++)
                            EpisodeTile(
                              episode: episodes[i],
                              following: episodes.sublist(
                                (i + 1).clamp(0, episodes.length),
                              ),
                              showPodcastTitle: false,
                              headerText: formatDate(episodes[i].publishedAt),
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
        title: const AtvLogo(compact: true),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: handler.uiTick,
            builder: (context, _, _) {
              final episode = handler.currentEpisode;
              return IconButton(
                tooltip: 'Más opciones',
                icon: const Icon(Icons.more_vert),
                onPressed: episode == null
                    ? null
                    : () => showEpisodeSheet(context, episode, const []),
              );
            },
          ),
        ],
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
          final theme = Theme.of(context);
          return ListenableBuilder(
            listenable: store,
            builder: (context, _) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    const Spacer(),
                    Artwork(
                      episode.artworkUrl,
                      size: MediaQuery.of(context).size.width * 0.74,
                      radius: 12,
                    ),
                    const SizedBox(height: 30),
                    Text(
                      episode.title,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      episode.podcastTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.hintColor),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          iconSize: 38,
                          icon: const Icon(Icons.replay_10),
                          onPressed: handler.rewind,
                        ),
                        const SizedBox(width: 22),
                        Material(
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: Ink(
                            decoration: const BoxDecoration(
                              gradient: atvGradient,
                              shape: BoxShape.circle,
                            ),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => handler.playing
                                  ? handler.pause()
                                  : handler.play(),
                              child: SizedBox(
                                width: 72,
                                height: 72,
                                child: Icon(
                                  handler.playing
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                  size: 40,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 22),
                        IconButton(
                          iconSize: 38,
                          icon: const Icon(Icons.forward_30),
                          onPressed: handler.fastForward,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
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
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.hintColor,
                          ),
                        ),
                        Text(
                          '-${formatClock(total - position)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.hintColor,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Tu cola',
                          icon: const Icon(Icons.playlist_play_outlined),
                          onPressed: () => _queueSheet(context),
                        ),
                        IconButton(
                          tooltip: 'Temporizador de apagado',
                          icon: Icon(
                            Icons.bedtime_outlined,
                            color: handler.sleepEndsAt != null
                                ? atvPurple
                                : null,
                          ),
                          onPressed: () => _sleepSheet(context),
                        ),
                        TextButton(
                          onPressed: () => _speedSheet(context),
                          child: Text(
                            '${handler.speed}x',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (store.supportsDownloads)
                          IconButton(
                            tooltip: store.isDownloaded(episode.id)
                                ? 'Descargado'
                                : 'Descargar',
                            icon: Icon(
                              store.isDownloaded(episode.id)
                                  ? Icons.download_done
                                  : Icons.download_outlined,
                              color: store.isDownloaded(episode.id)
                                  ? atvPurple
                                  : null,
                            ),
                            onPressed: () => toggleDownload(context, episode),
                          ),
                        IconButton(
                          tooltip: 'Notas del episodio',
                          icon: const Icon(Icons.notes_outlined),
                          onPressed: () =>
                              showEpisodeSheet(context, episode, const []),
                        ),
                      ],
                    ),
                    if (handler.upNext.isNotEmpty || store.queue.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 10),
                        child: Text(
                          'Siguiente: ${(store.queue.isNotEmpty ? store.queue.first : handler.upNext.first).title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.hintColor,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _queueSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Tu cola',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            if (store.queue.isEmpty && handler.upNext.isEmpty)
              const _EmptyMessage(
                'No hay episodios en cola.',
                icon: Icons.playlist_play_outlined,
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in [...store.queue, ...handler.upNext])
                      ListTile(
                        leading: Artwork(e.artworkUrl, size: 44, radius: 6),
                        title: Text(
                          e.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(e.podcastTitle),
                        onTap: () {
                          Navigator.pop(context);
                          playWithPermission(context, e, const []);
                        },
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  void _speedSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Velocidad de reproducción')),
            for (final s in [0.5, 0.8, 1.0, 1.2, 1.5, 1.8, 2.0, 2.5, 3.0])
              ListTile(
                title: Text('${s}x'),
                trailing: handler.speed == s
                    ? const Icon(Icons.check, color: atvPurple)
                    : null,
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
      showDragHandle: true,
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
                  ? const Icon(Icons.check, color: atvPurple)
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
