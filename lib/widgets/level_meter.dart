import 'package:flutter/material.dart';

/// مقياس مستوى الصوت الحي: شريط أفقي يمتلئ حسب المستوى 0..1.
class LevelMeter extends StatelessWidget {
  final double level;
  final double height;

  const LevelMeter({super.key, required this.level, this.height = 14});

  @override
  Widget build(BuildContext context) {
    final clamped = level.clamp(0.0, 1.0);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Align(
        alignment: Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: clamped == 0 ? 0.01 : clamped,
          child: Container(
            decoration: BoxDecoration(
              color: clamped > 0.7
                  ? const Color(0xFFF59E01)
                  : const Color(0xFF0E7D7A),
              borderRadius: BorderRadius.circular(height / 2),
            ),
          ),
        ),
      ),
    );
  }
}
