import 'package:flutter/material.dart';

import '../models/daemon_status.dart';
import '../theme/app_theme.dart';

class StatusPill extends StatelessWidget {
  final DaemonStatus status;

  const StatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      DaemonStatus.online => (AppColors.success, 'Online'),
      DaemonStatus.connecting => (AppColors.amber, 'Pairing…'),
      DaemonStatus.error => (AppColors.error, 'Error'),
      DaemonStatus.offline => (AppColors.error, 'Disconnected'),
      DaemonStatus.idle => (AppColors.textTertiary, 'Not paired'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(label, style: AppTheme.mono(size: 12, color: AppColors.textPrimary, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}
