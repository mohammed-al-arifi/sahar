import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahar_complete/services/sahar_protocol.dart';

void main() {
  group('SaharMessage', () {
    test('ترميز وفك hello', () {
      final msg = SaharMessage.hello('2458', 'parent');
      final decoded = SaharMessage.decode(msg.encode().trim());
      expect(decoded.type, 'hello');
      expect(decoded.code, '2458');
      expect(decoded.data['role'], 'parent');
    });

    test('ترميز وفك level و cry', () {
      final level = SaharMessage.decode(
          SaharMessage.level(0.73).encode().trim());
      expect(level.type, 'level');
      expect(level.levelValue, closeTo(0.73, 0.001));

      final cry = SaharMessage.decode(
          SaharMessage.cry(true).encode().trim());
      expect(cry.type, 'cry');
      expect(cry.cryingValue, isTrue);
    });

    test('ترميز وفك audio يحافظ على البايتات', () {
      final bytes = [0, 1, 2, 127, 128, 255, 34, 56];
      final decoded = SaharMessage.decode(
          SaharMessage.audio(bytes).encode().trim());
      expect(decoded.type, 'audio');
      expect(base64Decode(decoded.data['data'] as String), bytes);
    });

    test('ترميز وفك ok و error و bye', () {
      expect(
          SaharMessage.decode(SaharMessage.ok().encode().trim()).type, 'ok');
      final err =
          SaharMessage.decode(SaharMessage.error('wrong_code').encode().trim());
      expect(err.type, 'error');
      expect(err.reason, 'wrong_code');
      expect(
          SaharMessage.decode(SaharMessage.bye().encode().trim()).type, 'bye');
    });

    test('الترميز سطر واحد ينتهي بـ newline', () {
      final encoded = SaharMessage.level(0.5).encode();
      expect(encoded.endsWith('\n'), isTrue);
      expect(encoded.trim().contains('\n'), isFalse);
    });
  });

  group('PIN', () {
    test('صيغة الرمز الصحيحة', () {
      expect(isValidPinFormat('2458'), isTrue);
      expect(isValidPinFormat('0000'), isTrue);
      expect(isValidPinFormat('9999'), isTrue);
    });

    test('صيغ مرفوضة', () {
      expect(isValidPinFormat('258'), isFalse); // 3 أرقام
      expect(isValidPinFormat('24580'), isFalse); // 5 أرقام
      expect(isValidPinFormat('24a8'), isFalse); // حرف
      expect(isValidPinFormat(''), isFalse);
      expect(isValidPinFormat(' 258'), isFalse);
    });

    test('generatePin ينتج 4 أرقام دائماً', () {
      for (var i = 0; i < 200; i++) {
        final pin = generatePin();
        expect(isValidPinFormat(pin), isTrue, reason: 'pin=$pin');
        expect(pin.startsWith('0'), isFalse); // 1000..9999
      }
    });
  });
}
