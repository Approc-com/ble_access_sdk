import 'package:flutter/material.dart';

import '../config/ble_access_labels.dart';
import '../models/gateway_presence.dart';

class GatewayChip extends StatelessWidget {
  const GatewayChip({
    super.key,
    required this.presence,
    required this.labels,
    this.onRefresh,
  });

  final GatewayPresence presence;
  final BleAccessLabels labels;
  final VoidCallback? onRefresh;

  bool get _showRefresh =>
      onRefresh != null &&
      (presence == GatewayPresence.inUse || presence == GatewayPresence.searching);

  @override
  Widget build(BuildContext context) {
    final (Color dot, Color bg, Color border, String label, Color text) =
        switch (presence) {
      GatewayPresence.connecting => (
          Colors.blue.shade700,
          Colors.blue.withValues(alpha: 0.12),
          Colors.blue.withValues(alpha: 0.35),
          labels.chipLabel(presence),
          Colors.blue.shade900,
        ),
      GatewayPresence.inUse => (
          Colors.orange.shade700,
          Colors.orange.withValues(alpha: 0.12),
          Colors.orange.withValues(alpha: 0.4),
          labels.chipLabel(presence),
          Colors.orange.shade900,
        ),
      GatewayPresence.online => (
          const Color(0xFF00897B),
          const Color(0xFF00897B).withValues(alpha: 0.12),
          const Color(0xFF00897B).withValues(alpha: 0.4),
          labels.chipLabel(presence),
          const Color(0xFF00695C),
        ),
      GatewayPresence.searching => (
          Colors.grey,
          Colors.grey.withValues(alpha: 0.12),
          Colors.grey.withValues(alpha: 0.3),
          labels.chipLabel(presence),
          Colors.grey.shade700,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: text),
          ),
          if (_showRefresh) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRefresh,
              borderRadius: BorderRadius.circular(12),
              child: Tooltip(
                message: 'Refresh gateway status',
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.refresh_rounded, size: 16, color: text.withValues(alpha: 0.85)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
