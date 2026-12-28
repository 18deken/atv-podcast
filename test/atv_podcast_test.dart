import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atv_podcast/main.dart' as app;
import 'package:atv_podcast/models.dart';
import 'package:atv_podcast/player.dart';
import 'package:atv_podcast/services.dart';
import 'package:atv_podcast/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

    test('fechas respetan la zona horaria del feed', () {
      // 23:30 en México (-0600) son las 05:30 UTC del día siguiente.
      expect(
        parseFeedDate('Tue, 22 Dec 2026 23:30:00 -0600')!.toUtc(),
        DateTime.utc(2026, 12, 23, 5, 30),
      );
      expect(
        parseFeedDate('Tue, 22 Dec 2026 10:00:00 +0530')!.toUtc(),
        DateTime.utc(2026, 12, 22, 4, 30),
      );
      expect(
        parseFeedDate('Tue, 22 Dec 2026 10:00:00 EST')!.toUtc(),
        DateTime.utc(2026, 12, 22, 15),
      );
      expect(
        parseFeedDate('Tue, 22 Dec 2026 10:00:00 GMT')!.toUtc(),
        DateTime.utc(2026, 12, 22, 10),
      );
      // Siempre se devuelve en hora local para mostrar "Hoy/Ayer".
      expect(parseFeedDate('Tue, 22 Dec 2026 10:00:00 GMT')!.isUtc, isFalse);
      final iso = parseFeedDate('2026-12-22T10:00:00-06:00')!;
      expect(iso.isUtc, isFalse);
      expect(iso.toUtc(), DateTime.utc(2026, 12, 22, 16));
    });

    test('entidades HTML decimales, hexadecimales y con nombre', () {
      expect(stripHtml('It&#x27;s &#39;ok&#39;'), "It's 'ok'");
      expect(
        stripHtml('Canci&oacute;n &amp; ma&ntilde;ana&hellip;'),
        'Canción & mañana…',
      );
      // Una sola pasada: &amp;#39; es el texto literal "&#39;".
      expect(stripHtml('&amp;#39;'), '&#39;');
      // Las desconocidas o inválidas se dejan como están.
      expect(stripHtml('&foo; &#xFFFFFFF;'), '&foo; &#xFFFFFFF;');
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

  group('Guardado robusto (store)', () {
    test('un fallo de escritura no impide los siguientes guardados', () async {
      final dir = await Directory.systemTemp.createTemp('atv_podcast_fail');
      addTearDown(() => dir.delete(recursive: true));
      final store = PodcastStore(baseDir: dir);
      await store.load();
      // Una carpeta en lugar del temporal hace fallar la escritura.
      final blocker = Directory('${dir.path}/atv_podcast.json.tmp')
        ..createSync();
      store.subscribe(const Podcast(feedUrl: 'https://a.com/feed', title: 'A'));
      await store.flush();
      expect(File('${dir.path}/atv_podcast.json').existsSync(), isFalse);

      blocker.deleteSync();
      store.subscribe(const Podcast(feedUrl: 'https://b.com/feed', title: 'B'));
      await store.flush();

      final reopened = PodcastStore(baseDir: dir);
      await reopened.load();
      expect(reopened.subscriptions.map((p) => p.title), ['A', 'B']);
      // La escritura es atómica: no queda el temporal.
      expect(File('${dir.path}/atv_podcast.json.tmp').existsSync(), isFalse);
    });

    test('un JSON corrupto se aparta en vez de pisarse', () async {
      final dir = await Directory.systemTemp.createTemp('atv_podcast_bad');
      addTearDown(() => dir.delete(recursive: true));
      File('${dir.path}/atv_podcast.json').writeAsStringSync('{"subscri');
      final store = PodcastStore(baseDir: dir);
      await store.load();
      expect(store.loaded, isTrue);
      expect(store.subscriptions, isEmpty);
      expect(
        File('${dir.path}/atv_podcast.json.corrupto').readAsStringSync(),
        '{"subscri',
      );
    });
  });

  group('Descargas (store)', () {
    const ep = Episode(
      id: 'https://feed.com/ep?id=1',
      feedUrl: 'https://feed.com/rss',
      podcastTitle: 'P',
      title: 'Episodio',
      audioUrl: 'https://cdn.com/audio/ep1.m4a?token=abc',
    );

    test('nombre de archivo estable, sin choques y con extensión segura', () {
      final a = PodcastStore.downloadFileName('ep-1', 'https://x.com/a.mp3');
      expect(a, PodcastStore.downloadFileName('ep-1', 'https://x.com/a.mp3'));
      expect(a, endsWith('.mp3'));
      expect(
        PodcastStore.downloadFileName('ep_1', 'https://x.com/a.mp3'),
        isNot(a),
      );
      expect(
        PodcastStore.downloadFileName(ep.id, ep.audioUrl),
        endsWith('.m4a'),
      );
      // URL sin extensión o con un punto en el dominio: mp3 y sin barras.
      final noExt = PodcastStore.downloadFileName('x', 'https://a.b/x');
      expect(noExt, endsWith('.mp3'));
      expect(noExt, isNot(contains('/')));
    });

    test('guarda el nombre del archivo y no la ruta absoluta', () async {
      final dir = await Directory.systemTemp.createTemp('atv_podcast_dl');
      addTearDown(() => dir.delete(recursive: true));
      final store = PodcastStore(
        baseDir: dir,
        httpClient: () =>
            MockClient((_) async => http.Response.bytes([1, 2, 3, 4], 200)),
      );
      await store.load();
      await store.download(ep);
      await store.flush();
      final name = store.downloads[ep.id]!;
      expect(name, isNot(contains('/')));
      expect(store.localPath(ep.id), '${dir.path}/descargas/$name');
      expect(File(store.localPath(ep.id)!).readAsBytesSync(), [1, 2, 3, 4]);
      final saved = jsonDecode(
        File('${dir.path}/atv_podcast.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect((saved['downloads'] as Map)[ep.id], name);
    });

    test('rutas absolutas antiguas se recuperan en la carpeta nueva', () async {
      // Simula una actualización en iOS: la ruta del contenedor cambió.
      final dir = await Directory.systemTemp.createTemp('atv_podcast_ios');
      addTearDown(() => dir.delete(recursive: true));
      Directory('${dir.path}/descargas').createSync();
      File('${dir.path}/descargas/123.mp3').writeAsBytesSync([9]);
      File('${dir.path}/atv_podcast.json').writeAsStringSync(
        jsonEncode({
          'downloads': {
            'e1': '/var/mobile/Containers/Data/Application/VIEJO/Documents/descargas/123.mp3',
          },
          'downloadedEpisodes': [
            const Episode(
              id: 'e1',
              feedUrl: 'f',
              podcastTitle: 'P',
              title: 'T',
              audioUrl: 'https://a.com/e1.mp3',
            ).toJson(),
          ],
        }),
      );
      final store = PodcastStore(baseDir: dir);
      await store.load();
      expect(store.isDownloaded('e1'), isTrue);
      expect(store.localPath('e1'), '${dir.path}/descargas/123.mp3');
      expect(store.downloadedEpisodes.keys, ['e1']);
    });

    test('una descarga que falla a medias no deja archivo parcial', () async {
      final dir = await Directory.systemTemp.createTemp('atv_podcast_part');
      addTearDown(() => dir.delete(recursive: true));
      final store = PodcastStore(
        baseDir: dir,
        httpClient: () => MockClient.streaming((request, _) async {
          final controller = StreamController<List<int>>();
          controller.add([1, 2, 3]);
          scheduleMicrotask(() {
            controller.addError(const SocketException('se cayó la red'));
            controller.close();
          });
          return http.StreamedResponse(
            controller.stream,
            200,
            contentLength: 100,
          );
        }),
      );
      await store.load();
      await expectLater(store.download(ep), throwsA(isA<SocketException>()));
      expect(store.isDownloaded(ep.id), isFalse);
      expect(store.downloadProgress, isEmpty);
      final files = Directory('${dir.path}/descargas').listSync();
      expect(files, isEmpty);
      await store.flush();
    });

    test('una descarga incompleta (menos bytes) tampoco se guarda', () async {
      final dir = await Directory.systemTemp.createTemp('atv_podcast_short');
      addTearDown(() => dir.delete(recursive: true));
      final store = PodcastStore(
        baseDir: dir,
        httpClient: () => MockClient.streaming(
          (request, _) async => http.StreamedResponse(
            Stream.value([1, 2, 3]),
            200,
            contentLength: 100,
          ),
        ),
      );
      await store.load();
      await expectLater(store.download(ep), throwsException);
      expect(store.isDownloaded(ep.id), isFalse);
      expect(Directory('${dir.path}/descargas').listSync(), isEmpty);
      await store.flush();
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
