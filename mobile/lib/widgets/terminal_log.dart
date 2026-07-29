import 'package:flutter/material.dart';

import '../models/log_entry.dart';
import '../theme/app_theme.dart';

/// Every message the daemon sends, rendered like a build log: a
/// timestamp, a status tag, and the message — in the same monospace
/// voice as the rest of OmniHost's technical surfaces.
class TerminalLog extends StatelessWidget {
  final List<LogEntry> entries;

  const TerminalLog({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: entries.isEmpty
          ? Text(
              'Nothing here yet. Install an app to watch it deploy in real time.',
              style: AppTheme.mono(color: AppColors.textTertiary),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: entries.take(12).map(_buildLine).toList(),
            ),
    );
  }

  Widget _buildLine(LogEntry entry) {
    final (tag, color) = switch (entry.level) {
      LogLevel.success => ('OK', AppColors.success),
      LogLevel.error => ('ERR', AppColors.error),
      LogLevel.progress => ('...', AppColors.amber),
      LogLevel.info => ('i', AppColors.slate),
    };

    final time = entry.time;
    final stamp =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RichText(
        text: TextSpan(
          style: AppTheme.mono(size: 12.5),
          children: [
            TextSpan(text: '$stamp  ', style: AppTheme.mono(size: 12.5, color: AppColors.textTertiary)),
            TextSpan(text: '[$tag] ', style: AppTheme.mono(size: 12.5, color: color, weight: FontWeight.w700)),
            TextSpan(text: entry.message, style: AppTheme.mono(size: 12.5, color: AppColors.textPrimary)),
          ],
        ),
      ),
    );
  }
}
