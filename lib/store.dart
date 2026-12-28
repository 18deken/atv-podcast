/// Persistencia local (JSON) y descargas offline.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'models.dart';

Map<String, dynamic> _asMap(Object? value) =>
    (value as Map).cast<String, dynamic>();

class PodcastStore extends ChangeNotifier {
  PodcastStore({Directory? baseDir}) : _baseDirOverride = baseDir;
  final Directory? _baseDirOverride;

  final List<Podcast> subscriptions = [];
  final Map<String, EpisodeProgress> progress = {};
  final Set<String> favoriteIds = {};
  final Map<String, Episode> favoriteEpisodes = {};
  final List<Episode> queue = [];

  /// episodeId -> ruta local del archivo descargado.
  final Map<String, String> downloads = {};
  final Map<String, Episode> downloadedEpisodes = {};

  /// episodeId -> fracción descargada (0..1) mientras descarga.
  final Map<String, double> downloadProgress = {};

  bool loaded = false;
  Directory? _base;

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

  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) {
        welcomeSeen = false;
      } else {
        final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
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
              (k, v) => MapEntry(k, v as String),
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
        // Descargas cuyo archivo ya no existe se descartan.
        downloads.removeWhere((id, path) => !File(path).existsSync());
        downloadedEpisodes.removeWhere((id, _) => !downloads.containsKey(id));
      }
    } catch (_) {
      // Archivo corrupto: se empieza de cero sin tronar la app.
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _saveChain = Future.value();

  /// Escrituras serializadas: cambios seguidos no se pisan entre sí.
  Future<void> _save() {
    _saveChain = _saveChain.then((_) => _writeFile());
    return _saveChain;
  }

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
    final f = await _file();
    await f.writeAsString(jsonEncode(data));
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
  String? localPath(String episodeId) => downloads[episodeId];

  String _safeName(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').hashCode.abs().toString();

  Future<void> download(Episode episode) async {
    if (isDownloaded(episode.id) || downloadProgress.containsKey(episode.id)) {
      return;
    }
    downloadProgress[episode.id] = 0;
    notifyListeners();
    try {
      final dir = Directory('${(await _dir()).path}/descargas');
      await dir.create(recursive: true);
      final ext = episode.audioUrl.split('?').first.split('.').last;
      final safeExt = ext.length <= 4 ? ext : 'mp3';
      final file = File('${dir.path}/${_safeName(episode.id)}.$safeExt');
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(episode.audioUrl))
          ..headers['User-Agent'] = 'ATVPodcast/1.1';
        final res = await client.send(req);
        if (res.statusCode != 200) {
          throw Exception('Descarga falló (${res.statusCode})');
        }
        final total = res.contentLength ?? 0;
        var received = 0;
        final sink = file.openWrite();
        await for (final chunk in res.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            downloadProgress[episode.id] = received / total;
            notifyListeners();
          }
        }
        await sink.close();
      } finally {
        client.close();
      }
      downloads[episode.id] = file.path;
      downloadedEpisodes[episode.id] = episode;
    } finally {
      downloadProgress.remove(episode.id);
      _changed();
    }
  }

  Future<void> deleteDownload(String episodeId) async {
    final path = downloads.remove(episodeId);
    downloadedEpisodes.remove(episodeId);
    if (path != null) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
    _changed();
  }
}
