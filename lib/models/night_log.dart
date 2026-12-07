/// حدث واحد في سجل الليلة.
class NightEvent {
  final DateTime time;
  final String text;

  /// true إذا كان الحدث بكاءً، false لحدث عادي (نوم، اتصال...).
  final bool isCry;

  const NightEvent({
    required this.time,
    required this.text,
    this.isCry = false,
  });

  /// وقت الحدث بصيغة ساعة:دقيقة.
  String get timeText {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
