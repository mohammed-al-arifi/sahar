import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_sound/flutter_sound.dart';

/// مصدر تشغيل حي متدفق لمقاطع PCM خام (16kHz أحادي 16-bit).
///
/// لماذا هذا الملف موجود؟ الإصدار السابق كان يغلّف المقاطع داخل ترويسة
/// WAV ويشغّلها عبر `just_audio` — و`just_audio` (ExoPlayer على أندرويد)
/// ينتظر اكتمال البث قبل التشغيل، فلم يصدر أي صوت أبداً على الهاتفين،
/// وكانت مهلة 3 ثوانٍ تقتل `setAudioSource` فيُعاد إنشاء مشغّل جديد
/// مع كل مقطع دون تشغيل. `flutter_sound` صُمم لهذا الاستخدام بالذات:
/// `startPlayerFromStream` يبدأ التشغيل فوراً، ثم تُغذى المقاطع
/// عبر `uint8ListSink` أثناء وصولها، دون انتظار اكتمال البث.
abstract class LiveAudioSink {
  Future<bool> start();
  void feed(Uint8List bytes);
  Future<void> stop();
  bool get isStarted;
  int get chunksFed;
  int get bytesFed;
}

/// التنفيذ الحقيقي عبر flutter_sound.
class FlutterSoundLiveSink implements LiveAudioSink {
  FlutterSoundPlayer? _player;
  bool _started = false;
  int _chunksFed = 0;
  int _bytesFed = 0;

  @override
  bool get isStarted => _started;

  @override
  int get chunksFed => _chunksFed;

  @override
  int get bytesFed => _bytesFed;

  @override
  Future<bool> start() async {
    if (_started) return true;
    try {
      final player = FlutterSoundPlayer();
      await player.openPlayer();
      await player.startPlayerFromStream(
        codec: Codec.pcm16,
        interleaved: true,
        numChannels: 1,
        sampleRate: 16000,
        bufferSize: 8192,
      );
      _player = player;
      _started = true;
      return true;
    } catch (_) {
      try {
        await _player?.closePlayer();
      } catch (_) {}
      _player = null;
      _started = false;
      return false;
    }
  }

  @override
  void feed(Uint8List bytes) {
    if (!_started || bytes.isEmpty) return;
    // PCM16: عدد البايتات يجب أن يكون زوجياً.
    final data =
        bytes.length.isOdd ? bytes.sublist(0, bytes.length - 1) : bytes;
    if (data.isEmpty) return;
    try {
      _player?.uint8ListSink?.add(data);
      _chunksFed++;
      _bytesFed += data.length;
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    _started = false;
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.stopPlayer();
    } catch (_) {}
    try {
      await player.closePlayer();
    } catch (_) {}
  }
}

/// تنفيذ في الذاكرة فقط (للاختبارات): يسجّل المقاطع الواصلة دون
/// أي تنفيذ أصلي، حتى يمكن التحقق من التوجيه دون هاتف.
class MemoryLiveAudioSink implements LiveAudioSink {
  bool _started = false;
  final List<Uint8List> received = [];
  int _bytesFed = 0;

  @override
  bool get isStarted => _started;

  @override
  int get chunksFed => received.length;

  @override
  int get bytesFed => _bytesFed;

  @override
  Future<bool> start() async {
    _started = true;
    return true;
  }

  @override
  void feed(Uint8List bytes) {
    if (!_started || bytes.isEmpty) return;
    received.add(Uint8List.fromList(bytes));
    _bytesFed += bytes.length;
  }

  @override
  Future<void> stop() async {
    _started = false;
  }
}
