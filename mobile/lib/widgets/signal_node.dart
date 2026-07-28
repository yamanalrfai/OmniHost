import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/app_recipe.dart';
import '../theme/app_theme.dart';

/// OmniHost's signature element: your home server drawn as a hub, with a
/// satellite for every app it can run. A satellite lights up green only
/// once the daemon has confirmed that specific container is running —
/// this is a live status readout, not decoration.
class SignalNode extends StatefulWidget {
  final bool online;
  final List<AppRecipe> recipes;
  final double size;

  const SignalNode({
    super.key,
    required this.online,
    required this.recipes,
    this.size = 240,
  });

  @override
  State<SignalNode> createState() => _SignalNodeState();
}

class _SignalNodeState extends State<SignalNode> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 3));
    if (widget.online) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant SignalNode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.online && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.online) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _SignalNodePainter(
              progress: _controller.value,
              online: widget.online,
              recipes: widget.recipes,
            ),
          );
        },
      ),
    );
  }
}

class _SignalNodePainter extends CustomPainter {
  final double progress;
  final bool online;
  final List<AppRecipe> recipes;

  _SignalNodePainter({
    required this.progress,
    required this.online,
    required this.recipes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final hubRadius = size.width * 0.14;
    final orbitRadius = size.width * 0.36;

    if (online) {
      for (var i = 0; i < 2; i++) {
        final t = (progress + (i * 0.5)) % 1.0;
        final ringRadius = hubRadius + (orbitRadius - hubRadius) * t;
        final opacity = (1 - t).clamp(0.0, 1.0) * 0.35;
        final ringPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = AppColors.amber.withOpacity(opacity);
        canvas.drawCircle(center, ringRadius, ringPaint);
      }
    }

    final count = recipes.isEmpty ? 1 : recipes.length;
    for (var i = 0; i < recipes.length; i++) {
      final angle = -math.pi / 2 + (2 * math.pi / count) * i;
      final satelliteCenter = center + Offset(math.cos(angle), math.sin(angle)) * orbitRadius;
      final recipe = recipes[i];
      final running = recipe.runtimeStatus == AppRuntimeStatus.running;

      final linePaint = Paint()
        ..strokeWidth = 1.2
        ..color = running
            ? AppColors.success.withOpacity(0.45)
            : AppColors.hairline.withOpacity(online ? 0.7 : 0.35);
      canvas.drawLine(center, satelliteCenter, linePaint);

      final satellitePaint = Paint()
        ..color = running ? AppColors.success : (online ? AppColors.slate : AppColors.hairline);
      canvas.drawCircle(satelliteCenter, 5, satellitePaint);

      if (running) {
        final haloPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = AppColors.success.withOpacity(0.4);
        canvas.drawCircle(satelliteCenter, 9, haloPaint);
      }
    }

    final hubPaint = Paint()
      ..shader = online
          ? const LinearGradient(
              colors: [AppColors.amber, AppColors.amberDeep],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(Rect.fromCircle(center: center, radius: hubRadius))
          : null
      ..color = online ? AppColors.amber : AppColors.surfaceHigh;
    canvas.drawCircle(center, hubRadius, hubPaint);

    final hubRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = online ? AppColors.amberDeep : AppColors.hairline;
    canvas.drawCircle(center, hubRadius, hubRingPaint);
  }

  @override
  bool shouldRepaint(covariant _SignalNodePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.online != online ||
        oldDelegate.recipes != recipes;
  }
}
