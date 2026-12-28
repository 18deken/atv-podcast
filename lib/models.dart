/// Modelos de datos de ATV Podcast.
library;

class Podcast {
  const Podcast({
    required this.feedUrl,
    required this.title,
    this.author = '',
    this.artworkUrl = '',
    this.description = '',
    this.genre = '',
    this.itunesId,
  });

  final String feedUrl;
  final String title;
  final String author;
  final String artworkUrl;
  final String description;
  final String genre;
  final int? itunesId;

  Podcast copyWith({
    String? feedUrl,
    String? title,
    String? author,
    String? artworkUrl,
    String? description,
    String? genre,
    int? itunesId,
  }) => Podcast(
    feedUrl: feedUrl ?? this.feedUrl,
    title: title ?? this.title,
    author: author ?? this.author,
    artworkUrl: artworkUrl ?? this.artworkUrl,
    description: description ?? this.description,
    genre: genre ?? this.genre,
    itunesId: itunesId ?? this.itunesId,
  );

  Map<String, dynamic> toJson() => {
    'feedUrl': feedUrl,
    'title': title,
    'author': author,
    'artworkUrl': artworkUrl,
    'description': description,
    'genre': genre,
    'itunesId': itunesId,
  };

  factory Podcast.fromJson(Map<String, dynamic> j) => Podcast(
    feedUrl: j['feedUrl'] as String? ?? '',
    title: j['title'] as String? ?? 'Sin título',
    author: j['author'] as String? ?? '',
    artworkUrl: j['artworkUrl'] as String? ?? '',
    description: j['description'] as String? ?? '',
    genre: j['genre'] as String? ?? '',
    itunesId: (j['itunesId'] as num?)?.toInt(),
  );

  /// Resultado de la iTunes Search API.
  factory Podcast.fromItunes(Map<String, dynamic> j) => Podcast(
    feedUrl: j['feedUrl'] as String? ?? '',
    title: (j['collectionName'] ?? j['trackName']) as String? ?? 'Sin título',
    author: j['artistName'] as String? ?? '',
    artworkUrl: (j['artworkUrl600'] ?? j['artworkUrl100'] ?? '') as String,
    genre: j['primaryGenreName'] as String? ?? '',
    itunesId: (j['collectionId'] as num?)?.toInt(),
  );

  /// Resultado del chart "Top programas" de Apple (sin feedUrl; se resuelve
  /// con lookup por id al abrir la ficha).
  factory Podcast.fromChart(Map<String, dynamic> j) {
    final genres = j['genres'] as List<dynamic>? ?? const [];
    return Podcast(
      feedUrl: '',
      title: j['name'] as String? ?? 'Sin título',
      author: j['artistName'] as String? ?? '',
      artworkUrl: j['artworkUrl100'] as String? ?? '',
      genre: genres.isEmpty
          ? ''
          : (genres.first as Map<String, dynamic>)['name'] as String? ?? '',
      itunesId: int.tryParse(j['id']?.toString() ?? ''),
    );
  }
}

class Episode {
  const Episode({
    required this.id,
    required this.feedUrl,
    required this.podcastTitle,
    required this.title,
    required this.audioUrl,
    this.description = '',
    this.artworkUrl = '',
    this.publishedAt,
    this.duration,
  });

  /// GUID del feed o, si falta, la URL del audio.
  final String id;
  final String feedUrl;
  final String podcastTitle;
  final String title;
  final String audioUrl;
  final String description;
  final String artworkUrl;
  final DateTime? publishedAt;
  final Duration? duration;

  Map<String, dynamic> toJson() => {
    'id': id,
    'feedUrl': feedUrl,
    'podcastTitle': podcastTitle,
    'title': title,
    'audioUrl': audioUrl,
    'description': description,
    'artworkUrl': artworkUrl,
    'publishedAt': publishedAt?.toIso8601String(),
    'durationSec': duration?.inSeconds,
  };

  factory Episode.fromJson(Map<String, dynamic> j) => Episode(
    id: j['id'] as String? ?? '',
    feedUrl: j['feedUrl'] as String? ?? '',
    podcastTitle: j['podcastTitle'] as String? ?? '',
    title: j['title'] as String? ?? 'Sin título',
    audioUrl: j['audioUrl'] as String? ?? '',
    description: j['description'] as String? ?? '',
    artworkUrl: j['artworkUrl'] as String? ?? '',
    publishedAt: DateTime.tryParse(j['publishedAt'] as String? ?? ''),
    duration: j['durationSec'] == null
        ? null
        : Duration(seconds: (j['durationSec'] as num).toInt()),
  );
}

/// Progreso de escucha de un episodio.
class EpisodeProgress {
  const EpisodeProgress({
    required this.episode,
    required this.position,
    this.total,
    this.played = false,
    required this.updatedAt,
  });

  final Episode episode;
  final Duration position;
  final Duration? total;
  final bool played;
  final DateTime updatedAt;

  double get fraction {
    final t = total ?? episode.duration;
    if (t == null || t.inSeconds == 0) return 0;
    return (position.inSeconds / t.inSeconds).clamp(0.0, 1.0);
  }

  bool get inProgress => !played && position.inSeconds > 5 && fraction < 0.97;

  Map<String, dynamic> toJson() => {
    'episode': episode.toJson(),
    'positionSec': position.inSeconds,
    'totalSec': total?.inSeconds,
    'played': played,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory EpisodeProgress.fromJson(Map<String, dynamic> j) => EpisodeProgress(
    episode: Episode.fromJson((j['episode'] as Map).cast<String, dynamic>()),
    position: Duration(seconds: (j['positionSec'] as num?)?.toInt() ?? 0),
    total: j['totalSec'] == null
        ? null
        : Duration(seconds: (j['totalSec'] as num).toInt()),
    played: j['played'] as bool? ?? false,
    updatedAt:
        DateTime.tryParse(j['updatedAt'] as String? ?? '') ?? DateTime(2000),
  );
}
