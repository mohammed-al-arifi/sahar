import 'package:flutter/foundation.dart';

/// إعدادات سَهَر (في الذاكرة أثناء التشغيل).
class SaharSettings extends ChangeNotifier {
  /// التنبيهات عند البكاء (صوت + اهتزاز).
  bool alertsEnabled = true;

  /// نقل الصوت الحي من هاتف الطفل إلى الوالد.
  bool soundTransmissionEnabled = true;

  /// الاهتزاز عند التنبيه.
  bool vibrationEnabled = true;

  /// حساسية كشف البكاء 0..1 (0.5 افتراضياً).
  double sensitivity = 0.5;

  /// الضوء الليلي الدافئ.
  bool nightLightOn = false;

  /// كتم التنبيهات مؤقتاً من واجهة المتابعة.
  bool alertsMuted = false;

  void setAlerts(bool v) {
    alertsEnabled = v;
    notifyListeners();
  }

  void setSoundTransmission(bool v) {
    soundTransmissionEnabled = v;
    notifyListeners();
  }

  void setVibration(bool v) {
    vibrationEnabled = v;
    notifyListeners();
  }

  void setSensitivity(double v) {
    sensitivity = v.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setNightLight(bool v) {
    nightLightOn = v;
    notifyListeners();
  }

  void setAlertsMuted(bool v) {
    alertsMuted = v;
    notifyListeners();
  }
}
