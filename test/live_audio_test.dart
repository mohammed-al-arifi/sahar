import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sahar_complete/services/audio_service.dart';
import 'package:sahar_complete/services/live_audio.dart';
import 'package:sahar_complete/services/sahar_protocol.dart';
import 'package:sahar_complete/services/session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // just_audio بلا تنفيذ أصلي في الاختبار؛ امتصاص قناته كما في widget_test.
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.just_audio.methods'),
      (MethodCall call) async => <dynamic, dynamic>{},
    );
  });

  group('بروتوكول التهويدة عن بُعد', () {
    test('ترميز وفك lullaby يحافظ على الاسم وحالة التشغيل', () {
      final on = SaharMessage.lullaby('assets/rain.wav', true);
      expect(on.type, 'lullaby');
      expect(on.lullabyName, 'assets/rain.wav');
      expect(on.lullabyOn, isTrue);
      final decodedOn = SaharMessage.decode(on.encode());
      expect(decodedOn.type, 'lullaby');
      expect(decodedOn.lullabyName, 'assets/rain.wav');
      expect(decodedOn.lullabyOn, isTrue);

      final off = SaharMessage.lullaby('assets/rain.wav', false);
      final decodedOff = SaharMessage.decode(off.encode());
      expect(decodedOff.lullabyOn, isFalse);
      expect(decodedOff.lullabyName, 'assets/rain.wav');
    });

    test('رسالة audio تحافظ على البايتات ذهاباً وإياباً', () {
      final bytes = Uint8List.fromList([0, 1, 2, 3, 255, 128, 64]);
      final decoded = SaharMessage.decode(SaharMessage.audio(bytes).encode());
      expect(decoded.type, 'audio');
      // فك base64 يدوياً كما تفعل الجلسة.
      final roundTripped = SaharMessage.audio(bytes);
      expect(roundTripped.data['data'], isNotEmpty);
      expect(decoded.data['data'], roundTripped.data['data']);
    });
  });

  group('مصدر البث الحي في الذاكرة', () {
    test('يبدأ ويغذى ويتوقف ويعد المقاطع والبايتات', () async {
      final sink = MemoryLiveAudioSink();
      expect(sink.isStarted, isFalse);
      sink.feed(Uint8List.fromList([1, 2]));
      expect(sink.chunksFed, 0); // قبل البدء لا يُقبل شيء.
      expect(await sink.start(), isTrue);
      sink.feed(Uint8List.fromList([1, 2, 3, 4]));
      sink.feed(Uint8List.fromList([5, 6]));
      expect(sink.chunksFed, 2);
      expect(sink.bytesFed, 6);
      expect(sink.received.first, [1, 2, 3, 4]);
      await sink.stop();
      expect(sink.isStarted, isFalse);
    });
  });

  group('SaharAudioService — البث الحي المتدفق', () {
    test('feedLive قبل اكتمال الفتح يُحفظ ويُغذى فور البدء', () async {
      final live = MemoryLiveAudioSink();
      final audio = SaharAudioService(liveSink: live);
      // أول مقطع يصل قبل أن يفتح المشغّل: يُحفظ في الطابور.
      audio.feedLive(Uint8List.fromList([10, 20, 30, 40]));
      expect(audio.liveChunksFed, 0);
      await Future.delayed(const Duration(milliseconds: 100));
      expect(audio.livePlaying, isTrue);
      expect(audio.liveChunksFed, 1);
      expect(live.received.single, [10, 20, 30, 40]);
      // المقاطع اللاحقة تُغذى فوراً دون انتظار.
      audio.feedLive(Uint8List.fromList([50, 60]));
      expect(audio.liveChunksFed, 2);
      await audio.stopLiveStream();
      expect(audio.livePlaying, isFalse);
      await audio.dispose();
    });

    test('feedTalk يغذى مستقلاً عن feedLive', () async {
      final live = MemoryLiveAudioSink();
      final talk = MemoryLiveAudioSink();
      final audio = SaharAudioService(liveSink: live, talkSink: talk);
      audio.feedTalk(Uint8List.fromList([7, 8, 9, 10]));
      await Future.delayed(const Duration(milliseconds: 100));
      expect(audio.talkChunksFed, 1);
      expect(audio.liveChunksFed, 0);
      expect(talk.received.single, [7, 8, 9, 10]);
      await audio.dispose();
    });

    test('استبدال المصدر بعد الإنشاء يحدّث القناة', () async {
      final audio = SaharAudioService();
      final fake = MemoryLiveAudioSink();
      audio.liveSink = fake;
      audio.feedLive(Uint8List.fromList([1, 2]));
      await Future.delayed(const Duration(milliseconds: 100));
      expect(fake.chunksFed, 1);
      await audio.dispose();
    });
  });

  group('SaharSession — توجيه الصوت الواصل', () {
    test('رسالة audio الواردة تصل إلى مشغّل البث الحي بالبايتات نفسها',
        () async {
      final session = SaharSession();
      final fake = MemoryLiveAudioSink();
      session.audio.liveSink = fake;
      session.selectRole(SaharRole.receiver);
      session.applyIncoming(
          SaharMessage.audio(Uint8List.fromList([11, 22, 33, 44])));
      await Future.delayed(const Duration(milliseconds: 100));
      expect(fake.chunksFed, 1);
      expect(fake.received.single, [11, 22, 33, 44]);
      await session.disconnect();
    });

    test('إيقاف الصوت البعيد يمنع تغذية المشغّل', () async {
      final session = SaharSession();
      final fake = MemoryLiveAudioSink();
      session.audio.liveSink = fake;
      session.selectRole(SaharRole.receiver);
      session.setRemoteSound(false);
      session.applyIncoming(
          SaharMessage.audio(Uint8List.fromList([11, 22])));
      await Future.delayed(const Duration(milliseconds: 100));
      expect(fake.chunksFed, 0);
      await session.disconnect();
    });

    test('toggleRemoteLullaby يرفض دون اتصال', () async {
      final session = SaharSession();
      session.selectRole(SaharRole.receiver);
      expect(await session.toggleRemoteLullaby('assets/rain.wav'), isFalse);
      expect(session.remoteLullabyPlaying, isFalse);
      await session.disconnect();
    });
  });

  group('SaharSession — تهويدة عن بُعد عبر loopback حقيقي', () {
    test('أمر الوالد يصل إلى هاتف الطفل ويُسجَّل، ثم أمر الإيقاف يصل',
        () async {
      final sender = SaharSession();
      sender.selectRole(SaharRole.sender);
      // الميكروفون غير متاح في بيئة الاختبار؛ السيرفر يبدأ مع ذلك.
      await sender.startAsSender();
      expect(sender.pin, isNotEmpty);

      final receiver = SaharSession();
      receiver.selectRole(SaharRole.receiver);
      final connected = await receiver.connectAsReceiver(
          '127.0.0.1', sender.pin);
      expect(connected, isTrue);

      // تشغيل تهويدة عن بُعد.
      expect(
          await receiver.toggleRemoteLullaby('assets/rain.wav'), isTrue);
      expect(receiver.remoteLullabyPlaying, isTrue);
      expect(receiver.remoteLullabyAsset, 'assets/rain.wav');
      await Future.delayed(const Duration(milliseconds: 500));
      expect(
        sender.log.any((e) => e.text.contains('الوالد شغّل تهويدة')),
        isTrue,
      );

      // إيقافها من الوالد.
      expect(
          await receiver.toggleRemoteLullaby('assets/rain.wav'), isTrue);
      expect(receiver.remoteLullabyPlaying, isFalse);
      await Future.delayed(const Duration(milliseconds: 500));
      expect(
        sender.log.any((e) => e.text.contains('الوالد أوقف التهويدة')),
        isTrue,
      );

      await receiver.disconnect();
      await sender.disconnect();
    });

    test('صوت الوالد (talk) يصل إلى مشغّل هاتف الطفل بالبايتات نفسها',
        () async {
      final sender = SaharSession();
      sender.selectRole(SaharRole.sender);
      await sender.startAsSender();
      final talkFake = MemoryLiveAudioSink();
      sender.audio.talkSink = talkFake;

      final receiver = SaharSession();
      receiver.selectRole(SaharRole.receiver);
      await receiver.connectAsReceiver('127.0.0.1', sender.pin);

      receiver.sendTalkChunk(Uint8List.fromList([21, 22, 23, 24]));
      await Future.delayed(const Duration(milliseconds: 500));
      expect(talkFake.chunksFed, 1);
      expect(talkFake.received.single, [21, 22, 23, 24]);

      await receiver.disconnect();
      await sender.disconnect();
    });
  });
}
