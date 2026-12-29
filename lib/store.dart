/// Persistencia local (JSON) y descargas offline.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'web/platform.dart';

Map<String, dynamic> _asMap(Object? value) =>
    (value as Map).cast<String, dynamic>();

class PodcastStore extends ChangeNotifier {
  PodcastStore({Directory? baseDir, http.Client Function()? httpClient})
    : _baseDirOverride = baseDir,
      _httpClient = httpClient ?? http.Client.new;
  final Directory? _baseDirOverride;
  final http.Client Function() _httpClient;

  final List<Podcast> subscriptions = [];
  final Map<String, EpisodeProgress> progress = {};
  final Set<String> favoriteIds = {};
  final Map<String, Episode> favoriteEpisodes = {};
  final List<Episode> queue = [];

  /// episodeId -> nombre del archivo descargado dentro de `descargas/`.
  /// Se guarda solo el nombre (no la ruta absoluta): en iOS la carpeta
  /// de la app cambia de ruta al actualizarla.
  final Map<String, String> downloads = {};
  final Map<String, Episode> downloadedEpisodes = {};

  /// episodeId -> fracción descargada (0..1) mientras descarga.
  final Map<String, double> downloadProgress = {};

  bool loaded = false;
  Directory? _base;

  /// Clave de localStorage donde la versión web guarda lo mismo que el
  /// teléfono guarda en atv_podcast.json.
  static const webStorageKey = 'atv_podcast';

  /// En el navegador no hay carpeta propia para guardar audios, así que
  /// las descargas offline solo existen en la app del teléfono.
  bool get supportsDownloads => !kIsWeb;

  /// Tema elegido: 'system' | 'light' | 'dark' (persistente).
  String themeMode = 'system';

  /// Pantalla de bienvenida ya vista. Por defecto true para no
  /// interrumpir a quien ya usaba la app; load() lo pone en false
  /// solo cuando no existe archivo previo (primera instalación).
  bool welcomeSeen = true;

  Future<Directory> _dir() async {
    if (_base != null) return _base!;
    _base = _baseDirOverride ?? await getApplicationDocumentsDirectory();
    return _base!;
  }

  Future<File> _file() async => File('${(await _dir()).path}/atv_podcast.json');

  Future<Directory> _downloadsDir() async =>
      Directory('${(await _dir()).path}/descargas');

  /// Ruta completa de un archivo descargado a partir de su nombre.
  String? _downloadPath(String fileName) {
    final base = _base;
    if (base == null) return null;
    return '${base.path}/descargas/$fileName';
  }

  /// Último segmento de una ruta (acepta rutas absolutas guardadas por
  /// versiones anteriores).
  static String _baseName(String path) {
    final parts = path.split(RegExp(r'[/\\]')).where((p) => p.isNotEmpty);
    return parts.isEmpty ? path : parts.last;
  }

  /// Contenido guardado: en web viene de localStorage y en el teléfono
  /// del archivo JSON. null = primera vez (no hay nada guardado).
  Future<String?> _readSaved() async {
    if (kIsWeb) return readSaved(webStorageKey);
    final f = await _file();
    if (!await f.exists()) return null;
    return f.readAsString();
  }

  Future<void> load() async {
    try {
      final saved = await _readSaved();
      if (saved == null) {
        welcomeSeen = false;
      } else {
        final data = jsonDecode(saved) as Map<String, dynamic>;
        themeMode = data['themeMode'] as String? ?? 'system';
        welcomeSeen = data['welcomeSeen'] as bool? ?? true;
        subscriptions
          ..clear()
          ..addAll([
            for (final j in (data['subscriptions'] as List<dynamic>? ?? []))
              Podcast.fromJson(_asMap(j)),
          ]);
        progress
          ..clear()
          ..addEntries([
            for (final j in (data['progress'] as List<dynamic>? ?? []))
              MapEntry(
                EpisodeProgress.fromJson(_asMap(j)).episode.id,
                EpisodeProgress.fromJson(_asMap(j)),
              ),
          ]);
        favoriteEpisodes
          ..clear()
          ..addEntries([
            for (final j in (data['favorites'] as List<dynamic>? ?? []))
              MapEntry(
                Episode.fromJson(_asMap(j)).id,
                Episode.fromJson(_asMap(j)),
              ),
          ]);
        favoriteIds
          ..clear()
          ..addAll(favoriteEpisodes.keys);
        queue
          ..clear()
          ..addAll([
            for (final j in (data['queue'] as List<dynamic>? ?? []))
              Episode.fromJson(_asMap(j)),
          ]);
        downloads
          ..clear()
          ..addAll(
            (data['downloads'] as Map<String, dynamic>? ?? {}).map(
              // Versiones anteriores guardaban la ruta absoluta.
              (k, v) => MapEntry(k, _baseName(v as String)),
            ),
          );
        downloadedEpisodes
          ..clear()
          ..addEntries([
            for (final j
                in (data['downloadedEpisodes'] as List<dynamic>? ?? []))
              MapEntry(
                Episode.fromJson(_asMap(j)).id,
                Episode.fromJson(_asMap(j)),
              ),
          ]);
        // Descargas cuyo archivo ya no existe se descartan (en web no
        // hay descargas).
        downloads.removeWhere(
          (id, name) => kIsWeb || !File(_downloadPath(name)!).existsSync(),
        );
        downloadedEpisodes.removeWhere((id, _) => !downloads.containsKey(id));
      }
    } catch (e) {
      // Archivo corrupto: se aparta (para no pisarlo con datos vacíos)
      // y se empieza de cero sin tronar la app.
      debugPrint('No se pudo leer atv_podcast.json: $e');
      if (kIsWeb) {
        writeSaved('$webStorageKey.corrupto', readSaved(webStorageKey) ?? '');
        loaded = true;
        notifyListeners();
        return;
      }
      try {
        final f = await _file();
        if (await f.exists()) {
          await f.rename('${f.path}.corrupto');
        }
      } catch (_) {}
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _saveChain = Future.value();

  /// Escrituras serializadas: cambios seguidos no se pisan entre sí.
  /// Si una escritura falla, el error se registra y la cadena sigue
  /// sana para que los siguientes cambios sí se guarden.
  Future<void> _save() {
    return _saveChain = _saveChain.then((_) => _writeFile()).catchError((
      Object e,
    ) {
      debugPrint('No se pudo guardar atv_podcast.json: $e');
    });
  }

  /// Espera a que terminen las escrituras pendientes.
  @visibleForTesting
  Future<void> flush() => _saveChain;

  Future<void> _writeFile() async {
    final data = {
      'themeMode': themeMode,
      'welcomeSeen': welcomeSeen,
      'subscriptions': [for (final p in subscriptions) p.toJson()],
      'progress': [for (final p in progress.values) p.toJson()],
      'favorites': [for (final e in favoriteEpisodes.values) e.toJson()],
      'queue': [for (final e in queue) e.toJson()],
      'downloads': downloads,
      'downloadedEpisodes': [
        for (final e in downloadedEpisodes.values) e.toJson(),
      ],
    };
    if (kIsWeb) {
      writeSaved(webStorageKey, jsonEncode(data));
      return;
    }
    // Escritura atómica: primero a un temporal y luego se renombra
    // encima, así un cierre a medias nunca deja el JSON corrupto.
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(f.path);
  }

  void _changed() {
    notifyListeners();
    _save();
  }

  // ---------------------------------------------------------- ajustes
  void setThemeMode(String mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    _changed();
  }

  void markWelcomeSeen() {
    if (welcomeSeen) return;
    welcomeSeen = true;
    _changed();
  }

  /// Historial de escucha, lo más reciente primero.
  List<EpisodeProgress> get history {
    final list = progress.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  bool isInQueue(String episodeId) => queue.any((e) => e.id == episodeId);

  // ---------------------------------------------------------- suscripciones
  bool isSubscribed(String feedUrl) =>
      subscriptions.any((p) => p.feedUrl == feedUrl);

  void subscribe(Podcast podcast) {
    if (podcast.feedUrl.isEmpty || isSubscribed(podcast.feedUrl)) return;
    subscriptions.add(podcast);
    _changed();
  }

  void unsubscribe(String feedUrl) {
    subscriptions.removeWhere((p) => p.feedUrl == feedUrl);
    _changed();
  }

  // ---------------------------------------------------------- progreso
  List<EpisodeProgress> get continueListening {
    final list = progress.values.where((p) => p.inProgress).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  bool isPlayed(String episodeId) => progress[episodeId]?.played ?? false;

  void saveProgress(
    Episode episode,
    Duration position,
    Duration? total, {
    bool? played,
  }) {
    final prev = progress[episode.id];
    final done =
        played ??
        (total != null &&
            total.inSeconds > 0 &&
            position.inSeconds >= total.inSeconds - 15);
    progress[episode.id] = EpisodeProgress(
      episode: episode,
      position: done ? Duration.zero : position,
      total: total ?? prev?.total,
      played: done,
      updatedAt: DateTime.now(),
    );
    _changed();
  }

  void markPlayed(Episode episode, bool played) {
    final prev = progress[episode.id];
    progress[episode.id] = EpisodeProgress(
      episode: episode,
      position: played ? Duration.zero : (prev?.position ?? Duration.zero),
      total: prev?.total,
      played: played,
      updatedAt: DateTime.now(),
    );
    _changed();
  }

  // ---------------------------------------------------------- favoritos/cola
  bool isFavorite(String episodeId) => favoriteIds.contains(episodeId);

  void toggleFavorite(Episode episode) {
    if (favoriteIds.contains(episode.id)) {
      favoriteIds.remove(episode.id);
      favoriteEpisodes.remove(episode.id);
    } else {
      favoriteIds.add(episode.id);
      favoriteEpisodes[episode.id] = episode;
    }
    _changed();
  }

  void addToQueue(Episode episode) {
    if (queue.any((e) => e.id == episode.id)) return;
    queue.add(episode);
    _changed();
  }

  void removeFromQueue(String episodeId) {
    queue.removeWhere((e) => e.id == episodeId);
    _changed();
  }

  Episode? popQueue() {
    if (queue.isEmpty) return null;
    final e = queue.removeAt(0);
    _changed();
    return e;
  }

  // ---------------------------------------------------------- descargas
  bool isDownloaded(String episodeId) => downloads.containsKey(episodeId);

  /// Ruta completa del audio descargado, o null si no está descargado.
  String? localPath(String episodeId) {
    final name = downloads[episodeId];
    return name == null ? null : _downloadPath(name);
  }

  /// Nombre de archivo estable para un episodio: un prefijo legible y un
  /// hash FNV-1a de 64 bits (dos de 32), igual en cada ejecución. El
  /// `hashCode` de Dart no sirve: puede repetirse y cambiar entre versiones.
  @visibleForTesting
  static String downloadFileName(String id, String audioUrl) {
    final prefix = id
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final short = prefix.length > 40
        ? prefix.substring(prefix.length - 40)
        : prefix;
    final bytes = utf8.encode(id);
    int fnv(int seed) {
      var h = seed;
      for (final b in bytes) {
        h ^= b;
        h = (h * 0x01000193) & 0xffffffff;
      }
      return h;
    }

    final hash =
        fnv(0x811c9dc5).toRadixString(16).padLeft(8, '0') +
        fnv(0x050c5d1f).toRadixString(16).padLeft(8, '0');
    var ext = 'mp3';
    final segments = Uri.tryParse(audioUrl)?.pathSegments ?? const <String>[];
    if (segments.isNotEmpty && segments.last.contains('.')) {
      final candidate = segments.last.split('.').last.toLowerCase();
      if (RegExp(r'^[a-z0-9]{2,4}$').hasMatch(candidate)) ext = candidate;
    }
    return '${short.isEmpty ? 'episodio' : short}_$hash.$ext';
  }

  Future<void> download(Episode episode) async {
    if (!supportsDownloads) {
      throw UnsupportedError('Las descargas son solo para la app del teléfono');
    }
    if (isDownloaded(episode.id) || downloadProgress.containsKey(episode.id)) {
      return;
    }
    downloadProgress[episode.id] = 0;
    notifyListeners();
    try {
      final dir = await _downloadsDir();
      await dir.create(recursive: true);
      final name = downloadFileName(episode.id, episode.audioUrl);
      final file = File('${dir.path}/$name');
      // Se descarga a un .part y solo se renombra al terminar completo.
      final part = File('${file.path}.part');
      final client = _httpClient();
      IOSink? sink;
      var ok = false;
      try {
        final req = http.Request('GET', Uri.parse(episode.audioUrl))
          ..headers['User-Agent'] = 'ATVPodcast/1.5';
        final res = await client.send(req);
        if (res.statusCode != 200) {
          throw Exception('Descarga falló (${res.statusCode})');
        }
        final total = res.contentLength ?? 0;
        var received = 0;
        sink = part.openWrite();
        await for (final chunk in res.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            downloadProgress[episode.id] = received / total;
            notifyListeners();
          }
        }
        await sink.flush();
        await sink.close();
        sink = null;
        if (total > 0 && received < total) {
          throw Exception('Descarga incompleta ($received de $total bytes)');
        }
        await part.rename(file.path);
        ok = true;
      } finally {
        if (sink != null) {
          try {
            await sink.close();
          } catch (_) {}
        }
        client.close();
        if (!ok) {
          try {
            if (await part.exists()) await part.delete();
          } catch (_) {}
        }
      }
      downloads[episode.id] = name;
      downloadedEpisodes[episode.id] = episode;
    } finally {
      downloadProgress.remove(episode.id);
      _changed();
    }
  }

  Future<void> deleteDownload(String episodeId) async {
    final path = localPath(episodeId);
    downloads.remove(episodeId);
    downloadedEpisodes.remove(episodeId);
    if (path != null) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
    _changed();
  }
}
