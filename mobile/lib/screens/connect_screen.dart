import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../models/daemon_status.dart';
import '../models/pairing_payload.dart';
import '../theme/app_theme.dart';
import '../widgets/signal_node.dart';
import 'main_shell.dart';
import 'qr_scanner_screen.dart';
import 'package:permission_handler/permission_handler.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _controller = TextEditingController(text: '192.168.1.100:8000');
  final _pasteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Runs once, after the first frame, so a previously-paired user skips
    // straight to the dashboard whenever possible instead of always
    // landing here. Entirely silent — if it doesn't work, the manual
    // scan/paste flow below is right there, unchanged.
    WidgetsBinding.instance.addPostFrameCallback((_) => _attemptAutoReconnect());
  }

  Future<void> _attemptAutoReconnect() async {
    final state = context.read<AppState>();
    await state.tryAutoReconnect();
    if (!mounted) return;
    if (state.daemonStatus == DaemonStatus.online) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainShell()),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _pasteController.dispose();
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

  // DEV/TESTING ONLY: exercises the exact same connectWithPayload() path as
  // a camera scan, but from JSON pasted in by hand. Useful on machines with
  // no working camera / no mobile_scanner platform support (e.g. Linux
  // desktop). Safe to delete once real-device testing is available —
  // nothing else in the app depends on this.
  Future<void> _pairFromPastedJson(AppState state) async {
    FocusScope.of(context).unfocus();
    late final PairingPayload payload;
    try {
      payload = parsePairingPayload(_pasteController.text.trim());
    } on PairingParseException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }

    await state.connectWithPayload(payload);
    if (!mounted) return;

    if (state.daemonStatus == DaemonStatus.online) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainShell()),
      );
    } else if (state.connectionError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.connectionError!)),
      );
    }
  }

  Future<void> _scanQrCode(AppState state) async {
    var status = await Permission.camera.status;
    
    // 2. If it's denied, ask the user (triggers the popup)
    if (status.isDenied) {
      status = await Permission.camera.request(); 
    }
    
    // 3. If they STILL said no, show an error and stop
    if (!status.isGranted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Camera permission is required to scan the QR code.')),
      );
      return; // Stop here, don't open the camera
    }

    // 4. If we have permission, open the scanner screen safely!
    final payload = await Navigator.of(context).push<PairingPayload>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen(), fullscreenDialog: true),
    );

    if (payload == null || !mounted) return; // user cancelled
    await state.connectWithPayload(payload);
    if (!mounted) return;

    if (state.daemonStatus == DaemonStatus.online) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainShell()),
      );
    } else if (state.connectionError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.connectionError!)),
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
              ElevatedButton.icon(
                onPressed: connecting ? null : () => _scanQrCode(state),
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Scan QR code'),
              ),
              const SizedBox(height: 12),
              Text(
                'DEV: PASTE PAIRING JSON (no camera needed)',
                style: AppTheme.mono(size: 10.5, color: AppColors.textTertiary, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _pasteController,
                style: AppTheme.mono(size: 13, color: AppColors.textPrimary),
                enabled: !connecting,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: '{"ip":"192.168.1.42","port":8000,"token":"..."}',
                ),
                onSubmitted: (_) => _pairFromPastedJson(state),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: connecting ? null : () => _pairFromPastedJson(state),
                child: const Text('Pair from pasted JSON'),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(child: Divider(color: AppColors.hairline)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('or enter manually', style: Theme.of(context).textTheme.bodySmall),
                  ),
                  const Expanded(child: Divider(color: AppColors.hairline)),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'SERVER ADDRESS',
                style: AppTheme.mono(size: 11.5, color: AppColors.textTertiary, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _controller,
                style: AppTheme.mono(size: 14, color: AppColors.textPrimary),
                enabled: !connecting,
                decoration: const InputDecoration(hintText: '192.168.1.100:8000'),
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
                    : const Text('Connect manually'),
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
