/// Catálogo (iTunes + chart de Apple), parser RSS y OPML.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'models.dart';
import 'web/proxy.dart';

const _ua = {'User-Agent': 'ATVPodcast/1.5 (Android/iOS)'};

class CatalogService {
  CatalogService([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  /// GET con el desvío de la web: en el teléfono pide directo. En web,
  /// con [directFirst] (APIs de Apple) prueba primero directo desde el
  /// navegador, porque Apple limita las peticiones que llegan desde
  /// Cloudflare; si el navegador no puede (CORS), usa /api/fetch.
  Future<http.Response> _get(Uri uri, {bool directFirst = false}) async {
    if (!kIsWeb) return _client.get(uri, headers: _ua);
    if (directFirst) {
      try {
        final res = await _client.get(uri);
        if (res.statusCode == 200) return res;
      } catch (_) {
        // Sin permiso CORS o sin red: se intenta por el Worker.
      }
    }
    return _client.get(viaWebProxy(uri));
  }

  Future<List<Podcast>> search(String term, {int limit = 30}) async {
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': term,
      'country': 'MX',
      'media': 'podcast',
      'entity': 'podcast',
      'limit': '$limit',
    });
    final res = await _get(uri, directFirst: true);
    if (res.statusCode != 200) {
      throw Exception('La búsqueda falló (${res.statusCode})');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return [
      for (final r in (data['results'] as List<dynamic>? ?? const []))
        if ((r as Map<String, dynamic>)['feedUrl'] != null)
          Podcast.fromItunes(r),
    ];
  }

  /// Top programas en México (chart público de Apple).
  Future<List<Podcast>> topMexico({int limit = 25}) async {
    final uri = Uri.parse(
      'https://rss.marketingtools.apple.com/api/v2/mx/podcasts/top/$limit/podcasts.json',
    );
    final res = await _get(uri, directFirst: true);
    if (res.statusCode != 200) {
      throw Exception('No se pudo cargar el top (${res.statusCode})');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final results =
        ((data['feed'] as Map<String, dynamic>?)?['results']
            as List<dynamic>?) ??
        const [];
    return [
      for (final r in results)
        Podcast.fromChart((r as Map).cast<String, dynamic>()),
    ];
  }

  /// Resuelve el feedUrl de un podcast del chart vía lookup de iTunes.
  Future<Podcast> resolveFeed(Podcast podcast) async {
    if (podcast.feedUrl.isNotEmpty || podcast.itunesId == null) return podcast;
    final uri = Uri.https('itunes.apple.com', '/lookup', {
      'id': '${podcast.itunesId}',
      'country': 'MX',
    });
    final res = await _get(uri, directFirst: true);
    if (res.statusCode != 200) throw Exception('No se encontró el programa');
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final results = data['results'] as List<dynamic>? ?? const [];
    if (results.isEmpty) throw Exception('No se encontró el programa');
    final found = Podcast.fromItunes(
      (results.first as Map).cast<String, dynamic>(),
    );
    return found.copyWith(
      artworkUrl: found.artworkUrl.isNotEmpty
          ? found.artworkUrl
          : podcast.artworkUrl,
      genre: found.genre.isNotEmpty ? found.genre : podcast.genre,
    );
  }

  Future<String> fetchFeedXml(String feedUrl) async {
    final res = await _get(Uri.parse(feedUrl));
    if (res.statusCode != 200) {
      throw Exception('El feed respondió ${res.statusCode}');
    }
    return utf8.decode(res.bodyBytes, allowMalformed: true);
  }
}

/// Resultado de parsear un feed RSS: datos del programa + episodios.
class ParsedFeed {
  const ParsedFeed(this.podcast, this.episodes);
  final Podcast podcast;
  final List<Episode> episodes;
}

String _text(XmlElement parent, String local) {
  for (final e in parent.childElements) {
    if (e.name.local == local) return e.innerText.trim();
  }
  return '';
}

String _attr(XmlElement parent, String local, String attr) {
  for (final e in parent.childElements) {
    if (e.name.local == local) {
      final v = e.getAttribute(attr);
      if (v != null && v.isNotEmpty) return v;
    }
  }
  return '';
}

const _namedEntities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'hellip': '…',
  'mdash': '—',
  'ndash': '–',
  'lsquo': '‘',
  'rsquo': '’',
  'ldquo': '“',
  'rdquo': '”',
  'laquo': '«',
  'raquo': '»',
  'iexcl': '¡',
  'iquest': '¿',
  'copy': '©',
  'reg': '®',
  'aacute': 'á',
  'eacute': 'é',
  'iacute': 'í',
  'oacute': 'ó',
  'uacute': 'ú',
  'ntilde': 'ñ',
  'uuml': 'ü',
  'Aacute': 'Á',
  'Eacute': 'É',
  'Iacute': 'Í',
  'Oacute': 'Ó',
  'Uacute': 'Ú',
  'Ntilde': 'Ñ',
  'Uuml': 'Ü',
};

/// Decodifica entidades HTML en una sola pasada (así `&amp;#39;` queda
/// como `&#39;` y no se decodifica dos veces): nombradas, decimales
/// (`&#39;`) y hexadecimales (`&#x27;`). Las desconocidas se dejan igual.
String decodeHtmlEntities(String input) => input.replaceAllMapped(
  RegExp(r'&(#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);'),
  (m) {
    final body = m.group(1)!;
    if (body.startsWith('#')) {
      final hex = body.length > 1 && (body[1] == 'x' || body[1] == 'X');
      final code = int.tryParse(
        hex ? body.substring(2) : body.substring(1),
        radix: hex ? 16 : 10,
      );
      if (code == null ||
          code <= 0 ||
          code > 0x10FFFF ||
          (code >= 0xD800 && code <= 0xDFFF)) {
        return m.group(0)!;
      }
      return String.fromCharCode(code);
    }
    return _namedEntities[body] ?? m.group(0)!;
  },
);

/// Quita etiquetas HTML y decodifica entidades.
String stripHtml(String input) {
  final s = input
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  return decodeHtmlEntities(s).replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// Duración iTunes: segundos, mm:ss o hh:mm:ss.
Duration? parseItunesDuration(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final parts = s.split(':');
  try {
    if (parts.length == 1) return Duration(seconds: double.parse(s).round());
    var total = 0;
    for (final p in parts) {
      total = total * 60 + double.parse(p).round();
    }
    return Duration(seconds: total);
  } catch (_) {
    return null;
  }
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

/// Zonas con nombre que aparecen en feeds RFC 822 (horas respecto a UTC).
const _zones = {
  'GMT': 0,
  'UT': 0,
  'UTC': 0,
  'Z': 0,
  'EST': -5,
  'EDT': -4,
  'CST': -6,
  'CDT': -5,
  'MST': -7,
  'MDT': -6,
  'PST': -8,
  'PDT': -7,
};

/// Fecha RFC 822 de RSS ("Mon, 02 Jan 2026 10:00:00 -0600") o ISO 8601.
/// Respeta la zona horaria del feed y devuelve la hora local del equipo.
DateTime? parseFeedDate(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.toLocal();
  final m = RegExp(
    r'(\d{1,2})\s+([A-Za-z]{3})[a-z]*\.?\s+(\d{2,4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?'
    r'(?:\s*([+-])(\d{2}):?(\d{2})|\s*([A-Za-z]{1,5})\b)?',
  ).firstMatch(s);
  if (m == null) return null;
  final month = _months[m.group(2)!.toLowerCase()];
  if (month == null) return null;
  var year = int.parse(m.group(3)!);
  if (year < 100) year += year < 70 ? 2000 : 1900;
  final utc = DateTime.utc(
    year,
    month,
    int.parse(m.group(1)!),
    int.parse(m.group(4)!),
    int.parse(m.group(5)!),
    int.parse(m.group(6) ?? '0'),
  );
  // Desfase de la zona: "-0600" significa 6 h detrás de UTC, así que la
  // hora UTC real es la hora escrita + 6 h.
  var offset = Duration.zero;
  if (m.group(7) != null) {
    final sign = m.group(7) == '-' ? -1 : 1;
    offset =
        Duration(
          hours: int.parse(m.group(8)!),
          minutes: int.parse(m.group(9)!),
        ) *
        sign;
  } else if (m.group(10) != null) {
    final hours = _zones[m.group(10)!.toUpperCase()];
    if (hours != null) offset = Duration(hours: hours);
  }
  return utc.subtract(offset).toLocal();
}

ParsedFeed parseRssFeed(String xmlText, {required String feedUrl}) {
  final doc = XmlDocument.parse(xmlText);
  XmlElement? channel;
  for (final e in doc.descendants.whereType<XmlElement>()) {
    if (e.name.local == 'channel' || e.name.local == 'feed') {
      channel = e;
      break;
    }
  }
  if (channel == null) throw const FormatException('No es un feed de podcast');

  final title = _text(channel, 'title');
  var artwork = _attr(channel, 'image', 'href');
  if (artwork.isEmpty) {
    for (final e in channel.childElements) {
      if (e.name.local == 'image') artwork = _text(e, 'url');
    }
  }
  final podcast = Podcast(
    feedUrl: feedUrl,
    title: title.isEmpty ? 'Sin título' : title,
    author: _text(channel, 'author').isNotEmpty
        ? _text(channel, 'author')
        : _text(channel, 'managingEditor'),
    artworkUrl: artwork,
    description: stripHtml(
      _text(channel, 'description').isNotEmpty
          ? _text(channel, 'description')
          : _text(channel, 'summary'),
    ),
  );

  final episodes = <Episode>[];
  for (final item in channel.childElements) {
    if (item.name.local != 'item' && item.name.local != 'entry') continue;
    var audioUrl = '';
    for (final e in item.childElements) {
      if (e.name.local == 'enclosure') {
        audioUrl = e.getAttribute('url') ?? '';
      }
      if (e.name.local == 'link' && (e.getAttribute('rel') == 'enclosure')) {
        audioUrl = e.getAttribute('href') ?? audioUrl;
      }
    }
    if (audioUrl.isEmpty) continue;
    final guid = _text(item, 'guid').isNotEmpty
        ? _text(item, 'guid')
        : _text(item, 'id');
    final descRaw = _text(item, 'description').isNotEmpty
        ? _text(item, 'description')
        : (_text(item, 'summary').isNotEmpty
              ? _text(item, 'summary')
              : _text(item, 'encoded'));
    episodes.add(
      Episode(
        id: guid.isNotEmpty ? guid : audioUrl,
        feedUrl: feedUrl,
        podcastTitle: podcast.title,
        title: _text(item, 'title').isEmpty
            ? 'Sin título'
            : _text(item, 'title'),
        audioUrl: audioUrl,
        description: stripHtml(descRaw),
        artworkUrl: _attr(item, 'image', 'href').isNotEmpty
            ? _attr(item, 'image', 'href')
            : artwork,
        publishedAt: parseFeedDate(
          _text(item, 'pubDate').isNotEmpty
              ? _text(item, 'pubDate')
              : _text(item, 'published'),
        ),
        duration: parseItunesDuration(_text(item, 'duration')),
      ),
    );
  }
  episodes.sort(
    (a, b) => (b.publishedAt ?? DateTime(2000)).compareTo(
      a.publishedAt ?? DateTime(2000),
    ),
  );
  return ParsedFeed(podcast, episodes);
}

// ---------------------------------------------------------------- OPML

/// Lee un OPML y devuelve las suscripciones (título + xmlUrl).
List<Podcast> parseOpml(String text) {
  final doc = XmlDocument.parse(text);
  final out = <Podcast>[];
  for (final e in doc.descendants.whereType<XmlElement>()) {
    if (e.name.local != 'outline') continue;
    final url = e.getAttribute('xmlUrl') ?? e.getAttribute('xmlurl') ?? '';
    if (url.isEmpty) continue;
    out.add(
      Podcast(
        feedUrl: url,
        title: e.getAttribute('title') ?? e.getAttribute('text') ?? url,
      ),
    );
  }
  return out;
}

String buildOpml(List<Podcast> subscriptions) {
  final builder = XmlNodeBuilder();
  builder.processing('xml', 'version="1.0" encoding="UTF-8"');
  builder.element(
    'opml',
    attributes: {'version': '1.0'},
    nest: () {
      builder.element(
        'head',
        nest: () {
          builder.element('title', nest: 'Suscripciones de ATV Podcast');
        },
      );
      builder.element(
        'body',
        nest: () {
          for (final p in subscriptions) {
            builder.element(
              'outline',
              attributes: {
                'type': 'rss',
                'text': p.title,
                'title': p.title,
                'xmlUrl': p.feedUrl,
              },
            );
          }
        },
      );
    },
  );
  return builder.buildDocument().toXmlString(pretty: true);
}

// ---------------------------------------------------------------- formato

const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String formatDate(DateTime? d) {
  if (d == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Ayer';
  if (diff > 1 && diff < 7) return 'Hace $diff días';
  final base = '${d.day} ${_meses[d.month - 1]}';
  return d.year == now.year ? base : '$base ${d.year}';
}

String formatDuration(Duration? d) {
  if (d == null || d.inSeconds <= 0) return '';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h > 0) return m == 0 ? '$h h' : '$h h $m min';
  return '${d.inMinutes} min';
}

String formatClock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}
