import 'package:flutter/material.dart';

import 'screens/monitor_screen.dart';
import 'screens/pair_screen.dart';
import 'screens/role_screen.dart';
import 'services/session.dart';

void main() {
  runApp(const SaharApp());
}

/// سَهَر — مراقبة المولود.
/// واجهتان فقط في التدفق الرئيسي: ربط، ثم متابعة.
class SaharApp extends StatefulWidget {
  const SaharApp({super.key});

  @override
  State<SaharApp> createState() => _SaharAppState();
}

class _SaharAppState extends State<SaharApp> {
  final SaharSession _session = SaharSession();
  bool _paired = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
  }

  void _onSessionChanged() {
    // إذا أُعيد الدور إلى null (تبديل دور/قطع اتصال من الإعدادات)
    // نعود إلى شاشة اختيار الدور.
    if (_session.role == null && _paired) {
      setState(() => _paired = false);
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _session.dispose();
    super.dispose();
  }

  Future<void> _onSelectRole(SaharRole role) async {
    _session.selectRole(role);
    if (role == SaharRole.sender) {
      await _session.startAsSender();
    }
    setState(() => _paired = false);
  }

  Future<void> _onCancelPair() async {
    await _session.switchRole();
    setState(() => _paired = false);
  }

  void _onPaired() {
    setState(() => _paired = true);
  }

  Future<void> _onDisconnect() async {
    await _session.switchRole();
    setState(() => _paired = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سَهَر — مراقبة المولود',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF1B2A4A),
        primaryColor: const Color(0xFF0E7D7A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF80CCDD),
          secondary: Color(0xFFB9A8E8),
          tertiary: Color(0xFFF59E01),
          surface: Color(0xFF24365E),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1B2A4A),
          foregroundColor: Colors.white,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? const Color(0xFF80CCDD)
                : Colors.white70,
          ),
        ),
      ),
      // RTL عربي مضمون دون الاعتماد على حزمة التوطين.
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (context) {
            if (_session.role == null) {
              return RoleScreen(onSelect: _onSelectRole);
            }
            if (!_paired) {
              return PairScreen(
                session: _session,
                onPaired: _onPaired,
                onCancel: _onCancelPair,
              );
            }
            return MonitorScreen(
              session: _session,
              onDisconnect: _onDisconnect,
            );
          },
        ),
      ),
    );
  }
}
