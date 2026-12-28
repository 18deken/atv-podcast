import 'dart:io';

import 'package:atv_podcast/main.dart' as app;
import 'package:atv_podcast/models.dart';
import 'package:atv_podcast/player.dart';
import 'package:atv_podcast/services.dart';
import 'package:atv_podcast/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const sampleFeed = '''
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Relatos de Prueba</title>
    <description>&lt;p&gt;Historias &amp;amp; leyendas de México.&lt;/p&gt;</description>
    <itunes:author>Equipo ATV</itunes:author>
    <itunes:image href="https://ejemplo.com/portada.jpg"/>
    <item>
      <title>Episodio dos</title>
      <description>Notas del &lt;b&gt;segundo&lt;/b&gt; episodio</description>
      <pubDate>Mon, 22 Dec 2026 10:00:00 GMT</pubDate>
      <guid>ep-2</guid>
      <itunes:duration>1:02:30</itunes:duration>
      <itunes:image href="https://ejemplo.com/ep2.jpg"/>
      <enclosure url="https://ejemplo.com/ep2.mp3" type="audio/mpeg" length="123"/>
    </item>
    <item>
      <title>Episodio uno</title>
      <pubDate>Mon, 15 Dec 2026 10:00:00 GMT</pubDate>
      <itunes:duration>1800</itunes:duration>
      <enclosure url="https://ejemplo.com/ep1.mp3" type="audio/mpeg"/>
    </item>
    <item>
      <title>Sin audio (se ignora)</title>
    </item>
  </channel>
</rss>
''';

void main() {
  group('Parser RSS', () {
    test('lee programa y episodios ordenados por fecha', () {
      final feed = parseRssFeed(
        sampleFeed,
        feedUrl: 'https://ejemplo.com/feed',
      );
      expect(feed.podcast.title, 'Relatos de Prueba');
      expect(feed.podcast.author, 'Equipo ATV');
      expect(feed.podcast.artworkUrl, 'https://ejemplo.com/portada.jpg');
      expect(feed.podcast.description, contains('Historias & leyendas'));
      expect(feed.episodes, hasLength(2));
      final ep = feed.episodes.first;
      expect(ep.title, 'Episodio dos');
      expect(ep.id, 'ep-2');
      expect(ep.audioUrl, 'https://ejemplo.com/ep2.mp3');
      expect(ep.duration, const Duration(hours: 1, minutes: 2, seconds: 30));
      expect(ep.artworkUrl, 'https://ejemplo.com/ep2.jpg');
      expect(ep.description, 'Notas del segundo episodio');
      expect(ep.publishedAt?.year, 2026);
      // Sin guid usa la URL del audio como id y hereda la portada.
      expect(feed.episodes.last.id, 'https://ejemplo.com/ep1.mp3');
      expect(feed.episodes.last.artworkUrl, 'https://ejemplo.com/portada.jpg');
      expect(feed.episodes.last.duration, const Duration(minutes: 30));
    });

    test('duraciones y fechas', () {
      expect(
        parseItunesDuration('45:10'),
        const Duration(minutes: 45, seconds: 10),
      );
      expect(parseItunesDuration(''), isNull);
      expect(parseFeedDate('2026-12-22T10:00:00Z')?.year, 2026);
      expect(parseFeedDate('basura'), isNull);
    });
  });

  group('OPML', () {
    test('exportar e importar conserva las suscripciones', () {
      final subs = [
        const Podcast(feedUrl: 'https://a.com/feed', title: 'Podcast A'),
        const Podcast(feedUrl: 'https://b.com/rss?x=1&y=2', title: 'B & C'),
      ];
      final opml = buildOpml(subs);
      final back = parseOpml(opml);
      expect(back, hasLength(2));
      expect(back.first.feedUrl, 'https://a.com/feed');
      expect(back.last.title, 'B & C');
      expect(back.last.feedUrl, 'https://b.com/rss?x=1&y=2');
    });

    test('lee OPML anidado tipo Google Podcasts', () {
      const opml = '''
<opml version="1.0"><body>
<outline text="Suscripciones">
  <outline type="rss" text="Uno" xmlUrl="https://uno.com/feed"/>
  <outline type="rss" text="Dos" title="Dos" xmlUrl="https://dos.com/feed"/>
</outline>
</body></opml>''';
      final subs = parseOpml(opml);
      expect(subs.map((p) => p.title), ['Uno', 'Dos']);
    });
  });

  group('Modelos de catálogo', () {
    test('iTunes Search', () {
      final p = Podcast.fromItunes({
        'collectionName': 'Historia para Tontos',
        'artistName': 'Sonoro',
        'feedUrl': 'https://feeds.ejemplo.com/historia',
        'artworkUrl100': 'https://img/100.jpg',
        'primaryGenreName': 'Historia',
        'collectionId': 123,
      });
      expect(p.title, 'Historia para Tontos');
      expect(p.feedUrl, contains('feeds.ejemplo.com'));
      expect(p.itunesId, 123);
    });

    test('Chart Top MX (sin feedUrl)', () {
      final p = Podcast.fromChart({
        'id': '1526507264',
        'name': 'Relatos de la Noche',
        'artistName': 'Sonoro',
        'artworkUrl100': 'https://img/100.png',
        'genres': [
          {'name': 'Ficción'},
        ],
      });
      expect(p.title, 'Relatos de la Noche');
      expect(p.feedUrl, isEmpty);
      expect(p.itunesId, 1526507264);
      expect(p.genre, 'Ficción');
    });
  });

  group('Store', () {
    test('suscripciones, progreso y favoritos persisten en JSON', () async {
      final dir = await Directory.systemTemp.createTemp('atv_podcast_test');
      addTearDown(() => dir.delete(recursive: true));
      final store = PodcastStore(baseDir: dir);
      await store.load();
      store.subscribe(
        const Podcast(
          feedUrl: 'https://a.com/feed',
          title: 'A',
          author: 'Alguien',
        ),
      );
      const ep = Episode(
        id: 'e1',
        feedUrl: 'https://a.com/feed',
        podcastTitle: 'A',
        title: 'Episodio',
        audioUrl: 'https://a.com/e1.mp3',
      );
      store.saveProgress(
        ep,
        const Duration(minutes: 10),
        const Duration(minutes: 30),
      );
      store.toggleFavorite(ep);
      store.addToQueue(ep);
      // Dar tiempo a la escritura asíncrona.
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final reopened = PodcastStore(baseDir: dir);
      await reopened.load();
      expect(reopened.subscriptions.single.title, 'A');
      expect(reopened.continueListening.single.episode.id, 'e1');
      expect(reopened.isFavorite('e1'), isTrue);
      expect(reopened.queue.single.id, 'e1');
    });
  });

  group('Tema y bienvenida (store)', () {
    test('tema y bienvenida persisten; historial ordenado', () async {
      final dir = await Directory.systemTemp.createTemp('atv_podcast_theme');
      addTearDown(() => dir.delete(recursive: true));
      final store = PodcastStore(baseDir: dir);
      await store.load();
      // Primera instalación: toca ver la bienvenida.
      expect(store.welcomeSeen, isFalse);
      expect(store.themeMode, 'system');
      store.setThemeMode('dark');
      store.markWelcomeSeen();
      const ep = Episode(
        id: 'h1',
        feedUrl: 'https://a.com/feed',
        podcastTitle: 'A',
        title: 'Episodio',
        audioUrl: 'https://a.com/h1.mp3',
      );
      store.saveProgress(
        ep,
        const Duration(minutes: 5),
        const Duration(minutes: 20),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final reopened = PodcastStore(baseDir: dir);
      await reopened.load();
      expect(reopened.themeMode, 'dark');
      expect(reopened.welcomeSeen, isTrue);
      expect(reopened.history.single.episode.id, 'h1');
      expect(reopened.isInQueue('h1'), isFalse);
    });
  });

  testWidgets('smoke: shell con Inicio/Explorar/Actividad', (tester) async {
    final dir = Directory.systemTemp.createTempSync('atv_podcast_widget');
    addTearDown(() => dir.deleteSync(recursive: true));
    // Sin load(): IO real dentro de testWidgets (fake async) se cuelga.
    app.store = PodcastStore(baseDir: dir);
    app.handler = PodcastPlayerHandler(app.store);
    await tester.pumpWidget(const app.AtvPodcastApp());
    await tester.pump();
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Explorar'), findsOneWidget);
    expect(find.text('Actividad'), findsOneWidget);
    // Sin suscripciones: estado vacío de favoritos con logo.
    expect(find.text('Añade tus favoritos'), findsOneWidget);
    expect(find.byType(app.AtvLogoMark), findsWidgets);
  });

  testWidgets('bienvenida con logo y botón Empezar', (tester) async {
    final dir = Directory.systemTemp.createTempSync('atv_podcast_welcome');
    addTearDown(() => dir.deleteSync(recursive: true));
    app.store = PodcastStore(baseDir: dir)..welcomeSeen = false;
    app.handler = PodcastPlayerHandler(app.store);
    await tester.pumpWidget(const app.AtvPodcastApp());
    await tester.pump();
    expect(find.byType(app.AtvLogo), findsOneWidget);
    expect(find.text('EMPEZAR'), findsOneWidget);
    await tester.tap(find.text('EMPEZAR'));
    await tester.pump();
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('tema oscuro negro y claro blanco con acento morado', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('atv_podcast_dark');
    addTearDown(() => dir.deleteSync(recursive: true));
    app.store = PodcastStore(baseDir: dir)..themeMode = 'dark';
    app.handler = PodcastPlayerHandler(app.store);
    await tester.pumpWidget(const app.AtvPodcastApp());
    await tester.pump();
    final darkContext = tester.element(find.text('Inicio'));
    final darkTheme = Theme.of(darkContext);
    expect(darkTheme.brightness, Brightness.dark);
    expect(darkTheme.scaffoldBackgroundColor, Colors.black);
    expect(darkTheme.colorScheme.primary, app.atvPurple);

    app.store.setThemeMode('light');
    await tester.pumpAndSettle();
    final lightTheme = Theme.of(tester.element(find.text('Inicio')));
    expect(lightTheme.brightness, Brightness.light);
    expect(lightTheme.scaffoldBackgroundColor, Colors.white);
    expect(lightTheme.colorScheme.primary, app.atvPurple);
  });
}
