import 'dart:async';

import 'network_api.dart';
import 'sahar_protocol.dart';

/// بديل الويب: نسخة الويب لا تستطيع فتح ServerSocket (dart:io غير متاح).
/// الشبكة المحلية الحقيقية تعمل في التطبيق المثبّت على الهاتف فقط.
/// هذه البدائل تُبقي بناء الويب يعمل وتعرض رسالة واضحة للمستخدم.
class _StubServer implements SaharServer {
  @override
  String get pin => '----';

  @override
  String get localIp => 'غير متاح في الويب';

  @override
  bool get isRunning => false;

  @override
  int get clientCount => 0;

  @override
  Stream<SaharMessage> get messages => const Stream.empty();

  @override
  Stream<String> get rejections => const Stream.empty();

  @override
  Future<void> start({String? bindAddress}) async {
    throw UnsupportedError(
        'الشبكة المحلية (ServerSocket) غير متاحة في نسخة الويب — ثبّت التطبيق على الهاتف.');
  }

  @override
  Future<void> stop() async {}

  @override
  void broadcast(SaharMessage message) {}

  @override
  void startBeacon({List<String>? targetIps}) {}

  @override
  void stopBeacon() {}
}

class _StubDiscovery implements SaharDiscovery {
  @override
  Stream<DiscoveredServer> get found => const Stream.empty();

  @override
  List<DiscoveredServer> get servers => const [];

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}
}

class _StubClient implements SaharClient {
  @override
  bool get isConnected => false;

  @override
  Stream<SaharMessage> get messages => const Stream.empty();

  @override
  Future<void> connect(String ip, int port, String pin) async {
    throw const SaharConnectionException(
        'الشبكة المحلية غير متاحة في نسخة الويب — ثبّت التطبيق على الهاتف.');
  }

  @override
  void send(SaharMessage message) {}

  @override
  Future<void> disconnect() async {}
}

SaharServer createSaharServer() => _StubServer();
SaharDiscovery createSaharDiscovery() => _StubDiscovery();
SaharClient createSaharClient() => _StubClient();

Future<String> getLocalIpAddress() async => 'غير متاح في الويب';
