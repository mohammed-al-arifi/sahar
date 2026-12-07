import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sahar_complete/screens/monitor_screen.dart';
import 'package:sahar_complete/screens/pair_screen.dart';
import 'package:sahar_complete/screens/role_screen.dart';
import 'package:sahar_complete/services/network_io.dart';
import 'package:sahar_complete/services/sahar_protocol.dart';
import 'package:sahar_complete/services/session.dart';

Widget wrap(Widget child) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    );

void main() {
  // في بيئة الاختبار لا يوجد تنفيذ أصلي لـ just_audio؛
  // امتصاص استدعاءات قناته حتى لا تتحول إلى أخطاء غير ملتقطة
  // (just_audio يستدعي disposeAllPlayers عند إنشاء أول مشغّل).
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.just_audio.methods'),
      // الكود المولَّد في just_audio يفعل `result!` على الرد،
      // لذلك نرجع خريطة فارغة بدل null.
      (MethodCall call) async => <dynamic, dynamic>{},
    );
  });

  group('RoleScreen', () {
    testWidgets('تعرض الدورين وتستدعي الاختيار', (tester) async {
      SaharRole? chosen;
      await tester.pumpWidget(
        wrap(RoleScreen(onSelect: (r) => chosen = r)),
      );
      expect(find.text('غرفة الطفل'), findsOneWidget);
      expect(find.text('هاتف الوالد'), findsOneWidget);
      expect(find.text('سَهَر'), findsOneWidget);
      await tester.tap(find.byKey(const Key('role_sender')));
      expect(chosen, SaharRole.sender);
      await tester.tap(find.byKey(const Key('role_receiver')));
      expect(chosen, SaharRole.receiver);
    });
  });

  group('PairScreen — المُرسل', () {
    testWidgets('تعرض رمزاً حقيقياً من 4 أرقام', (tester) async {
      final session = SaharSession();
      session.selectRole(SaharRole.sender);
      // استدعاءات الشبكة/الميكروفون الحقيقية تحتاج runAsync داخل testWidgets،
      // لأن منطقة الاختبار الوهمية توقف قنوات المنصة حتى pump.
      final started = await tester.runAsync(() => session.startAsSender());
      expect(started, isTrue);
      expect(isValidPinFormat(session.pin), isTrue);

      await tester.pumpWidget(
        wrap(PairScreen(
          session: session,
          onPaired: () {},
          onCancel: () {},
        )),
      );
      await tester.pump();
      final pinFinder = find.byKey(const Key('pair_pin_display'));
      expect(pinFinder, findsOneWidget);
      final pinText = tester.widget<Text>(pinFinder).data ?? '';
      expect(isValidPinFormat(pinText), isTrue);
      expect(pinText, session.pin);
      expect(find.text('بانتظار اتصال هاتف الوالد...'), findsOneWidget);

      await tester.runAsync(() => session.disconnect());
    });
  });

  group('PairScreen — المستقبل', () {
    late SaharServerImpl server;

    setUp(() async {
      server = SaharServerImpl();
      await server.start(bindAddress: '127.0.0.1');
    });

    tearDown(() async {
      await server.stop();
    });

    testWidgets('رمز خاطئ يُظهر خطأ ولا ينتقل للمتابعة', (tester) async {
      var paired = false;
      final session = SaharSession();
      session.selectRole(SaharRole.receiver);

      await tester.pumpWidget(
        wrap(PairScreen(
          session: session,
          onPaired: () => paired = true,
          onCancel: () {},
        )),
      );
      await tester.pump();

      await tester.enterText(
          find.byKey(const Key('ip_field')), '127.0.0.1');
      await tester.enterText(find.byKey(const Key('pin_field')), '0000');
      expect(find.byKey(const Key('connect_button')), findsOneWidget);
      // الاتصال الشبكي الحقيقي يجب أن يعمل داخل runAsync؛
      // معالج زر الربط يستدعي الدالة نفسها.
      final ok = await tester.runAsync(
          () => session.connectAsReceiver('127.0.0.1', '0000'));
      await tester.pump();

      expect(ok, isFalse);
      expect(paired, isFalse);
      expect(find.byKey(const Key('pair_error')), findsOneWidget);
      expect(find.textContaining('غير صحيح'), findsOneWidget);

      await tester.runAsync(() async {
        await session.stopDiscovery();
        await session.disconnect();
      });
    });

    testWidgets('رمز صحيح ينتقل للمتابعة', (tester) async {
      final session = SaharSession();
      session.selectRole(SaharRole.receiver);

      await tester.pumpWidget(
        wrap(PairScreen(
          session: session,
          onPaired: () {},
          onCancel: () {},
        )),
      );
      await tester.pump();

      await tester.enterText(
          find.byKey(const Key('ip_field')), '127.0.0.1');
      await tester.enterText(
          find.byKey(const Key('pin_field')), server.pin);
      expect(find.byKey(const Key('connect_button')), findsOneWidget);
      final ok = await tester.runAsync(
          () => session.connectAsReceiver('127.0.0.1', server.pin));
      await tester.pump();

      expect(ok, isTrue);
      expect(session.connected, isTrue);

      await tester.runAsync(() async {
        await session.stopDiscovery();
        await session.disconnect();
      });
    });
  });

  group('MonitorScreen', () {
    testWidgets('تعرض «نائم بهدوء» ثم «يبكي!» عند حدث بكاء', (tester) async {
      final session = SaharSession();
      session.selectRole(SaharRole.receiver);

      await tester.pumpWidget(
        wrap(MonitorScreen(session: session, onDisconnect: () {})),
      );
      await tester.pump();

      expect(find.text('نائم بهدوء'), findsOneWidget);
      expect(find.text('مرات البكاء الليلة: 0'), findsOneWidget);

      // التنبيه الصوتي يعمل داخل runAsync حتى لا يبقى مؤقّت وهمي معلّقاً.
      await tester.runAsync(() async {
        session.applyIncoming(SaharMessage.cry(true));
      });
      await tester.pump();

      expect(find.text('يبكي!'), findsOneWidget);
      expect(find.text('مرات البكاء الليلة: 1'), findsOneWidget);
      expect(find.textContaining('بدأ الطفل بالبكاء'), findsOneWidget);

      await tester.runAsync(() async {
        session.applyIncoming(SaharMessage.cry(false));
      });
      await tester.pump();
      expect(find.text('نائم بهدوء'), findsOneWidget);

      // مستوى الصوت الواصل يظهر في المقياس.
      session.applyIncoming(SaharMessage.level(0.6));
      await tester.pump();
      expect(find.text('60%'), findsOneWidget);

      await tester.runAsync(() => session.disconnect());
    });
  });
}
