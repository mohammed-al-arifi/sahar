import 'package:flutter_test/flutter_test.dart';
import 'package:sahar_complete/services/cry_detector.dart';

void main() {
  final base = DateTime(2026, 12, 6, 22, 0, 0);

  group('CryDetector', () {
    test('لا يبكي تحت العتبة مهما طال الوقت', () {
      final detector = CryDetector(sensitivity: 0.5);
      // العتبة عند حساسية 0.5 هي 0.575 — مستوى 0.4 تحتها.
      var changed = false;
      for (var i = 0; i < 10; i++) {
        changed =
            detector.feed(0.4, base.add(Duration(seconds: i))) || changed;
      }
      expect(changed, isFalse);
      expect(detector.isCrying, isFalse);
    });

    test('يبكي بعد ثانيتين متواصلتين فوق العتبة', () {
      final detector = CryDetector(sensitivity: 0.5);
      expect(detector.feed(0.9, base), isFalse);
      expect(detector.isCrying, isFalse);
      expect(detector.feed(0.9, base.add(const Duration(seconds: 1))),
          isFalse);
      expect(detector.isCrying, isFalse);
      // عند الثانية الثانية يتحول.
      expect(detector.feed(0.9, base.add(const Duration(seconds: 2))),
          isTrue);
      expect(detector.isCrying, isTrue);
    });

    test('لا يبكي إذا انقطع الصوت قبل اكتمال الثانيتين', () {
      final detector = CryDetector(sensitivity: 0.5);
      detector.feed(0.9, base);
      detector.feed(0.9, base.add(const Duration(seconds: 1)));
      detector.feed(0.1, base.add(const Duration(milliseconds: 1500)));
      detector.feed(0.9, base.add(const Duration(seconds: 2)));
      detector.feed(0.9, base.add(const Duration(seconds: 3)));
      // العدّاد أُعيد من الصفر عند الانقطاع؛ ثانيتان كاملتان لم تكتملا بعد.
      expect(detector.isCrying, isFalse);
    });

    test('يعود للنوم بعد 3 ثوانٍ متواصلة تحت العتبة', () {
      final detector = CryDetector(sensitivity: 0.5);
      detector.feed(0.9, base);
      detector.feed(0.9, base.add(const Duration(seconds: 2)));
      expect(detector.isCrying, isTrue);
      // ثانيتان تحت العتبة لا تكفيان.
      expect(detector.feed(0.1, base.add(const Duration(seconds: 4))),
          isFalse);
      expect(detector.isCrying, isTrue);
      expect(detector.feed(0.1, base.add(const Duration(seconds: 6))),
          isFalse);
      expect(detector.isCrying, isTrue);
      // عند اكتمال 3 ثوانٍ متواصلة تحت العتبة يعود للنوم.
      expect(detector.feed(0.1, base.add(const Duration(seconds: 7))),
          isTrue);
      expect(detector.isCrying, isFalse);
    });

    test('الحساسية العالية تخفّض العتبة', () {
      final low = CryDetector(sensitivity: 0.0);
      final high = CryDetector(sensitivity: 1.0);
      expect(low.threshold, 0.85);
      expect(high.threshold, closeTo(0.30, 0.001));
      // مستوى 0.5 يبكي مع حساسية عالية ولا يبكي مع حساسية منخفضة.
      expect(high.feed(0.5, base), isFalse); // يحتاج ثانيتين أولاً.
      expect(high.feed(0.5, base.add(const Duration(seconds: 2))), isTrue);
      low.feed(0.5, base);
      low.feed(0.5, base.add(const Duration(seconds: 2)));
      expect(low.isCrying, isFalse);
    });

    test('reset يعيد الحالة إلى النوم', () {
      final detector = CryDetector(sensitivity: 0.5);
      detector.feed(0.9, base);
      detector.feed(0.9, base.add(const Duration(seconds: 2)));
      expect(detector.isCrying, isTrue);
      detector.reset();
      expect(detector.isCrying, isFalse);
    });
  });
}
