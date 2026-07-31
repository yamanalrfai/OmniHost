import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_recipe.dart';
import '../models/app_state.dart';
import '../theme/app_theme.dart';

class AppDetailScreen extends StatefulWidget {
  final String recipeId;

  const AppDetailScreen({super.key, required this.recipeId});

  @override
  State<AppDetailScreen> createState() => _AppDetailScreenState();
}

class _AppDetailScreenState extends State<AppDetailScreen> {
  late final TextEditingController _portController;
  String? _portError;

  @override
  void initState() {
    super.initState();
    final recipe = context.read<AppState>().recipes.firstWhere((r) => r.id == widget.recipeId);
    _portController = TextEditingController(text: recipe.configuredPort.toString());
  }

  @override
  void dispose() {
    _portController.dispose();
    super.dispose();
  }

  bool _applyPort(AppState state) {
    final value = int.tryParse(_portController.text.trim());
    if (value == null || value < 1 || value > 65535) {
      setState(() => _portError = 'Enter a port between 1 and 65535.');
      return false;
    }
    setState(() => _portError = null);
    state.updateConfiguredPort(widget.recipeId, value);
    return true;
  }

  Future<void> _install(BuildContext context, AppState state, AppRecipe recipe) async {
    if (!_applyPort(state)) return;
    final ok = await state.installApp(recipe);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '${recipe.name} is up and running.' : "Couldn't install ${recipe.name}.")),
    );
  }

  Future<void> _stop(BuildContext context, AppState state, AppRecipe recipe) async {
    final ok = await state.stopApp(recipe);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '${recipe.name} was stopped.' : "Couldn't stop ${recipe.name}.")),
    );
  }

  Future<void> _uninstall(BuildContext context, AppState state, AppRecipe recipe) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: Text('Uninstall ${recipe.name}?'),
        content: const Text(
          "This removes the app's container. Its data is kept, so reinstalling later "
          "will pick up where you left off — but export your data first if you're not sure "
          "you'll reinstall.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Uninstall', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await state.uninstallApp(recipe);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '${recipe.name} was uninstalled.' : "Couldn't uninstall ${recipe.name}.")),
    );
  }

  Future<void> _exportData(BuildContext context, AppState state, AppRecipe recipe) async {
    final url = state.exportUrlFor(recipe);
    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Export needs a QR-paired connection. Reconnect by scanning the QR code.')),
      );
      return;
    }

    final launched = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!context.mounted || launched) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Couldn't open the export link.")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final recipe = state.recipes.firstWhere((r) => r.id == widget.recipeId);
    final busy = state.busyAppId == recipe.id;
    final running = recipe.runtimeStatus == AppRuntimeStatus.running;

    return Scaffold(
      appBar: AppBar(title: Text(recipe.name)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: running ? AppColors.amberSoft : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: running ? AppColors.amberDeep : AppColors.hairline),
                  ),
                  child: Icon(recipe.glyph, color: running ? AppColors.amber : AppColors.textSecondary, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recipe.category,
                        style: AppTheme.mono(size: 11.5, color: AppColors.textTertiary, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(recipe.tagline, style: Theme.of(context).textTheme.bodyLarge),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            Text('SPECIFICATION', style: AppTheme.mono(size: 11.5, color: AppColors.textTertiary, weight: FontWeight.w700)),
            const SizedBox(height: 10),
            _SpecRow(label: 'Image', value: recipe.image),
            _SpecRow(label: 'Container name', value: recipe.appName),
            _SpecRow(label: 'Container port', value: recipe.containerPort.toString()),
            if (recipe.volumes.isNotEmpty) _SpecRow(label: 'Storage', value: recipe.volumes.join(', ')),
            const SizedBox(height: 24),
            Text('HOST PORT', style: AppTheme.mono(size: 11.5, color: AppColors.textTertiary, weight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              'The port on your server this app will answer on. Change it if ${recipe.defaultHostPort} is already taken.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _portController,
              keyboardType: TextInputType.number,
              style: AppTheme.mono(size: 14, color: AppColors.textPrimary),
              enabled: !busy,
              decoration: InputDecoration(
                prefixText: ':  ',
                prefixStyle: AppTheme.mono(size: 14, color: AppColors.textTertiary),
                errorText: _portError,
              ),
              onChanged: (_) => setState(() => _portError = null),
            ),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: busy || !state.isOnline ? null : () => _install(context, state, recipe),
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.ink),
                    )
                  : Text(running ? 'Redeploy' : 'Install'),
            ),
            if (!state.isOnline) ...[
              const SizedBox(height: 10),
              Text('Pair with your server to install this app.', style: Theme.of(context).textTheme.bodySmall),
            ],
            if (recipe.runtimeStatus != AppRuntimeStatus.unknown) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: busy || !state.isOnline || !running ? null : () => _stop(context, state, recipe),
                child: const Text('Stop'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _exportData(context, state, recipe),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Export my data'),
              ),
              const SizedBox(height: 24),
              Text('DANGER ZONE', style: AppTheme.mono(size: 11.5, color: AppColors.error, weight: FontWeight.w700)),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: busy || !state.isOnline ? null : () => _uninstall(context, state, recipe),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
                child: const Text('Uninstall'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  final String label;
  final String value;

  const _SpecRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
          Expanded(child: Text(value, style: AppTheme.mono(size: 13, color: AppColors.textPrimary))),
        ],
      ),
    );
  }
}
