import 'package:flutter/material.dart';

import '../services/session.dart';

/// شاشة اختيار الدور: غرفة الطفل (مُرسل) أو هاتف الوالد (مستقبل).
class RoleScreen extends StatelessWidget {
  final void Function(SaharRole role) onSelect;

  const RoleScreen({super.key, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 32),
              const Text(
                'سَهَر',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFB9A8E8),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'عينك على صغيرك وأنت نائم',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, color: Colors.white70),
              ),
              const SizedBox(height: 48),
              const Text(
                'اختر دور هذا الهاتف:',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              _RoleCard(
                key: const Key('role_sender'),
                title: 'غرفة الطفل',
                subtitle: 'مُرسل — هذا الهاتف بجانب الطفل ويرسل الصوت',
                icon: Icons.bedroom_baby,
                onTap: () => onSelect(SaharRole.sender),
              ),
              const SizedBox(height: 16),
              _RoleCard(
                key: const Key('role_receiver'),
                title: 'هاتف الوالد',
                subtitle: 'مستقبل — هذا الهاتف معك ويستقبل الصوت والتنبيه',
                icon: Icons.phone_android,
                onTap: () => onSelect(SaharRole.receiver),
              ),
              const Spacer(),
              const Text(
                'يعمل دون إنترنت على الشبكة المحلية أو الهوت سبوت',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _RoleCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF24365E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Icon(icon, size: 44, color: const Color(0xFF80CCDD)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
