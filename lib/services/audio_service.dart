// ignore_for_file: experimental_member_use
import 'dart:async';


import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// مصدر صوت متدفق: يغلّف مقاطع PCM خام (16kHz أحادي 16-bit)
/// داخل ترويسة WAV حتى يستطيع مشغّل الهاتف فكّها أثناء البث.
///
/// ملاحظة صادقة: just_audio على الويب ينتظر اكتمال البث كاملاً قبل
/// التشغيل، لذلك البث الحي يعمل على الهاتف المثبّت فقط، لا في نسخة
/// الويب. انظر README.
class PcmWavStreamSource extends StreamAudioSource {
  final Stream<Uint8List> pcm;
  PcmWavStreamSource(this.pcm);

  static Uint8List _wavHeader() {
    const sampleRate = 16000;
    const numChannels = 1;
    const bitsPerSample = 16;
    final byteRate = sampleRate * numChannels * bitsPerSample ~/ 8;
    final blockAlign = numChannels * bitsPerSample ~/ 8;
    final b = ByteData(44);
    void ascii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    b.setUint32(4, 0xFFFFFFFF, Endian.little); // حجم غير معروف (بث حي).
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little); // PCM.
    b.setUint16(22, numChannels, Endian.little);
    b.setUint32(24, sampleRate, Endian.little);
    b.setUint32(28, byteRate, Endian.little);
    b.setUint16(32, blockAlign, Endian.little);
    b.setUint16(34, bitsPerSample, Endian.little);
    ascii(36, 'data');
    b.setUint32(40, 0xFFFFFFFF, Endian.little);
    return b.buffer.asUint8List();
  }

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final stream = Stream<Uint8List>.fromIterable([_wavHeader()])
        .concat(pcm);
    return StreamAudioResponse(
      rangeRequestsSupported: false,
      sourceLength: null,
      contentLength: null,
      offset: null,
      contentType: 'audio/wav',
      stream: stream,
    );
  }
}

extension _StreamConcat<T> on Stream<T> {
  Stream<T> concat(Stream<T> other) async* {
    yield* this;
    yield* other;
  }
}

/// خدمة الصوت في سَهَر: نغمة التنبيه، التهويدات، والبث الحي الواصل.
/// كل العمليات محمية بـ try/catch حتى لا يسقط التطبيق إن تعذّر الصوت.
class SaharAudioService {
  AudioPlayer? _alertPlayer;
  AudioPlayer? _lullabyPlayer;
  AudioPlayer? _livePlayer;
  String? _currentLullaby;

  /// مهلة قصوى لأي عملية صوت: إن علقت منصة الصوت (أو لم ترد)
  /// لا يتجمد التطبيق بانتظارها أبداً.
  static const _opTimeout = Duration(seconds: 3);

  Future<void> _guard(Future<void> Function() fn) async {
    try {
      await fn().timeout(_opTimeout);
    } catch (_) {}
  }

  bool get lullabyPlaying => _lullabyPlayer?.playing ?? false;
  String? get currentLullaby => _currentLullaby;

  /// نغمة تنبيه متكررة عند البكاء.
  Future<void> playAlert() async {
    _alertPlayer ??= AudioPlayer();
    final player = _alertPlayer!;
    await _guard(() async {
      await player.setLoopMode(LoopMode.all);
      await player.setAsset('assets/alert.wav');
      await player.play();
    });
  }

  Future<void> stopAlert() async {
    final player = _alertPlayer;
    if (player == null) return;
    await _guard(() => player.stop());
  }

  /// تشغيل تهويدة/صوت مهدئ بشكل متكرر. [asset] مثل 'assets/rain.wav'.
  /// إعادة استدعائها بنفس الملف توقفه (تبديل).
  Future<bool> toggleLullaby(String asset) async {
    try {
      if (_currentLullaby == asset && lullabyPlaying) {
        await stopLullaby();
        return false;
      }
      _lullabyPlayer ??= AudioPlayer();
      final player = _lullabyPlayer!;
      var ok = true;
      await _guard(() async {
        await player.setLoopMode(LoopMode.all);
        await player.setAsset(asset);
        await player.play();
      });
      // إن فشل التشغيل خلال المهلة يبقى الزر متوقفاً.
      if (!player.playing) ok = false;
      _currentLullaby = ok ? asset : null;
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopLullaby() async {
    final player = _lullabyPlayer;
    if (player != null) {
      await _guard(() => player.stop());
    }
    _currentLullaby = null;
  }

  /// بدء تشغيل البث الحي الواصل من هاتف الطفل.
  /// على الويب يرجع false فوراً (just_audio للويب لا يدعم البث الحي).
  Future<bool> startLivePlayback(Stream<Uint8List> pcm) async {
    if (kIsWeb) return false;
    try {
      await stopLivePlayback();
      _livePlayer = AudioPlayer();
      final player = _livePlayer!;
      var started = false;
      await _guard(() async {
        await player.setAudioSource(PcmWavStreamSource(pcm));
        await player.play();
        started = true;
      });
      if (!started) {
        await stopLivePlayback();
        return false;
      }
      return true;
    } catch (_) {
      await stopLivePlayback();
      return false;
    }
  }

  Future<void> stopLivePlayback() async {
    final player = _livePlayer;
    _livePlayer = null;
    if (player == null) return;
    await _guard(() async {
      await player.stop();
      await player.dispose();
    });
  }

  Future<void> dispose() async {
    await stopAlert();
    await stopLullaby();
    await stopLivePlayback();
    await _guard(() async {
      await _alertPlayer?.dispose();
      await _lullabyPlayer?.dispose();
    });
  }
}
