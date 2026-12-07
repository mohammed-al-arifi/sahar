import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/night_log.dart';
import 'audio_service.dart';
import 'cry_detector.dart';
import 'mic_service.dart';
import 'network.dart';
import 'sahar_protocol.dart';
import 'settings.dart';

enum SaharRole { sender, receiver }

/// الجلسة: تربط الدور والشبكة والميكروفون وكاشف البكاء والصوت.
/// الشاشات تستمع إليها عبر ChangeNotifier فتتحدث الواجهة لحظياً.
class SaharSession extends ChangeNotifier {
  final SaharSettings settings = SaharSettings();
  final SaharAudioService audio = SaharAudioService();
  final MicService mic = MicService();

  SaharRole? role;
  bool get isSender => role == SaharRole.sender;
  bool get isReceiver => role == SaharRole.receiver;

  /// متصل بالطرف الآخر (مرسل: يوجد عميل، مستقبل: متصل بالسيرفر).
  bool connected = false;

  /// رمز الربط (طرف المُرسل) وعنوانه المحلي.
  String pin = '';
  String localIp = '';

  /// مستوى الصوت الحي الحالي 0..1.
  double level = 0.0;

  /// هل الطفل يبكي الآن؟
  bool isCrying = false;

  /// عدد مرات البكاء الليلة.
  int cryCount = 0;

  /// سجل الليلة.
  List<NightEvent> log = [];

  /// آخر خطأ يُعرض للمستخدم (null = لا خطأ).
  String? lastError;

  /// أجهزة مكتشفة (طرف المستقبل).
  List<DiscoveredServer> discovered = [];

  /// تشغيل الصوت الواصل لدى المستقبل (زر الصوت في المتابعة).
  bool remoteSoundOn = true;

  SaharServer? _server;
  SaharClient? _client;
  SaharDiscovery? _discovery;
  CryDetector? _detector;
  Timer? _clientWatchTimer;
  DateTime _lastLevelSent = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<double>? _levelSub;
  StreamSubscription<Uint8List>? _pcmSub;
  StreamSubscription<SaharMessage>? _clientMsgSub;
  StreamSubscription<SaharMessage>? _serverMsgSub;
  StreamSubscription<String>? _rejectionSub;
  StreamSubscription<DiscoveredServer>? _discoverySub;

  bool _talking = false;

  /// التهويدة التي طلب الوالد تشغيلها عند الطفل (طرف المستقبل).
  /// null = لا تهويدة عن بُعد تعمل الآن.
  String? remoteLullabyAsset;
  bool get remoteLullabyPlaying => remoteLullabyAsset != null;

  // ---------------------------------------------------------------- دور --
  void selectRole(SaharRole r) {
    role = r;
    lastError = null;
    notifyListeners();
  }

  // ------------------------------------------------------- طرف المُرسل --
  Future<bool> startAsSender() async {
    role = SaharRole.sender;
    lastError = null;
    try {
      _server = createSaharServer();
      await _server!.start();
      pin = _server!.pin;
      localIp = _server!.localIp;
      _server!.startBeacon();
      _log('بدأ البث — رمز الربط $pin');
      _detector = CryDetector(sensitivity: settings.sensitivity);
      _serverMsgSub = _server!.messages.listen(_onServerMessage);
      _rejectionSub = _server!.rejections.listen((reason) {
        _log('محاولة ربط مرفوضة ($reason)');
      });
      _clientWatchTimer =
          Timer.periodic(const Duration(seconds: 1), (_) {
        final hasClient = (_server?.clientCount ?? 0) > 0;
        if (hasClient != connected) {
          connected = hasClient;
          if (connected) _log('اتصل هاتف الوالد');
          notifyListeners();
        }
      });
      final micOk = await mic.start();
      if (!micOk) {
        lastError =
            'تعذّر الوصول إلى الميكروفون — تحقق من الإذن. سيستمر البث بدون صوت.';
        notifyListeners();
      } else {
        _levelSub = mic.levelController.stream.listen(_onLocalLevel);
        _pcmSub = mic.pcmController.stream.listen(_onLocalPcm);
      }
      notifyListeners();
      return true;
    } catch (e) {
      lastError = 'تعذّر بدء البث المحلي: $e';
      notifyListeners();
      return false;
    }
  }

  void _onLocalLevel(double value) {
    level = value;
    final detector = _detector;
    if (detector != null) {
      final changed = detector.feed(value, DateTime.now());
      if (changed) {
        if (detector.isCrying) {
          _onCryStarted();
          _server?.broadcast(SaharMessage.cry(true));
        } else {
          _onCryEnded();
          _server?.broadcast(SaharMessage.cry(false));
        }
      }
    }
    final now = DateTime.now();
    if (now.difference(_lastLevelSent).inMilliseconds >= 200) {
      _lastLevelSent = now;
      _server?.broadcast(SaharMessage.level(value));
    }
    notifyListeners();
  }

  void _onLocalPcm(Uint8List chunk) {
    if (!settings.soundTransmissionEnabled) return;
    _server?.broadcast(SaharMessage.audio(chunk));
  }

  void _onServerMessage(SaharMessage msg) {
    if (msg.type == 'talk') {
      try {
        final bytes = base64Decode(msg.data['data'] as String? ?? '');
        // تشغيل فوري متدفق عبر flutter_sound (لا انتظار لاكتمال البث).
        audio.feedTalk(bytes);
      } catch (_) {}
    } else if (msg.type == 'lullaby') {
      // أمر تهويدة عن بُعد من الوالد: تشغيلها/إيقافها هنا في هاتف الطفل.
      if (msg.lullabyOn && msg.lullabyName.isNotEmpty) {
        _log('الوالد شغّل تهويدة');
        audio.playLullaby(msg.lullabyName);
      } else {
        _log('الوالد أوقف التهويدة');
        audio.stopLullaby();
      }
      notifyListeners();
    }
  }

  // ----------------------------------------------------- طرف المستقبل --
  Future<void> startDiscovery() async {
    try {
      _discovery = createSaharDiscovery();
      await _discovery!.start();
      _discoverySub = _discovery!.found.listen((server) {
        if (!discovered.any((d) => d.ip == server.ip)) {
          discovered = [...discovered, server];
          notifyListeners();
        }
      });
    } catch (e) {
      lastError = 'تعذّر بدء الاكتشاف: $e';
      notifyListeners();
    }
  }

  Future<void> stopDiscovery() async {
    await _discoverySub?.cancel();
    _discoverySub = null;
    await _discovery?.stop();
    _discovery = null;
  }

  /// الاتصال بهاتف الطفل. يرجع true عند النجاح.
  /// الرمز الخاطئ يُرفض برسالة واضحة ولا يُقبل أبداً.
  Future<bool> connectAsReceiver(String ip, String pinCode) async {
    lastError = null;
    notifyListeners();
    if (!isValidPinFormat(pinCode)) {
      lastError = 'الرمز يجب أن يكون 4 أرقام.';
      notifyListeners();
      return false;
    }
    _client = createSaharClient();
    try {
      await _client!.connect(ip, SaharPorts.tcp, pinCode);
    } on SaharAuthException {
      lastError = 'رمز الربط غير صحيح — تأكد من الرقم الظاهر في هاتف الطفل.';
      _client = null;
      notifyListeners();
      return false;
    } on SaharConnectionException catch (e) {
      lastError = e.message;
      _client = null;
      notifyListeners();
      return false;
    } catch (e) {
      lastError = 'تعذّر الاتصال: $e';
      _client = null;
      notifyListeners();
      return false;
    }
    connected = true;
    _log('تم الاتصال بهاتف الطفل');
    _clientMsgSub = _client!.messages.listen(
      applyIncoming,
      onDone: () {
        if (connected) {
          connected = false;
          _log('انقطع الاتصال بهاتف الطفل');
          notifyListeners();
        }
      },
    );
    notifyListeners();
    return true;
  }

  /// معالجة رسالة واردة من الطرف الآخر (تُستخدم من الشبكة ومن الاختبارات).
  void applyIncoming(SaharMessage msg) {
    switch (msg.type) {
      case 'level':
        level = msg.levelValue;
        notifyListeners();
        break;
      case 'cry':
        if (msg.cryingValue && !isCrying) {
          _onCryStarted();
        } else if (!msg.cryingValue && isCrying) {
          _onCryEnded();
        }
        break;
      case 'audio':
        if (!remoteSoundOn) break;
        try {
          final bytes = base64Decode(msg.data['data'] as String? ?? '');
          // تشغيل فوري متدفق عبر flutter_sound (لا انتظار لاكتمال البث).
          audio.feedLive(bytes);
        } catch (_) {}
        break;
    }
  }

  // ------------------------------------------------------------ البكاء --
  void _onCryStarted() {
    isCrying = true;
    cryCount++;
    _log('بدأ الطفل بالبكاء', isCry: true);
    if (settings.alertsEnabled && !settings.alertsMuted) {
      audio.playAlert();
      if (settings.vibrationEnabled) {
        try {
          HapticFeedback.heavyImpact();
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  void _onCryEnded() {
    isCrying = false;
    _log('عاد الطفل للنوم');
    audio.stopAlert();
    notifyListeners();
  }

  // --------------------------------------------------------- تحدث إليه --
  Future<bool> startTalk() async {
    if (!isReceiver || !connected || _talking) return false;
    final ok = await mic.start();
    if (!ok) return false;
    _talking = true;
    _pcmSub = mic.pcmController.stream.listen(sendTalkChunk);
    notifyListeners();
    return true;
  }

  /// إرسال مقطع صوت واحد من الوالد إلى الطفل (يستخدمها startTalk
  /// لكل مقطع ميكروفون، وتستخدمها الاختبارات لمسار talk كاملاً).
  void sendTalkChunk(Uint8List chunk) {
    if (!connected) return;
    _client?.send(SaharMessage.talk(chunk));
  }

  Future<void> stopTalk() async {
    _talking = false;
    await _pcmSub?.cancel();
    _pcmSub = null;
    await mic.stop();
    notifyListeners();
  }

  bool get isTalking => _talking;

  /// زر التهويدة عند الوالد: يرسل أمراً إلى هاتف الطفل فيشغّلها
  /// هناك محلياً (أو يوقفها عند الضغط مرة ثانية). لا يشغّلها في
  /// هاتف الوالد نفسه — هذا كان خطأ الإصدار السابق.
  /// يرجع false إن لم يكن متصلاً.
  Future<bool> toggleRemoteLullaby(String asset) async {
    if (!isReceiver || !connected || _client == null) return false;
    if (remoteLullabyAsset == asset) {
      _client!.send(SaharMessage.lullaby(asset, false));
      remoteLullabyAsset = null;
    } else {
      _client!.send(SaharMessage.lullaby(asset, true));
      remoteLullabyAsset = asset;
    }
    notifyListeners();
    return true;
  }

  // ------------------------------------------------------------ متنوع --
  void setRemoteSound(bool on) {
    remoteSoundOn = on;
    if (!on) {
      audio.stopLiveStream();
    }
    notifyListeners();
  }

  /// إعادة بناء الكاشف عند تغيير الحساسية أثناء التشغيل.
  void refreshDetector() {
    final wasCrying = _detector?.isCrying ?? false;
    _detector = CryDetector(sensitivity: settings.sensitivity);
    if (wasCrying) {
      // نحافظ على حالة البكاء المعلنة حتى يهدأ الصوت فعلاً.
      _detector!.feed(1.0, DateTime.now());
      _detector!.feed(1.0, DateTime.now().add(const Duration(seconds: 3)));
    }
  }

  /// إعادة بناء الواجهة (مثلاً بعد تبديل تهويدة من شاشة المتابعة).
  void refreshUi() => notifyListeners();

  void resetNight() {
    cryCount = 0;
    log = [];
    notifyListeners();
  }

  void _log(String text, {bool isCry = false}) {
    log = [
      ...log,
      NightEvent(time: DateTime.now(), text: text, isCry: isCry),
    ];
    notifyListeners();
  }

  Future<void> disconnect() async {
    await stopTalk();
    await _levelSub?.cancel();
    await _pcmSub?.cancel();
    _levelSub = null;
    _pcmSub = null;
    await mic.stop();
    _clientWatchTimer?.cancel();
    _clientWatchTimer = null;
    await _clientMsgSub?.cancel();
    await _serverMsgSub?.cancel();
    await _rejectionSub?.cancel();
    await _client?.disconnect();
    await _server?.stop();
    _client = null;
    _server = null;
    remoteLullabyAsset = null;
    await audio.stopLiveStream();
    await audio.stopTalkStream();
    await audio.stopLullaby();
    await audio.stopAlert();
    connected = false;
    isCrying = false;
    level = 0.0;
    pin = '';
    notifyListeners();
  }

  Future<void> switchRole() async {
    await disconnect();
    role = null;
    discovered = [];
    notifyListeners();
  }

  @override
  void dispose() {
    disconnect();
    audio.dispose();
    super.dispose();
  }
}
