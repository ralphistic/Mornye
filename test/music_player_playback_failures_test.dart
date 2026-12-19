import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/services/music_player_service.dart';

import 'support/music_player_automix_harness.dart';

late List<PlayableMedia> _tracks;
const _until = waitUntil;

void main() {
  setUpMusicPlayerHarness();
  setUp(() async {
    final folder = await Directory.systemTemp.createTemp('playback-errors-');
    addTearDown(() => folder.delete(recursive: true));
    _tracks = [
      for (final track in testTracks)
        PlayableMedia(
          id: track.id,
          source: '${folder.path}/${track.id}.flac',
          title: track.title,
          artist: track.artist,
        ),
    ];
    for (final track in _tracks) {
      await File(track.source).writeAsBytes([0]);
    }
  });

  test('Play requested during transient focus denial is not dropped', () async {
    await handler.dispose();
    final firstFocus = Completer<bool>();
    var grants = 0;
    final runtime = MusicPlayerRuntime(
      settings: musicPlayerRuntime.settings.copyWith(gaplessPlayback: false),
      dependencies: PlaybackDependencies(
        isIOS: true,
        requestAudioFocus: () {
          grants++;
          if (grants == 2) return firstFocus.future;
          return Future<bool>.value(true);
        },
      ),
    );
    handler = MusicPlayerHandler(runtime: runtime);
    await handler.setQueueAndPlay(_tracks);
    await handler.pause();

    final firstPlay = handler.play();
    await _until(() => grants == 2);
    final secondPlay = handler.play();
    firstFocus.complete(false);
    await Future.wait([firstPlay, secondPlay]);

    expect(grants, 3);
    expect(native.playing, contains('music-player'));
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.mediaItem.value?.id, 'one');
  });

  test(
    'iOS 27 recommendation retries a deferred Play after focus refusal',
    () async {
      await handler.dispose();
      const lifecycle = MethodChannel('com.zarz.mornye/audio_lifecycle');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        lifecycle,
        (call) async => call.method == 'supported',
      );
      addTearDown(() => messenger.setMockMethodCallHandler(lifecycle, null));

      var allowFocus = false;
      final runtime = MusicPlayerRuntime(
        settings: musicPlayerRuntime.settings.copyWith(gaplessPlayback: false),
        dependencies: PlaybackDependencies(
          isIOS: true,
          requestAudioFocus: () async => allowFocus,
        ),
      );
      handler = MusicPlayerHandler(runtime: runtime);
      await handler.setQueueAndPlay(_tracks);
      expect(handler.playbackState.value.playing, isFalse);
      expect(native.playing, isEmpty);

      allowFocus = true;
      unawaited(
        messenger.handlePlatformMessage(
          lifecycle.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('resumeRecommendation', true),
          ),
          (_) {},
        ),
      );
      await _until(
        () =>
            handler.playbackState.value.playing &&
            native.playing.contains('music-player'),
      );
      expect(handler.mediaItem.value?.id, 'one');
    },
  );

  test('iOS explicit Play retries temporary denied focus', () async {
    await handler.dispose();
    var requests = 0;
    final runtime = MusicPlayerRuntime(
      settings: musicPlayerRuntime.settings.copyWith(gaplessPlayback: false),
      dependencies: PlaybackDependencies(
        isIOS: true,
        requestAudioFocus: () async => ++requests != 2,
      ),
    );
    handler = MusicPlayerHandler(runtime: runtime);
    await handler.setQueueAndPlay(_tracks);
    await handler.pause();
    await handler.play();
    expect(requests, 3);
    expect(native.playing, contains('music-player'));
    expect(handler.playbackState.value.playing, isTrue);
  });

  test(
    'iOS Pause cancels explicit Play while focus retry is pending',
    () async {
      await handler.dispose();
      var requests = 0;
      final runtime = MusicPlayerRuntime(
        settings: musicPlayerRuntime.settings.copyWith(gaplessPlayback: false),
        dependencies: PlaybackDependencies(
          isIOS: true,
          requestAudioFocus: () async => ++requests == 1,
        ),
      );
      handler = MusicPlayerHandler(runtime: runtime);
      await handler.setQueueAndPlay(_tracks);
      await handler.pause();
      final attempt = handler.play();
      await _until(() => requests == 2);
      await handler.pause();
      await attempt;
      expect(requests, 2);
      expect(handler.playbackState.value.playing, isFalse);
    },
  );

  test(
    'iOS track boundary retries temporary focus denial without a tap',
    () async {
      await handler.dispose();
      var focusRequests = 0;
      final runtime = MusicPlayerRuntime(
        settings: musicPlayerRuntime.settings.copyWith(gaplessPlayback: false),
        dependencies: PlaybackDependencies(
          isIOS: true,
          requestAudioFocus: () async => ++focusRequests != 2,
        ),
      );
      handler = MusicPlayerHandler(runtime: runtime);
      await handler.setQueueAndPlay(_tracks);
      await native.complete('music-player');
      await _until(() => handler.mediaItem.value?.id == 'two');
      await _until(() => native.resumedSources.contains(_tracks[1].source));

      expect(focusRequests, greaterThanOrEqualTo(3));
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.mediaItem.value?.id, 'two');
    },
  );

  test('explicit Pause cancels pending iOS focus recovery', () async {
    await handler.dispose();
    var focusRequests = 0;
    final runtime = MusicPlayerRuntime(
      settings: musicPlayerRuntime.settings.copyWith(gaplessPlayback: false),
      dependencies: PlaybackDependencies(
        isIOS: true,
        requestAudioFocus: () async => ++focusRequests == 1,
      ),
    );
    handler = MusicPlayerHandler(runtime: runtime);
    await handler.setQueueAndPlay(_tracks);
    await native.complete('music-player');
    await _until(
      () => focusRequests == 2 && handler.mediaItem.value?.id == 'two',
    );
    await handler.pause();
    await Future<void>.delayed(const Duration(milliseconds: 550));

    expect(focusRequests, 2);
    expect(handler.playbackState.value.playing, isFalse);
    expect(native.resumedSources, isNot(contains(_tracks[1].source)));
  });

  test('iOS recovers a zero-progress native playback start once', () async {
    await handler.dispose();
    var focusRequests = 0;
    final runtime = MusicPlayerRuntime(
      settings: musicPlayerRuntime.settings.copyWith(gaplessPlayback: false),
      dependencies: PlaybackDependencies(
        isIOS: true,
        requestAudioFocus: () async {
          focusRequests++;
          return true;
        },
      ),
    );
    handler = MusicPlayerHandler(runtime: runtime);
    native.stalled.add('music-player');
    await handler.setQueueAndPlay(_tracks);
    native.clocks['music-player'] = Stopwatch()..start();
    await _until(() => native.resumedSources.length >= 2);
    // Once playback starts moving, the recovery must not reload the file.
    native.stalled.remove('music-player');
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    expect(focusRequests, 2);
    expect(native.resumedSources, hasLength(2));
    expect(handler.mediaItem.value?.id, 'one');
    expect(handler.playbackState.value.playing, isTrue);
  });

  group('playback failures', () {
    test('runtime error stays on the song and Play retries it', () async {
      await handler.setQueueAndPlay(_tracks);
      await native.error('music-player');
      await _until(
        () =>
            handler.playbackState.value.processingState ==
                AudioProcessingState.error &&
            native.playing.isEmpty,
      );
      expect(handler.playbackState.value.playing, isFalse);
      expect(
        handler.playbackState.value.errorMessage,
        contains('Audio output'),
      );
      expect(handler.mediaItem.value?.id, 'one');

      // Even a late completion from a failed output must not advance the queue.
      await native.event('music-player', 'audio.onComplete');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(handler.playbackState.value.queueIndex, 0);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.error,
      );

      await handler.play();
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.playbackState.value.errorMessage, isNull);
      expect(handler.playbackState.value.errorCode, isNull);
      expect(native.resumedSources, [
        _tracks.first.source,
        _tracks.first.source,
      ]);
      await native.event('music-player', 'audio.onComplete');
      await _until(() => handler.playbackState.value.queueIndex == 1);
    });

    test('a media server crash plays the song again by itself', () async {
      const died = 'MEDIA_ERROR_SERVER_DIED, MEDIA_ERROR_UNKNOWN {extra:1}';
      await handler.setQueueAndPlay(_tracks);
      for (var reload = 1; reload <= 2; reload++) {
        await native.error('music-player', details: died);
        await _until(() => native.resumedSources.length == reload + 1);
        expect(handler.playbackState.value.errorMessage, isNull);
        expect(handler.playbackState.value.playing, isTrue);
        expect(handler.mediaItem.value?.id, 'one');
      }

      // A server that keeps dying fails the song as before.
      await native.error('music-player', details: died);
      await _until(
        () =>
            handler.playbackState.value.processingState ==
            AudioProcessingState.error,
      );
      expect(handler.playbackState.value.playing, isFalse);
      expect(native.resumedSources, hasLength(3));
    });

    test('source failure is reported and can be retried', () async {
      native.sourceFailures.add(_tracks.first.source);
      await handler.setQueueAndPlay(_tracks);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.error,
      );
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.playbackState.value.queueIndex, 0);
      expect(native.resumedSources, isEmpty);

      native.sourceFailures.clear();
      await handler.play();
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.mediaItem.value?.id, 'one');
      expect(handler.playbackState.value.errorMessage, isNull);
    });

    test('error during resume cannot be overwritten by ready state', () async {
      native.resumeFailures.add('music-player');
      await handler.setQueueAndPlay(_tracks);
      await _until(
        () =>
            handler.playbackState.value.processingState ==
            AudioProcessingState.error,
      );
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.playbackState.value.queueIndex, 0);
      native.resumeFailures.clear();
      await handler.skipToNext();
      expect(handler.mediaItem.value?.id, 'two');
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.playbackState.value.errorMessage, isNull);
    });

    test(
      'failed resume from pause reports an error without throwing',
      () async {
        await handler.setQueueAndPlay(_tracks);
        await handler.pause();
        native.resumeFailures.add('music-player');
        await handler.play();
        await _until(
          () =>
              handler.playbackState.value.processingState ==
              AudioProcessingState.error,
        );
        expect(
          handler.playbackState.value.processingState,
          AudioProcessingState.error,
        );
        expect(handler.playbackState.value.playing, isFalse);
        expect(handler.mediaItem.value?.id, 'one');
        native.resumeFailures.clear();
        await handler.play();
        expect(handler.playbackState.value.playing, isTrue);
        expect(handler.playbackState.value.errorMessage, isNull);
      },
    );

    test('resume method failure is reported without escaping Play', () async {
      await handler.setQueueAndPlay(_tracks);
      await handler.pause();
      native.failResumeMethod = true;
      await handler.play();
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.error,
      );
      expect(handler.playbackState.value.playing, isFalse);
      native.failResumeMethod = false;
      await handler.play();
      expect(handler.playbackState.value.playing, isTrue);
    });
  });
}
