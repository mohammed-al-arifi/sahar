import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

/// الميكروفون الحقيقي عبر حزمة record.
/// - بث PCM خام 16kHz أحادي 16-bit لنقله عبر الشبكة.
/// - بث مستوى الصوت (dB) لكشف البكاء.
class MicService {
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _pcmSub;
  StreamSubscription<Amplitude>? _ampSub;

  /// بث مقاطع PCM الخام الواصلة من الميكروفون.
  final pcmController = StreamController<Uint8List>.broadcast();

  /// مستوى الصوت الحالي موحّد 0..1.
  final levelController = StreamController<double>.broadcast();

  bool _running = false;
  bool get isRunning => _running;

  /// يحوّل قراءة dB (سالبة عادة، -160..0) إلى مستوى 0..1.
  static double normalizeLevel(Amplitude amp) {
    // -60 dB فأهدأ = صمت، 0 dB = أعلى صوت.
    return ((amp.current + 60.0) / 60.0).clamp(0.0, 1.0);
  }

  /// يبدأ التسجيل. يرجع false إذا رُفض الإذن أو تعذّر الميكروفون.
  Future<bool> start() async {
    if (_running) return true;
    try {
      _recorder = AudioRecorder();
      final hasPermission = await _recorder!.hasPermission();
      if (!hasPermission) return false;
      final stream = await _recorder!.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );
      _pcmSub = stream.listen(
        pcmController.add,
        onError: (_) {},
        cancelOnError: false,
      );
      _ampSub = _recorder!
          .onAmplitudeChanged(const Duration(milliseconds: 200))
          .listen(
        (amp) => levelController.add(normalizeLevel(amp)),
        onError: (_) {},
        cancelOnError: false,
      );
      _running = true;
      return true;
    } catch (_) {
      await stop();
      return false;
    }
  }

  Future<void> stop() async {
    _running = false;
    await _pcmSub?.cancel();
    await _ampSub?.cancel();
    _pcmSub = null;
    _ampSub = null;
    try {
      await _recorder?.stop();
    } catch (_) {}
    try {
      await _recorder?.dispose();
    } catch (_) {}
    _recorder = null;
  }
}
