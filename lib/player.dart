/// Reproductor con segundo plano (audio_service + just_audio).
library;

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'models.dart';
import 'store.dart';

class PodcastPlayerHandler extends BaseAudioHandler with SeekHandler {
  PodcastPlayerHandler(this.store);

  final PodcastStore store;

  // El reproductor se crea al primer uso (así el arranque es ligero y
  // las pruebas de widget no necesitan canales de plataforma).
  AudioPlayer? _playerInstance;
  AudioPlayer get _player {
    if (_playerInstance == null) {
      _playerInstance = AudioPlayer();
      // Se escuchan los dos: playbackEventStream avisa de carga/posición,
      // pero al darle play su evento llega antes de que `playing` cambie,
      // así que la notificación nunca veía "reproduciendo" y Android no
      // la mostraba. playingStream avisa ya con `playing` actualizado.
      _playerInstance!.playbackEventStream.listen(
        (_) => _broadcast(),
        onError: (Object e) => debugPrint('Error del reproductor: $e'),
      );
      _playerInstance!.playingStream.listen((_) => _broadcast());
      _playerInstance!.processingStateStream.listen((state) {
        if (state == ProcessingState.completed) _onCompleted();
      });
      // Guardar progreso cada 5 s mientras suena.
      _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_playerInstance?.playing ?? false) _persist();
      });
    }
    return _playerInstance!;
  }

  Timer? _ticker;
  Timer? _sleepTimer;

  Episode? currentEpisode;
  List<Episode> _upNext = [];
  double speed = 1.0;
  DateTime? sleepEndsAt;

  final ValueNotifier<int> uiTick = ValueNotifier(0);
  void _tick() => uiTick.value++;

  AudioPlayer get player => _player;
  bool get playing => _playerInstance?.playing ?? false;
  Duration get position => _playerInstance?.position ?? Duration.zero;
  Duration? get duration => _playerInstance?.duration;
  List<Episode> get upNext => List.unmodifiable(_upNext);

  MediaItem _itemFor(Episode e) => MediaItem(
    id: e.id,
    title: e.title,
    album: e.podcastTitle,
    artist: e.podcastTitle,
    artUri: e.artworkUrl.isEmpty ? null : Uri.tryParse(e.artworkUrl),
    duration: e.duration,
  );

  /// Reproduce [episode]; [following] queda como "siguiente" (p. ej. los
  /// episodios posteriores del mismo programa) tras la cola manual.
  Future<void> playEpisode(
    Episode episode, {
    List<Episode> following = const [],
  }) async {
    currentEpisode = episode;
    _upNext = [...following];
    mediaItem.add(_itemFor(episode));
    final local = store.localPath(episode.id);
    final source = local != null
        ? AudioSource.file(local)
        : AudioSource.uri(Uri.parse(episode.audioUrl));
    await _player.setAudioSource(source);
    await _player.setSpeed(speed);
    final saved = store.progress[episode.id];
    if (saved != null && saved.inProgress) {
      await _player.seek(saved.position);
    }
    _tick();
    await _player.play();
  }

  void _persist() {
    final e = currentEpisode;
    if (e == null) return;
    store.saveProgress(e, _player.position, _player.duration);
  }

  Future<void> _onCompleted() async {
    final e = currentEpisode;
    if (e != null) {
      store.saveProgress(
        e,
        _player.duration ?? Duration.zero,
        _player.duration,
        played: true,
      );
    }
    final next =
        store.popQueue() ?? (_upNext.isNotEmpty ? _upNext.removeAt(0) : null);
    if (next != null) {
      await playEpisode(next, following: _upNext);
    } else {
      await stop();
    }
    _tick();
  }

  @override
  Future<void> play() async {
    await _player.play();
    _tick();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _persist();
    _tick();
  }

  @override
  Future<void> stop() async {
    _persist();
    await _player.stop();
    currentEpisode = null;
    mediaItem.add(null);
    await super.stop();
    _tick();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _tick();
  }

  @override
  Future<void> rewind() => seek(_player.position - const Duration(seconds: 10));

  @override
  Future<void> fastForward() =>
      seek(_player.position + const Duration(seconds: 30));

  @override
  Future<void> skipToNext() async {
    final next =
        store.popQueue() ?? (_upNext.isNotEmpty ? _upNext.removeAt(0) : null);
    if (next != null) await playEpisode(next, following: _upNext);
  }

  @override
  Future<void> setSpeed(double speed) async {
    this.speed = speed;
    await _player.setSpeed(speed);
    _tick();
  }

  /// Temporizador de apagado; null lo cancela.
  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    sleepEndsAt = duration == null ? null : DateTime.now().add(duration);
    if (duration != null) {
      _sleepTimer = Timer(duration, () async {
        sleepEndsAt = null;
        await pause();
        _tick();
      });
    }
    _tick();
  }

  void _broadcast() {
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.rewind,
          if (_player.playing) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[_player.processingState]!,
        playing: _player.playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
    _tick();
  }

  @override
  Future<void> onTaskRemoved() async {
    _persist();
    await stop();
  }

  void dispose() {
    _ticker?.cancel();
    _sleepTimer?.cancel();
    _playerInstance?.dispose();
  }
}
