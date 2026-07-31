import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/pairing_payload.dart';
import '../theme/app_theme.dart';

/// Full-screen QR scanner used to pair with an OmniHost daemon.
///
/// Pops with a [PairingPayload] on a successful scan, or `null` if the
/// user taps cancel. Parsing/validation failures are shown inline and do
/// NOT pop the screen — the camera keeps running so the user can retry
/// immediately.
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  bool _handled = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    if (capture.barcodes.isEmpty) return;

    final raw = capture.barcodes.first.rawValue;
    if (raw == null) return;

    try {
      final payload = parsePairingPayload(raw);
      _handled = true;
      Navigator.of(context).pop(payload);
    } on PairingParseException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error, child) {
              // Without this, a denied/unavailable camera renders as a
              // silent black screen with no feedback at all.
              final message = switch (error.errorCode) {
                MobileScannerErrorCode.permissionDenied =>
                  'Camera permission is denied. Enable it in Settings → Apps '
                  '→ OmniHost → Permissions → Camera, then reopen this screen.',
                MobileScannerErrorCode.unsupported =>
                  'No camera is available on this device.',
                _ => 'Camera error: ${error.errorDetails?.message ?? error.errorCode}',
              };
              return ColoredBox(
                color: AppColors.ink,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textPrimary),
                    ),
                  ),
                ),
              );
            },
          ),
          const _ScannerOverlay(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _RoundIconButton(
                        icon: Icons.close_rounded,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      Text(
                        'SCAN TO PAIR',
                        style: AppTheme.mono(size: 12.5, color: AppColors.textPrimary, weight: FontWeight.w700),
                      ),
                      ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _controller,
                        builder: (context, state, child) {
                          final torchOn = state.torchState == TorchState.on;
                          return _RoundIconButton(
                            icon: torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                            onTap: () => _controller.toggleTorch(),
                          );
                        },
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 28),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.error),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _error!,
                              style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 28),
                      child: Text(
                        'Point your camera at the QR code shown by the OmniHost daemon.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh.withOpacity(0.9),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: AppColors.textPrimary, size: 20),
        ),
      ),
    );
  }
}

/// Darkens everything outside a centered square viewfinder so the eye
/// knows exactly where to line up the code.
class _ScannerOverlay extends StatelessWidget {
  const _ScannerOverlay();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.maxWidth * 0.7;
        return Stack(
          fit: StackFit.expand,
          children: [
            ColorFiltered(
              colorFilter: ColorFilter.mode(Colors.black.withOpacity(0.55), BlendMode.srcOut),
              child: Stack(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      color: Colors.black,
                      backgroundBlendMode: BlendMode.dstOut,
                    ),
                  ),
                  Center(
                    child: Container(
                      width: side,
                      height: side,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Center(
              child: Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.amber, width: 2),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}