import 'dart:async';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import 'live_audio.dart';

/// قناة بث حي واحدة (صوت الطفل الواصل، أو صوت الوالد في «تحدث إليه»).
///
/// المقاطع الأولى التي تصل قبل اكتمال فتح المشغّل تُحفظ في طابور
/// قصير (32 مقطعاً كحد أقصى) وتُغذى فور بدء التشغيل، بدل ضياعها.
/// إن فشل فتح المشغّل (مثل نسخة الويب حيث البث الحي غير مدعوم)
/// تُسقط المقاطع بهدوء دون تجميد التطبيق ودون إعادة المحاولة
/// مع كل مقطع — إعادة المحاولة بعد ثانية واحدة فقط.
class _LiveChannel {
  LiveAudioSink sink;
  bool _started = false;
  bool _starting = false;
  DateTime? _lastFail;
  final List<Uint8List> _pending = [];

  _LiveChannel(this.sink);

  bool get isStarted => _started;
  int get chunksFed => sink.chunksFed;
  int get bytesFed => sink.bytesFed;

  Future<void> _ensureStarted() async {
    if (_started || _starting) return;
    if (_lastFail != null &&
        DateTime.now().difference(_lastFail!).inMilliseconds < 1000) {
      return;
    }
    _starting = true;
    try {
      _started = await sink.start();
      if (!_started) _lastFail = DateTime.now();
    } catch (_) {
      _started = false;
      _lastFail = DateTime.now();
    } finally {
      _starting = false;
    }
    if (_started) {
      for (final chunk in _pending) {
        sink.feed(chunk);
      }
    }
    _pending.clear();
  }

  void feed(Uint8List bytes) {
    if (bytes.isEmpty) return;
    if (_started) {
      sink.feed(bytes);
      return;
    }
    if (_pending.length >= 32) _pending.removeAt(0);
    _pending.add(bytes);
    unawaited(_ensureStarted());
  }

  Future<void> stop() async {
    _pending.clear();
    _started = false;
    _starting = false;
    _lastFail = null;
    try {
      await sink.stop();
    } catch (_) {}
  }
}

/// خدمة الصوت في سَهَر: نغمة التنبيه، التهويدات، والبث الحي الواصل.
///
/// - التنبيه والتهويدات: ملفات محلية عبر `just_audio` (تعمل جيداً
///   لأن الملف مكتمل ومعروف الطول).
/// - البث الحي (صوت الطفل → الوالد، وصوت الوالد → الطفل في «تحدث إليه»):
///   مقاطع PCM خام تُغذى فور وصولها عبر `flutter_sound`
///   (`startPlayerFromStream` + `uint8ListSink`)، دون انتظار اكتمال
///   البث. الإصدار السابق كان يستخدم `just_audio` هنا فلم يصدر أي
///   صوت على الهاتفين — انظر `live_audio.dart`.
/// كل العمليات محمية بـ try/catch حتى لا يسقط التطبيق إن تعذّر الصوت.
class SaharAudioService {
  AudioPlayer? _alertPlayer;
  AudioPlayer? _lullabyPlayer;
  String? _currentLullaby;

  /// مصدرا البث الحي — قابلان للاستبدال في الاختبارات بمصدر
  /// في الذاكرة (`MemoryLiveAudioSink`). الاستبدال يحدّث القناة أيضاً.
  LiveAudioSink get liveSink => _liveChannel.sink;
  set liveSink(LiveAudioSink s) => _liveChannel.sink = s;
  LiveAudioSink get talkSink => _talkChannel.sink;
  set talkSink(LiveAudioSink s) => _talkChannel.sink = s;

  late final _LiveChannel _liveChannel;
  late final _LiveChannel _talkChannel;

  SaharAudioService({
    LiveAudioSink? liveSink,
    LiveAudioSink? talkSink,
  }) {
    _liveChannel = _LiveChannel(liveSink ?? FlutterSoundLiveSink());
    _talkChannel = _LiveChannel(talkSink ?? FlutterSoundLiveSink());
  }

  /// مهلة قصوى لأي عملية صوت عبر just_audio: إن علقت منصة الصوت
  /// (أو لم ترد) لا يتجمد التطبيق بانتظارها أبداً.
  static const _opTimeout = Duration(seconds: 3);

  Future<void> _guard(Future<void> Function() fn) async {
    try {
      await fn().timeout(_opTimeout);
    } catch (_) {}
  }

  bool get lullabyPlaying => _lullabyPlayer?.playing ?? false;
  String? get currentLullaby => _currentLullaby;

  /// هل البث الحي الواصل يعمل الآن؟
  bool get livePlaying => _liveChannel.isStarted;
  bool get talkPlaying => _talkChannel.isStarted;
  int get liveChunksFed => _liveChannel.chunksFed;
  int get talkChunksFed => _talkChannel.chunksFed;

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
  Future<bool> playLullaby(String asset) async {
    try {
      _lullabyPlayer ??= AudioPlayer();
      final player = _lullabyPlayer!;
      var ok = true;
      await _guard(() async {
        await player.setLoopMode(LoopMode.all);
        await player.setAsset(asset);
        await player.play();
      });
      if (!player.playing) ok = false;
      _currentLullaby = ok ? asset : null;
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// إعادة استدعائها بنفس الملف توقفه (تبديل).
  Future<bool> toggleLullaby(String asset) async {
    if (_currentLullaby == asset && lullabyPlaying) {
      await stopLullaby();
      return false;
    }
    return playLullaby(asset);
  }

  Future<void> stopLullaby() async {
    final player = _lullabyPlayer;
    if (player != null) {
      await _guard(() => player.stop());
    }
    _currentLullaby = null;
  }

  /// تغذية البث الحي الواصل من هاتف الطفل بمقطع PCM فور وصوله.
  /// يفتح المشغّل عند أول مقطع ويشغّل المقاطع دون انتظار اكتمال البث.
  void feedLive(Uint8List pcm) => _liveChannel.feed(pcm);

  /// تغذية صوت الوالد الواصل إلى هاتف الطفل («تحدث إلى طفلك»).
  void feedTalk(Uint8List pcm) => _talkChannel.feed(pcm);

  Future<void> stopLiveStream() => _liveChannel.stop();
  Future<void> stopTalkStream() => _talkChannel.stop();

  Future<void> dispose() async {
    await stopAlert();
    await stopLullaby();
    await stopLiveStream();
    await stopTalkStream();
    await _guard(() async {
      await _alertPlayer?.dispose();
      await _lullabyPlayer?.dispose();
    });
  }
}
