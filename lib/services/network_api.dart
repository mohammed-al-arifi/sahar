import 'sahar_protocol.dart';

/// يُرمى عند رفض السيرفر للرمز (رمز خاطئ).
class SaharAuthException implements Exception {
  final String reason;
  const SaharAuthException([this.reason = 'wrong_code']);

  @override
  String toString() => 'SaharAuthException: $reason';
}

/// يُرمى عند تعذّر الوصول إلى السيرفر (لا يوجد جهاز، الشبكة مختلفة...).
class SaharConnectionException implements Exception {
  final String message;
  const SaharConnectionException(this.message);

  @override
  String toString() => 'SaharConnectionException: $message';
}

/// جهاز سَهَر مكتشف على الشبكة المحلية.
class DiscoveredServer {
  final String ip;
  final int port;
  final String name;
  final DateTime lastSeen;

  const DiscoveredServer({
    required this.ip,
    required this.port,
    required this.name,
    required this.lastSeen,
  });

  DiscoveredServer copyWith({DateTime? lastSeen}) => DiscoveredServer(
        ip: ip,
        port: port,
        name: name,
        lastSeen: lastSeen ?? this.lastSeen,
      );
}

/// خادم سَهَر: يعمل في هاتف الطفل (المُرسل).
/// يفتح ServerSocket على المنفذ 4789 ويتحقق من رمز الربط في أول رسالة.
abstract class SaharServer {
  /// رمز الربط المولّد عشوائياً (4 أرقام).
  String get pin;

  /// عنوان IP المحلي الحقيقي للهاتف.
  String get localIp;

  bool get isRunning;
  int get clientCount;

  /// رسائل واردة من عملاء موثّقين (talk / bye ...).
  Stream<SaharMessage> get messages;

  /// محاولات رفضها السيرفر (رمز خاطئ) — للسجل.
  Stream<String> get rejections;

  /// يبدأ الاستماع. [bindAddress] للاختبار (افتراضياً كل الواجهات).
  Future<void> start({String? bindAddress});

  Future<void> stop();

  /// إرسال رسالة لكل العملاء المتصلين.
  void broadcast(SaharMessage message);

  /// بدء بث الاكتشاف UDP كل ثانية.
  /// [targetIps] عناوين إضافية للبث (للاختبار على loopback).
  void startBeacon({List<String>? targetIps});

  void stopBeacon();
}

/// مستمع اكتشاف UDP: يلتقط بث أجهزة سَهَر على الشبكة.
abstract class SaharDiscovery {
  Stream<DiscoveredServer> get found;
  List<DiscoveredServer> get servers;
  Future<void> start();
  Future<void> stop();
}

/// عميل سَهَر: يعمل في هاتف الوالد (المستقبل).
abstract class SaharClient {
  bool get isConnected;
  Stream<SaharMessage> get messages;

  /// يتصل بالسيرفر ويرسل hello مع الرمز.
  /// يرمي [SaharAuthException] عند رمز خاطئ،
  /// و[SaharConnectionException] عند تعذّر الوصول.
  Future<void> connect(String ip, int port, String pin);

  void send(SaharMessage message);
  Future<void> disconnect();
}
