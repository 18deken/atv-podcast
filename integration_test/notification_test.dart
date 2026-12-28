// Prueba en un emulador Android (CI): arranca el servicio de audio como la
// app, reproduce un audio local y lo deja sonando para que el script
// tool/ci_notification_check.sh busque la notificación con adb.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:atv_podcast/main.dart' as app;
import 'package:atv_podcast/models.dart';
import 'package:atv_podcast/store.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

/// WAV mono de 16 bits con un tono suave.
Uint8List _wav(Duration length) {
  const rate = 16000;
  final samples = rate * length.inSeconds;
  final data = ByteData(44 + samples * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    final v = (sin(2 * pi * 440 * i / rate) * 3000).round();
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('al reproducir, el estado llega a la notificación', (
    tester,
  ) async {
    await tester.runAsync(() async {
      app.store = PodcastStore();
      await app.store.load();
      app.handler = await app.initAudio(app.store);

      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/descargas')
        ..createSync(recursive: true);
      File('${dir.path}/prueba.wav')
          .writeAsBytesSync(_wav(const Duration(seconds: 120)));
      const ep = Episode(
        id: 'prueba-notificacion',
        feedUrl: 'https://ejemplo.com/feed',
        podcastTitle: 'ATV Podcast',
        title: 'Prueba de notificación',
        audioUrl: 'https://ejemplo.com/prueba.wav',
      );
      app.store.downloads[ep.id] = 'prueba.wav';
      app.store.downloadedEpisodes[ep.id] = ep;

      // play() no termina hasta pausar, así que no se espera.
      app.handler.playEpisode(ep);
      for (var i = 0; i < 40 && !app.handler.playing; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      final state = app.handler.playbackState.value;
      // ignore: avoid_print
      print(
        'ATV_PRUEBA playing=${app.handler.playing} '
        'estado=${state.processingState} playingEstado=${state.playing}',
      );
      expect(app.handler.playing, isTrue);
      expect(state.playing, isTrue);
      expect(state.processingState, AudioProcessingState.ready);
      // ignore: avoid_print
      print('ATV_PRUEBA sonando');
      // Que siga sonando mientras el script mira las notificaciones.
      await Future<void>.delayed(const Duration(seconds: 60));
      await app.handler.stop();
    });
  });
}
