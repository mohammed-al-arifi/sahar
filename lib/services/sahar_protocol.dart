import 'dart:convert';
import 'dart:math';

/// بروتوكول سَهَر المحلي: رسائل JSON مفصولة بسطر واحد عبر TCP.
/// أنواع الرسائل:
///   hello {code, role}   أول رسالة من المستقبل، تحمل رمز الربط.
///   ok    {}             قبول الاتصال بعد التحقق من الرمز.
///   error {reason}       رفض الاتصال (رمز خاطئ غالباً) ثم يُغلق.
///   level {value}        مستوى الصوت الحالي 0..1.
///   cry   {crying}       تغيّر حالة البكاء (true = يبكي، false = عاد للنوم).
///   audio {data}         مقطع صوت PCM خام مشفّر base64.
///   talk  {data}         مقطع صوت من الوالد إلى الطفل (تحدث إلى طفلك).
///   lullaby {name, on}   أمر تهويدة عن بُعد: الوالد يطلب من هاتف الطفل
///                        تشغيل تهويدة محلياً (on=true) أو إيقافها (false).
///                        بلا هذا النوع كان زر التهويدة عند الوالد يشغّلها
///                        في هاتفه هو فقط ولا تصل للطفل أبداً.
///   bye   {}             إغلاق ودود للاتصال.
class SaharMessage {
  final String type;
  final Map<String, dynamic> data;

  const SaharMessage(this.type, [this.data = const {}]);

  Map<String, dynamic> toJson() => {'type': type, ...data};

  /// سطر واحد جاهز للإرسال عبر المقبس (مع \n في النهاية).
  String encode() => '${jsonEncode(toJson())}\n';

  static SaharMessage decode(String line) {
    final map = jsonDecode(line) as Map<String, dynamic>;
    final type = map['type'] as String? ?? '';
    final data = Map<String, dynamic>.from(map)..remove('type');
    return SaharMessage(type, data);
  }

  // مصنّعات مختصرة.
  factory SaharMessage.hello(String code, String role) =>
      SaharMessage('hello', {'code': code, 'role': role});

  factory SaharMessage.ok() => const SaharMessage('ok');

  factory SaharMessage.error(String reason) =>
      SaharMessage('error', {'reason': reason});

  factory SaharMessage.level(double value) =>
      SaharMessage('level', {'value': value.clamp(0.0, 1.0)});

  factory SaharMessage.cry(bool crying) =>
      SaharMessage('cry', {'crying': crying});

  factory SaharMessage.audio(List<int> pcmBytes) =>
      SaharMessage('audio', {'data': base64Encode(pcmBytes)});

  factory SaharMessage.talk(List<int> pcmBytes) =>
      SaharMessage('talk', {'data': base64Encode(pcmBytes)});

  factory SaharMessage.lullaby(String asset, bool on) =>
      SaharMessage('lullaby', {'name': asset, 'on': on});

  factory SaharMessage.bye() => const SaharMessage('bye');

  double get levelValue => (data['value'] as num?)?.toDouble() ?? 0.0;
  bool get cryingValue => data['crying'] as bool? ?? false;
  String get lullabyName => data['name'] as String? ?? '';
  bool get lullabyOn => data['on'] as bool? ?? false;
  String get reason => data['reason'] as String? ?? '';
  String get code => data['code'] as String? ?? '';
}

/// رمز الربط: 4 أرقام بالضبط.
bool isValidPinFormat(String pin) =>
    pin.length == 4 && pin.codeUnits.every((c) => c >= 48 && c <= 57);

/// توليد رمز عشوائي من 4 أرقام (1000..9999).
String generatePin([Random? random]) {
  final r = random ?? Random.secure();
  return (1000 + r.nextInt(9000)).toString();
}

/// منافذ سَهَر المحلية الثابتة.
class SaharPorts {
  static const int tcp = 4789; // خادم TCP في هاتف الطفل.
  static const int udp = 4790; // بث الاكتشاف UDP.
}
