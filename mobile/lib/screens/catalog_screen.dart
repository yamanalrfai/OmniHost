import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_recipe.dart';
import '../models/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_tile.dart';
import 'app_detail_screen.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _install(BuildContext context, AppState state, AppRecipe recipe) async {
    final ok = await state.installApp(recipe);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? '${recipe.name} is up and running.' : "Couldn't install ${recipe.name}. Check the activity log.",
        ),
      ),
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Apps', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text('Deploy open-source software to your own server.', style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              onChanged: state.setSearchQuery,
              decoration: const InputDecoration(
                hintText: 'Search apps or categories',
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.textTertiary),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: state.visibleRecipes.isEmpty
                  ? Center(
                      child: Text('No apps match your search.', style: Theme.of(context).textTheme.bodyMedium),
                    )
                  : ListView.separated(
                      itemCount: state.visibleRecipes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final recipe = state.visibleRecipes[index];
                        return AppTile(
                          recipe: recipe,
                          busy: state.busyAppId == recipe.id,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => AppDetailScreen(recipeId: recipe.id)),
                          ),
                          onInstall: () => _install(context, state, recipe),
                          onUninstall: () => _uninstall(context, state, recipe),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
