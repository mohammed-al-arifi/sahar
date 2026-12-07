import 'package:flutter/material.dart';

import '../models/night_log.dart';
import '../services/session.dart';
import '../widgets/level_meter.dart';

/// واجهة المتابعة — الواجهة الثانية من واجهتين.
/// حالة الطفل، مستوى الصوت الحي، سجل الليلة، التهويدات، الضوء الليلي، الإعدادات.
class MonitorScreen extends StatelessWidget {
  final SaharSession session;
  final VoidCallback onDisconnect;

  const MonitorScreen({
    super.key,
    required this.session,
    required this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        return Stack(
          children: [
            Scaffold(
              appBar: AppBar(
                title: Text(
                  session.isSender ? 'غرفة الطفل — متابعة' : 'هاتف الوالد — متابعة',
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.call_end),
                    tooltip: 'قطع الاتصال',
                    onPressed: onDisconnect,
                  ),
                ],
              ),
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StatusCard(session: session),
                    const SizedBox(height: 16),
                    _buildButtons(context),
                    const SizedBox(height: 16),
                    _LullabiesPanel(session: session),
                    const SizedBox(height: 16),
                    _SettingsPanel(session: session),
                    const SizedBox(height: 16),
                    _NightLogPanel(session: session),
                  ],
                ),
              ),
            ),
            // الضوء الليلي: طبقة دافئة خافتة فوق كل شيء دون حجب اللمس.
            if (session.settings.nightLightOn)
              IgnorePointer(
                child: Container(
                  color: const Color(0xFFF59E01).withValues(alpha: 0.12),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildButtons(BuildContext context) {
    final settings = session.settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    key: const Key('sound_toggle'),
                    onPressed: () {
                      if (session.isReceiver) {
                        session.setRemoteSound(!session.remoteSoundOn);
                      } else {
                        settings.setSoundTransmission(
                            !settings.soundTransmissionEnabled);
                      }
                    },
                    icon: Icon(
                      (session.isReceiver
                              ? session.remoteSoundOn
                              : settings.soundTransmissionEnabled)
                          ? Icons.volume_up
                          : Icons.volume_off,
                    ),
                    label: Text(
                      (session.isReceiver
                              ? session.remoteSoundOn
                              : settings.soundTransmissionEnabled)
                          ? 'الصوت: يعمل'
                          : 'الصوت: متوقف',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF24365E),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    key: const Key('mute_toggle'),
                    onPressed: () =>
                        settings.setAlertsMuted(!settings.alertsMuted),
                    icon: Icon(
                      settings.alertsMuted
                          ? Icons.notifications_off
                          : Icons.notifications_active,
                    ),
                    label: Text(
                      settings.alertsMuted ? 'التنبيه: مكتوم' : 'التنبيه: يعمل',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF24365E),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () =>
                        settings.setNightLight(!settings.nightLightOn),
                    icon: const Icon(Icons.lightbulb),
                    label: Text(
                      settings.nightLightOn
                          ? 'الضوء الليلي: يعمل'
                          : 'الضوء الليلي: متوقف',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF24365E),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                if (session.isReceiver) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      key: const Key('talk_button'),
                      onPressed: () async {
                        if (session.isTalking) {
                          await session.stopTalk();
                        } else {
                          final ok = await session.startTalk();
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'تعذّر بدء التحدث — تحقق من الميكروفون'),
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.mic),
                      label: Text(
                        session.isTalking
                            ? 'إيقاف التحدث'
                            : 'تحدث إلى طفلك',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: session.isTalking
                            ? const Color(0xFFF59E01)
                            : const Color(0xFF0E7D7A),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  final SaharSession session;

  const _StatusCard({required this.session});

  @override
  Widget build(BuildContext context) {
    final crying = session.isCrying;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: crying
            ? const Color(0xFFF59E01).withValues(alpha: 0.2)
            : const Color(0xFF24365E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: crying ? const Color(0xFFF59E01) : const Color(0xFF0E7D7A),
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Text(
            crying ? 'يبكي!' : 'نائم بهدوء',
            key: const Key('status_text'),
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.bold,
              color: crying
                  ? const Color(0xFFF59E01)
                  : const Color(0xFF80CCDD),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            session.connected
                ? 'متصل'
                : 'غير متصل بالطرف الآخر',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          LevelMeter(level: session.level),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('مستوى الصوت الحي'),
              Text('${(session.level * 100).round()}%'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.nightlight_round,
                  color: Color(0xFFB9A8E8), size: 20),
              const SizedBox(width: 6),
              Text(
                'مرات البكاء الليلة: ${session.cryCount}',
                style: const TextStyle(fontSize: 16),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LullabiesPanel extends StatelessWidget {
  final SaharSession session;

  const _LullabiesPanel({required this.session});

  @override
  Widget build(BuildContext context) {
    const lullabies = [
      ('ضجيج أبيض', 'assets/white_noise.wav'),
      ('تهويدة هادئة', 'assets/lullaby.wav'),
      ('صوت المطر', 'assets/rain.wav'),
      ('أمواج البحر', 'assets/waves.wav'),
    ];
    return Card(
      color: const Color(0xFF24365E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'تهويدات وأصوات مهدئة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: lullabies.map((item) {
                // عند الوالد: الزر يرسل أمراً فيشغّل التهويدة عند الطفل،
                // ولا يشغّلها في هاتف الوالد نفسه.
                // عند الطفل: الزر يشغّلها محلياً كما قبل.
                final playing = session.isReceiver
                    ? session.remoteLullabyAsset == item.$2
                    : (session.audio.currentLullaby == item.$2 &&
                        session.audio.lullabyPlaying);
                return ElevatedButton(
                  onPressed: () async {
                    if (session.isReceiver) {
                      await session.toggleRemoteLullaby(item.$2);
                    } else {
                      await session.audio.toggleLullaby(item.$2);
                    }
                    session.refreshUi();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: playing
                        ? const Color(0xFF0E7D7A)
                        : const Color(0xFF1B2A4A),
                  ),
                  child: Text(
                    playing
                        ? (session.isReceiver
                            ? '${item.$1} — يعمل عند الطفل'
                            : '${item.$1} — يعمل')
                        : item.$1,
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  final SaharSession session;

  const _SettingsPanel({required this.session});

  @override
  Widget build(BuildContext context) {
    final settings = session.settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return Card(
          color: const Color(0xFF24365E),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: ExpansionTile(
              title: const Text(
                'الإعدادات',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              children: [
                SwitchListTile(
                  title: const Text('التنبيهات عند البكاء'),
                  value: settings.alertsEnabled,
                  onChanged: settings.setAlerts,
                ),
                SwitchListTile(
                  title: const Text('نقل الصوت الحي إلى الوالد'),
                  subtitle: const Text('إيقافه يوقف بث الصوت مع بقاء التنبيه'),
                  value: settings.soundTransmissionEnabled,
                  onChanged: settings.setSoundTransmission,
                ),
                SwitchListTile(
                  title: const Text('الاهتزاز عند التنبيه'),
                  value: settings.vibrationEnabled,
                  onChanged: settings.setVibration,
                ),
                ListTile(
                  title: const Text('حساسية كشف البكاء'),
                  subtitle: Slider(
                    value: settings.sensitivity,
                    onChanged: (v) {
                      settings.setSensitivity(v);
                      session.refreshDetector();
                    },
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.swap_horiz),
                  title: const Text('تبديل الدور'),
                  onTap: () async {
                    await session.switchRole();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.call_end, color: Colors.redAccent),
                  title: const Text('قطع الاتصال'),
                  onTap: () async {
                    await session.disconnect();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NightLogPanel extends StatelessWidget {
  final SaharSession session;

  const _NightLogPanel({required this.session});

  @override
  Widget build(BuildContext context) {
    final log = session.log;
    return Card(
      color: const Color(0xFF24365E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'سجل الليلة',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                TextButton(
                  onPressed: session.resetNight,
                  child: const Text('مسح السجل'),
                ),
              ],
            ),
            if (log.isEmpty)
              const Text(
                'لا أحداث بعد — سجل الليلة فارغ.',
                style: TextStyle(color: Colors.white70),
              )
            else
              ...log.reversed.map(
                (NightEvent event) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(
                        event.timeText,
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(event.text)),
                      if (event.isCry)
                        const Icon(
                          Icons.warning_amber,
                          color: Color(0xFFF59E01),
                          size: 18,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
