import 'package:flutter/material.dart';

/// Whether OmniHost currently believes this app's container is running.
/// `unknown` until the daemon has answered a status check.
enum AppRuntimeStatus { unknown, running, stopped }

/// A single self-hostable app OmniHost knows how to deploy.
///
/// Fields map 1:1 to the JSON recipes read by `daemon/main.py`
/// (`get_recipe_for_image`) and the payload validated by
/// `daemon/models.py::DeployPayload`, so whatever is sent here is exactly
/// what the daemon expects.
class AppRecipe {
  final String id;
  final String name;
  final String tagline;
  final String category;

  /// Sanitized container name, e.g. `omnihost_nextcloud`.
  final String appName;

  /// Docker image tag, e.g. `nextcloud:latest`.
  final String image;

  final int defaultHostPort;
  final int containerPort;

  /// The host port the user has configured for this install — starts as
  /// [defaultHostPort] but can be edited on the detail screen before deploy.
  final int configuredPort;

  final List<String> volumes;
  final Map<String, dynamic> environment;
  final AppRuntimeStatus runtimeStatus;
  final IconData glyph;

  const AppRecipe({
    required this.id,
    required this.name,
    required this.tagline,
    required this.category,
    required this.appName,
    required this.image,
    required this.defaultHostPort,
    required this.containerPort,
    required this.configuredPort,
    required this.volumes,
    required this.environment,
    required this.glyph,
    this.runtimeStatus = AppRuntimeStatus.unknown,
  });

  AppRecipe copyWith({
    int? configuredPort,
    AppRuntimeStatus? runtimeStatus,
  }) {
    return AppRecipe(
      id: id,
      name: name,
      tagline: tagline,
      category: category,
      appName: appName,
      image: image,
      defaultHostPort: defaultHostPort,
      containerPort: containerPort,
      configuredPort: configuredPort ?? this.configuredPort,
      volumes: volumes,
      environment: environment,
      glyph: glyph,
      runtimeStatus: runtimeStatus ?? this.runtimeStatus,
    );
  }
}
