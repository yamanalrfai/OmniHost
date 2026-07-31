import 'dart:async';

import 'package:flutter/material.dart';

import '../services/daemon_discovery.dart';
import '../services/daemon_service.dart';
import '../services/pairing_service.dart';
import '../services/pairing_storage.dart';
import 'app_recipe.dart';
import 'daemon_status.dart';
import 'log_entry.dart';
import 'pairing_payload.dart';

class AppState extends ChangeNotifier {
  AppState() {
    recipes = _buildRecipes();
  }

  late List<AppRecipe> recipes;
  DaemonService? _service;
  StreamSubscription<Map<String, dynamic>>? _eventsSub;
  final PairingService _pairingService = PairingService();
  final PairingStorage _pairingStorage = PairingStorage();
  PairingFailureReason? _lastFailureReason;

  DaemonStatus daemonStatus = DaemonStatus.idle;
  String daemonUrl = '';
  String? connectionError;
  String? busyAppId;
  String searchQuery = '';

  final List<LogEntry> log = [];

  bool get isOnline => daemonStatus == DaemonStatus.online;
  int get installedCount => recipes.where((r) => r.runtimeStatus == AppRuntimeStatus.running).length;
  int get totalCount => recipes.length;

  List<AppRecipe> get visibleRecipes {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return recipes;

    return recipes.where((recipe) {
      return recipe.name.toLowerCase().contains(query) ||
          recipe.tagline.toLowerCase().contains(query) ||
          recipe.category.toLowerCase().contains(query);
    }).toList();
  }

  void setSearchQuery(String value) {
    searchQuery = value;
    notifyListeners();
  }

  /// Opens a connection to the daemon at [url] and, once online, kicks off
  /// a background status check for every known app.
  Future<void> connect(String url) async {
    if (daemonStatus == DaemonStatus.connecting) return;

    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      connectionError = "Enter your server's address first.";
      notifyListeners();
      return;
    }

    daemonUrl = trimmed;
    daemonStatus = DaemonStatus.connecting;
    connectionError = null;
    notifyListeners();

    final service = DaemonService(trimmed);
    try {
      await service.connect();
      _service = service;
      _eventsSub = service.events.listen(_handleEvent);
      daemonStatus = DaemonStatus.online;
      _pushLog('Paired with your server.', LogLevel.success);
      notifyListeners();
      unawaited(refreshAllStatuses());
    } catch (error) {
      daemonStatus = DaemonStatus.error;
      connectionError = _describeError(error);
      notifyListeners();
    }
  }

  /// Pairs using a payload scanned from the daemon's QR code: an HTTP
  /// handshake against `/api/pair` first (fails fast within 5s if the
  /// host is unreachable or the token is rejected), then the same
  /// WebSocket connection the rest of the app already uses — with the
  /// token attached so the daemon can validate the socket too.
  Future<void> connectWithPayload(PairingPayload payload) async {
    if (daemonStatus == DaemonStatus.connecting) return;

    daemonStatus = DaemonStatus.connecting;
    connectionError = null;
    notifyListeners();

    await _attemptPairing(payload);
  }

  /// Called once at app launch. If we have pairing details saved from a
  /// previous session, tries to reconnect entirely in the background —
  /// no dialogs, no user action. Three steps, each only attempted if the
  /// previous one didn't already succeed:
  ///
  ///   1. Try the last-known address directly — covers the common case
  ///      where nothing changed, or the daemon is still on the same IP.
  ///   2. If that specific attempt failed because the token was rejected
  ///      (not just unreachable), the daemon likely restarted with a new
  ///      session token — mDNS can't fix that, only a fresh QR scan can,
  ///      so we stop here and leave the user on the connect screen.
  ///   3. Otherwise the address itself is probably just stale (e.g. a
  ///      DHCP lease changed) — browse mDNS for a daemon whose broadcast
  ///      token hash matches the token we already trust, and retry once
  ///      more at whatever address it resolves to.
  ///
  /// If none of this works, we deliberately leave [connectionError] unset
  /// and return to [DaemonStatus.idle] rather than surfacing an alarming
  /// error the moment the app opens — the existing manual QR/paste flow
  /// on the connect screen is right there, unchanged, as the fallback.
  Future<void> tryAutoReconnect() async {
    final stored = await _pairingStorage.load();
    if (stored == null) return;

    daemonStatus = DaemonStatus.connecting;
    notifyListeners();

    if (await _attemptPairing(stored, silent: true)) return;

    if (_lastFailureReason == PairingFailureReason.rejected) {
      daemonStatus = DaemonStatus.idle;
      notifyListeners();
      return;
    }

    _pushLog('Looking for your server on this network…', LogLevel.info);
    notifyListeners();

    final discovered = await DaemonDiscovery().findMatchingDaemon(expectedToken: stored.token);
    if (discovered == null) {
      daemonStatus = DaemonStatus.idle;
      notifyListeners();
      return;
    }

    final updated = PairingPayload(ip: discovered.ip, port: discovered.port, token: stored.token);
    if (!await _attemptPairing(updated, silent: true)) {
      daemonStatus = DaemonStatus.idle;
      notifyListeners();
    }
  }

  /// Shared handshake + WebSocket-connect + persist logic behind both
  /// [connectWithPayload] (manual QR scan/paste) and [tryAutoReconnect]
  /// (silent, on launch). [silent] suppresses user-facing error state on
  /// failure — the caller decides what, if anything, to show instead.
  Future<bool> _attemptPairing(PairingPayload payload, {bool silent = false}) async {
    try {
      await _pairingService.handshake(payload);

      final service = DaemonService('${payload.ip}:${payload.port}');
      await service.connect(token: payload.token);

      _service = service;
      _eventsSub = service.events.listen(_handleEvent);
      daemonUrl = '${payload.ip}:${payload.port}';
      daemonStatus = DaemonStatus.online;
      connectionError = null;

      await _pairingStorage.save(payload);

      _pushLog(
        silent ? 'Reconnected with your server.' : 'Paired with your server.',
        LogLevel.success,
      );
      notifyListeners();
      unawaited(refreshAllStatuses());
      return true;
    } on PairingException catch (error) {
      _lastFailureReason = error.reason;
      if (!silent) {
        daemonStatus = DaemonStatus.error;
        connectionError = error.message;
        notifyListeners();
      }
      return false;
    } catch (error) {
      _lastFailureReason = PairingFailureReason.unreachable;
      if (!silent) {
        daemonStatus = DaemonStatus.error;
        connectionError = _describeError(error);
        notifyListeners();
      }
      return false;
    }
  }

  Future<void> disconnect() async {
    await _eventsSub?.cancel();
    await _service?.disconnect();
    _service = null;
    _eventsSub = null;
    daemonStatus = DaemonStatus.idle;
    connectionError = null;

    for (var i = 0; i < recipes.length; i++) {
      recipes[i] = recipes[i].copyWith(runtimeStatus: AppRuntimeStatus.unknown);
    }

    _pushLog('Disconnected from your server.', LogLevel.info);
    notifyListeners();
  }

  /// Checks every app's container status, one at a time (the daemon has no
  /// request IDs, so requests are correlated by keeping exactly one in
  /// flight — see [DaemonService]).
  Future<void> refreshAllStatuses() async {
    final service = _service;
    if (service == null) return;

    for (final recipe in List<AppRecipe>.from(recipes)) {
      try {
        final result = await service.checkStatus(recipe.appName);
        final message = result['message']?.toString() ?? '';
        final running = message.contains('running');
        _updateRecipe(
          recipe.id,
          (r) => r.copyWith(runtimeStatus: running ? AppRuntimeStatus.running : AppRuntimeStatus.stopped),
        );
      } catch (_) {
        // Leave it as unknown — the daemon may be slow, or the container
        // may simply not exist yet.
      }
    }
  }

  /// Deploys [recipe] using its currently configured port. Returns whether
  /// the daemon reported success; the human-readable reason either way is
  /// already streaming into [log].
  Future<bool> installApp(AppRecipe recipe) async {
    final service = _service;
    if (service == null || daemonStatus != DaemonStatus.online) {
      connectionError = 'Pair with your server before installing apps.';
      notifyListeners();
      return false;
    }

    busyAppId = recipe.id;
    notifyListeners();

    try {
      final result = await service.deploy(
        appName: recipe.appName,
        image: recipe.image,
        hostPort: recipe.configuredPort,
        containerPort: recipe.containerPort,
        environment: recipe.environment,
      );

      final ok = result['status'] == 'success';
      if (ok) {
        _updateRecipe(recipe.id, (r) => r.copyWith(runtimeStatus: AppRuntimeStatus.running));
      }
      return ok;
    } catch (_) {
      return false;
    } finally {
      busyAppId = null;
      notifyListeners();
    }
  }

  void updateConfiguredPort(String appId, int port) {
    _updateRecipe(appId, (r) => r.copyWith(configuredPort: port));
  }

  void _handleEvent(Map<String, dynamic> event) {
    final status = event['status']?.toString() ?? 'info';
    final message = event['message']?.toString() ?? 'The daemon sent an update.';

    if (status == 'disconnected') {
      daemonStatus = DaemonStatus.offline;
      connectionError = message;
      for (var i = 0; i < recipes.length; i++) {
        recipes[i] = recipes[i].copyWith(runtimeStatus: AppRuntimeStatus.unknown);
      }
    }

    final level = switch (status) {
      'success' => LogLevel.success,
      'error' => LogLevel.error,
      'progress' => LogLevel.progress,
      _ => LogLevel.info,
    };

    _pushLog(message, level);
    notifyListeners();
  }

  void _updateRecipe(String id, AppRecipe Function(AppRecipe) update) {
    final index = recipes.indexWhere((r) => r.id == id);
    if (index == -1) return;
    recipes[index] = update(recipes[index]);
    notifyListeners();
  }

  void _pushLog(String message, LogLevel level) {
    log.insert(0, LogEntry(time: DateTime.now(), message: message, level: level));
    if (log.length > 40) log.removeLast();
  }

  String _describeError(Object error) {
    if (error is TimeoutException) {
      return "Your server didn't respond. Check that the OmniHost daemon is running there.";
    }
    return "Couldn't reach your server. Check the address and try again.";
  }

  List<AppRecipe> _buildRecipes() => [
        AppRecipe(
          id: 'nextcloud',
          name: 'Nextcloud',
          tagline: 'Your own private cloud for files, photos, and calendars.',
          category: 'Storage & Files',
          appName: 'omnihost_nextcloud',
          image: 'nextcloud:latest',
          defaultHostPort: 8080,
          containerPort: 80,
          configuredPort: 8080,
          volumes: const ['nextcloud_data:/var/www/html'],
          environment: const {'NEXTCLOUD_UPDATE': '1'},
          glyph: Icons.cloud_outlined,
        ),
        AppRecipe(
          id: 'ghost',
          name: 'Ghost',
          tagline: 'An independent blog and newsletter platform.',
          category: 'Publishing',
          appName: 'omnihost_ghost',
          image: 'ghost:latest',
          defaultHostPort: 8081,
          containerPort: 2368,
          configuredPort: 8081,
          volumes: const ['ghost_content:/var/lib/ghost/content'],
          environment: const {'url': 'http://localhost:8081'},
          glyph: Icons.article_outlined,
        ),
        AppRecipe(
          id: 'uptime-kuma',
          name: 'Uptime Kuma',
          tagline: 'Keep watch over every service you run.',
          category: 'Monitoring',
          appName: 'omnihost_uptime_kuma',
          image: 'louislam/uptime-kuma:1',
          defaultHostPort: 3001,
          containerPort: 3001,
          configuredPort: 3001,
          volumes: const ['uptime_kuma_data:/app/data'],
          environment: const {},
          glyph: Icons.monitor_heart_outlined,
        ),
      ];

  @override
  void dispose() {
    _eventsSub?.cancel();
    _service?.disconnect();
    super.dispose();
  }
}
