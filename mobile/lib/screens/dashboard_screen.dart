import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/signal_node.dart';
import '../widgets/terminal_log.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.amber,
        backgroundColor: AppColors.surfaceHigh,
        onRefresh: state.refreshAllStatuses,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Dashboard', style: Theme.of(context).textTheme.headlineMedium),
                IconButton(
                  onPressed: () => _confirmDisconnect(context, state),
                  icon: const Icon(Icons.power_settings_new_rounded, color: AppColors.textSecondary),
                  tooltip: 'Disconnect',
                ),
              ],
            ),
            Text(state.daemonUrl, style: AppTheme.mono(size: 12.5, color: AppColors.textTertiary)),
            const SizedBox(height: 24),
            Center(child: SignalNode(online: true, recipes: state.recipes, size: 220)),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(child: _MetricCard(label: 'Running', value: '${state.installedCount}')),
                const SizedBox(width: 12),
                Expanded(child: _MetricCard(label: 'Available', value: '${state.totalCount}')),
                const SizedBox(width: 12),
                const Expanded(child: _MetricCard(label: 'Signal', value: 'Live')),
              ],
            ),
            const SizedBox(height: 28),
            const SectionHeader(title: 'Activity'),
            TerminalLog(entries: state.log),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDisconnect(BuildContext context, AppState state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('Disconnect?'),
        content: const Text("You'll need to pair again to install or manage apps."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Disconnect')),
        ],
      ),
    );
    if (confirmed == true) {
      await state.disconnect();
    }
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;

  const _MetricCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            label.toUpperCase(),
            style: AppTheme.mono(size: 10.5, color: AppColors.textTertiary, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
