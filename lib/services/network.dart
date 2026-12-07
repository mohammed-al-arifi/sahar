// نقطة الدخول الموحّدة لطبقة الشبكة:
// - على الهاتف (dart:io متاح): التنفيذ الحقيقي.
// - على الويب: بدائل تعرض رسالة واضحة دون كسر البناء.
export 'network_api.dart';
export 'network_stub.dart' if (dart.library.io) 'network_io.dart';
