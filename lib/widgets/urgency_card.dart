import 'package:flutter/material.dart';

class UrgencyCard extends StatelessWidget {
  final String urgency; // GREEN, YELLOW, RED
  final String title;
  final String subtitle;

  const UrgencyCard({
    super.key,
    required this.urgency,
    required this.title,
    required this.subtitle,
  });

  Color get _color => switch (urgency) {
        'RED' => const Color(0xFFD32F2F),
        'YELLOW' => const Color(0xFFF57F17),
        _ => const Color(0xFF2E7D32),
      };

  IconData get _icon => switch (urgency) {
        'RED' => Icons.local_hospital,
        'YELLOW' => Icons.warning_amber,
        _ => Icons.check_circle,
      };

  String get _label => switch (urgency) {
        'RED' => 'Go to Hospital Now',
        'YELLOW' => 'Watch Carefully',
        _ => 'Manage at Home',
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: _color.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(_icon, color: Colors.white, size: 40),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
