import 'package:flutter/material.dart';

import '../models/app_recipe.dart';
import '../theme/app_theme.dart';

class AppTile extends StatelessWidget {
  final AppRecipe recipe;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onInstall;
  final VoidCallback? onUninstall;

  const AppTile({
    super.key,
    required this.recipe,
    required this.busy,
    required this.onTap,
    required this.onInstall,
    this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    final running = recipe.runtimeStatus == AppRuntimeStatus.running;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Glyph(icon: recipe.glyph, running: running),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(recipe.name, style: Theme.of(context).textTheme.titleMedium),
                        ),
                        if (running)
                          _Tag(label: 'Running', color: AppColors.success)
                        else if (recipe.runtimeStatus == AppRuntimeStatus.stopped)
                          _Tag(label: 'Stopped', color: AppColors.textTertiary),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(recipe.tagline, style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _MetaChip(label: recipe.category),
                        _MetaChip(label: 'port ${recipe.configuredPort}', mono: true),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ActionButton(recipe: recipe, busy: busy, onInstall: onInstall),
                  if (onUninstall != null && recipe.runtimeStatus != AppRuntimeStatus.unknown && !busy) ...[
                    const SizedBox(height: 8),
                    _UninstallButton(onTap: onUninstall!),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  final IconData icon;
  final bool running;

  const _Glyph({required this.icon, required this.running});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: running ? AppColors.amberSoft : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: running ? AppColors.amberDeep : AppColors.hairline),
      ),
      child: Icon(icon, color: running ? AppColors.amber : AppColors.textSecondary, size: 24),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;

  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: AppTheme.mono(size: 10.5, color: color, weight: FontWeight.w700)),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final bool mono;

  const _MetaChip({required this.label, this.mono = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: mono ? AppTheme.mono(size: 11.5) : Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

class _UninstallButton extends StatelessWidget {
  final VoidCallback onTap;

  const _UninstallButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: IconButton(
        onPressed: onTap,
        tooltip: 'Uninstall',
        style: IconButton.styleFrom(
          backgroundColor: AppColors.surfaceHigh,
          foregroundColor: AppColors.error,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.hairline),
          ),
        ),
        icon: const Icon(Icons.delete_outline_rounded, size: 20),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final AppRecipe recipe;
  final bool busy;
  final VoidCallback onInstall;

  const _ActionButton({required this.recipe, required this.busy, required this.onInstall});

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const SizedBox(
        width: 40,
        height: 40,
        child: Padding(
          padding: EdgeInsets.all(9),
          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.amber),
        ),
      );
    }

    final running = recipe.runtimeStatus == AppRuntimeStatus.running;

    return IconButton.filled(
      onPressed: onInstall,
      style: IconButton.styleFrom(
        backgroundColor: running ? AppColors.surfaceHigh : AppColors.amber,
        foregroundColor: running ? AppColors.textPrimary : AppColors.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: Icon(running ? Icons.refresh_rounded : Icons.download_rounded),
    );
  }
}
