/// كاشف بكاء خالص Dart (بدون أي اعتماد على المنصة) وقابل للاختبار.
///
/// القاعدة:
/// - مستوى صوت فوق العتبة بشكل مستمر لمدة ثانيتين = الطفل يبكي.
/// - مستوى صوت تحت العتبة بشكل مستمر لمدة ثلاث ثوانٍ = عاد للنوم.
///
/// العتبة تُحسب من الحساسية (0..1):
///   حساسية 0 (منخفضة) -> عتبة 0.85 (لا يلتقط إلا الصوت العالي جداً).
///   حساسية 1 (عالية)  -> عتبة 0.30 (يلتقط الأصوات الأخفت).
///   حساسية 0.5 (افتراضية) -> عتبة 0.575.
///
/// المستوى المدخل موحّد 0..1 (0 = صمت، 1 = أعلى صوت).
class CryDetector {
  /// الحساسية 0..1.
  final double sensitivity;

  static const Duration cryAfter = Duration(seconds: 2);
  static const Duration sleepAfter = Duration(seconds: 3);

  DateTime? _aboveSince;
  DateTime? _belowSince;
  bool _isCrying = false;

  CryDetector({this.sensitivity = 0.5})
      : assert(sensitivity >= 0.0 && sensitivity <= 1.0);

  /// العتبة الحالية حسب الحساسية.
  double get threshold => 0.85 - sensitivity * 0.55;

  bool get isCrying => _isCrying;

  /// يغذّي الكاشف بمستوى جديد عند لحظة [now].
  /// يرجع true فقط عند تغيّر الحالة (بدأ البكاء أو عاد للنوم).
  bool feed(double level, DateTime now) {
    final above = level >= threshold;
    if (above) {
      _belowSince = null;
      _aboveSince ??= now;
      if (!_isCrying &&
          now.difference(_aboveSince!) >= cryAfter) {
        _isCrying = true;
        return true;
      }
    } else {
      _aboveSince = null;
      _belowSince ??= now;
      if (_isCrying &&
          now.difference(_belowSince!) >= sleepAfter) {
        _isCrying = false;
        return true;
      }
    }
    return false;
  }

  void reset() {
    _aboveSince = null;
    _belowSince = null;
    _isCrying = false;
  }
}
