import 'package:flutter/material.dart';

enum StatusTone { info, success, warning, busy }

class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.message,
    required this.tone,
    required this.icon,
  });

  final String message;
  final StatusTone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      StatusTone.success => (
          const Color(0xFF00897B).withValues(alpha: 0.12),
          const Color(0xFF00695C),
          const Color(0xFF00897B).withValues(alpha: 0.35),
        ),
      StatusTone.warning => (
          const Color(0xFFFFF8E1),
          const Color(0xFFE65100),
          const Color(0xFFFFB74D),
        ),
      StatusTone.busy => (
          Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
          Theme.of(context).colorScheme.primary,
          Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
        ),
      StatusTone.info => (
          Colors.white,
          const Color(0xFF455A64),
          Colors.black.withValues(alpha: 0.08),
        ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: fg),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: fg,
                fontSize: 14,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
