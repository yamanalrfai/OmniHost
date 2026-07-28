import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../models/daemon_status.dart';
import '../theme/app_theme.dart';
import '../widgets/signal_node.dart';
import 'main_shell.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _controller = TextEditingController(text: 'ws://192.168.1.100:8000');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _connect(AppState state) async {
    FocusScope.of(context).unfocus();
    await state.connect(_controller.text);
    if (!mounted) return;
    if (state.daemonStatus == DaemonStatus.online) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainShell()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final connecting = state.daemonStatus == DaemonStatus.connecting;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.amberSoft,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: AppColors.amberDeep),
                    ),
                    child: const Icon(Icons.hub_outlined, color: AppColors.amber, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'OMNIHOST',
                    style: AppTheme.mono(size: 14, color: AppColors.textPrimary, weight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 40),
              Center(child: SignalNode(online: false, recipes: state.recipes, size: 220)),
              const SizedBox(height: 36),
              Text('Your server, your apps.', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 10),
              Text(
                'Pair with the OmniHost daemon running on your home server to start '
                'installing self-hosted apps — no terminal required.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 32),
              Text(
                'SERVER ADDRESS',
                style: AppTheme.mono(size: 11.5, color: AppColors.textTertiary, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _controller,
                style: AppTheme.mono(size: 14, color: AppColors.textPrimary),
                enabled: !connecting,
                decoration: const InputDecoration(hintText: 'ws://192.168.1.100:8000'),
                onSubmitted: (_) => _connect(state),
              ),
              if (state.connectionError != null) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, color: AppColors.error, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.connectionError!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: connecting ? null : () => _connect(state),
                child: connecting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.ink),
                      )
                    : const Text('Pair with server'),
              ),
              const SizedBox(height: 14),
              Text(
                "Find your server's address in the OmniHost daemon logs, or check "
                "your router's connected devices.",
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
