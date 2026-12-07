import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/session.dart';

/// واجهة الربط — الواجهة الأولى من واجهتين.
/// المُرسل: يعرض رمزاً حقيقياً من 4 أرقام وعنوانه المحلي.
/// المستقبل: يختار جهازاً مكتشفاً أو يدخل IP يدوياً، ثم يدخل الرمز.
class PairScreen extends StatefulWidget {
  final SaharSession session;
  final VoidCallback onPaired;
  final VoidCallback onCancel;

  const PairScreen({
    super.key,
    required this.session,
    required this.onPaired,
    required this.onCancel,
  });

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  final _ipController = TextEditingController();
  final _pinController = TextEditingController();
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    if (widget.session.isReceiver) {
      widget.session.startDiscovery();
    }
  }

  @override
  void dispose() {
    _ipController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_connecting) return;
    setState(() => _connecting = true);
    final ok = await widget.session.connectAsReceiver(
      _ipController.text.trim(),
      _pinController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _connecting = false);
    if (ok) widget.onPaired();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ربط الهاتفين'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.onCancel,
        ),
      ),
      body: ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          if (widget.session.isSender) return _buildSender();
          return _buildReceiver();
        },
      ),
    );
  }

  Widget _buildSender() {
    final session = widget.session;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'هذا الهاتف هو غرفة الطفل',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'أدخل هذا الرقم في هاتف الوالد:',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28),
            decoration: BoxDecoration(
              color: const Color(0xFF24365E),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFB9A8E8), width: 2),
            ),
            child: Text(
              session.pin.isEmpty ? '....' : session.pin,
              key: const Key('pair_pin_display'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.bold,
                letterSpacing: 12,
                color: Color(0xFFB9A8E8),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'عنوان هذا الهاتف: ${session.localIp}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 8),
          Text(
            session.connected
                ? 'متصل بهاتف الوالد'
                : 'بانتظار اتصال هاتف الوالد...',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: session.connected
                  ? const Color(0xFF0E7D7A)
                  : const Color(0xFFF59E01),
            ),
          ),
          if (session.lastError != null) ...[
            const SizedBox(height: 12),
            Text(
              session.lastError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFF59E01)),
            ),
          ],
          const Spacer(),
          ElevatedButton(
            onPressed: session.connected ? widget.onPaired : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0E7D7A),
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: const Text(
              'ابدأ المتابعة',
              style: TextStyle(fontSize: 18),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: widget.onCancel,
            child: const Text('إلغاء وتغيير الدور'),
          ),
        ],
      ),
    );
  }

  Widget _buildReceiver() {
    final session = widget.session;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'هذا الهاتف هو هاتف الوالد',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'اختر هاتف الطفل من القائمة، أو أدخل عنوانه يدوياً، ثم أدخل الرقم الظاهر فيه:',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 24),
          if (session.discovered.isEmpty)
            const Card(
              color: Color(0xFF24365E),
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'جارٍ البحث عن هاتف الطفل على الشبكة... تأكد أن الهاتفين على نفس الهوت سبوت.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...session.discovered.map(
              (server) => Card(
                color: const Color(0xFF24365E),
                child: ListTile(
                  title: Text('${server.name} — ${server.ip}'),
                  subtitle: const Text('اضغط لاختيار هذا الهاتف'),
                  trailing: _ipController.text.trim() == server.ip
                      ? const Icon(Icons.check, color: Color(0xFF0E7D7A))
                      : null,
                  onTap: () {
                    setState(() => _ipController.text = server.ip);
                  },
                ),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('ip_field'),
            controller: _ipController,
            keyboardType: TextInputType.text,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'عنوان هاتف الطفل (IP)',
              hintText: 'مثال: 192.168.43.10',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('pin_field'),
            controller: _pinController,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textDirection: TextDirection.ltr,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'رمز الربط (4 أرقام)',
              hintText: 'الرقم الظاهر في هاتف الطفل',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          if (session.lastError != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E01).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF59E01)),
              ),
              child: Text(
                session.lastError!,
                key: const Key('pair_error'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFF59E01)),
              ),
            ),
          const SizedBox(height: 16),
          ElevatedButton(
            key: const Key('connect_button'),
            onPressed: _connecting ? null : _connect,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0E7D7A),
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: Text(
              _connecting ? 'جارٍ الاتصال...' : 'ربط',
              style: const TextStyle(fontSize: 18),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: widget.onCancel,
            child: const Text('إلغاء وتغيير الدور'),
          ),
        ],
      ),
    );
  }
}
