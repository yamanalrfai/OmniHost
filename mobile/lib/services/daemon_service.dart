import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// Talks to the OmniHost daemon (`daemon/main.py`) over its single
/// `/ws/deploy` WebSocket.
///
/// The daemon is a plain "read one message, send one or more replies,
/// loop" server with no request IDs. To make that usable from a UI that
/// wants to know "did *my* deploy succeed" rather than just "something
/// happened", this class keeps a FIFO queue of pending requests and
/// resolves the oldest one whenever a non-`progress` reply arrives —
/// `progress` messages are forwarded to [events] for the activity log
/// but never consume a slot, since the daemon sends one progress update
/// followed by exactly one success/error per deploy.
class DaemonService {
  final String url;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final Queue<Completer<Map<String, dynamic>>> _pending = Queue();

  DaemonService(this.url);

  /// Every message the daemon sends, in order, including progress updates.
  Stream<Map<String, dynamic>> get events => _events.stream;

  bool get isConnected => _channel != null;

  /// Opens the socket and waits for the daemon to answer a lightweight
  /// probe, so a bad address or a daemon that isn't running fails fast
  /// instead of leaving the UI stuck on "Pairing…".
  ///
  /// [token] is appended as a query param (`?token=...`) when present, so
  /// a socket opened via QR pairing carries the same session token the
  /// HTTP handshake already validated.
  Future<void> connect({
    Duration timeout = const Duration(seconds: 6),
    String? token,
  }) async {
    if (_channel != null) return;

    final normalized = _normalizeUrl(url, token: token);
    final channel = WebSocketChannel.connect(Uri.parse(normalized));
    final handshake = Completer<void>();

    _channel = channel;
    _sub = channel.stream.listen(
      (event) {
        if (!handshake.isCompleted) {
          // Swallow the handshake probe's reply — it's not a real event.
          handshake.complete();
          return;
        }
        _handleIncoming(event);
      },
      onError: (Object error) {
        if (!handshake.isCompleted) handshake.completeError(error);
        _handleDisconnect();
      },
      onDone: _handleDisconnect,
      cancelOnError: true,
    );

    try {
      channel.sink.add(jsonEncode({'action': 'status', 'app_name': '__omnihost_handshake__'}));
      await handshake.future.timeout(timeout);
    } catch (error) {
      await _sub?.cancel();
      _channel = null;
      _sub = null;
      if (error is TimeoutException) {
        throw TimeoutException('The daemon did not respond in time.');
      }
      rethrow;
    }
  }

  /// Sends a `deploy` action. Resolves once the daemon reports success or
  /// failure — the intermediate "Connecting to Docker socket…" progress
  /// message still streams through [events] while this is pending.
  Future<Map<String, dynamic>> deploy({
    required String appName,
    required String image,
    required int hostPort,
    required int containerPort,
    Map<String, dynamic>? environment,
  }) {
    return _sendRequest(
      {
        'action': 'deploy',
        'app_name': appName,
        'image': image,
        'host_port': hostPort,
        'container_port': containerPort,
        if (environment != null) 'environment': environment,
      },
      timeout: const Duration(seconds: 90),
    );
  }

  /// Sends a `status` action for a single app.
  Future<Map<String, dynamic>> checkStatus(String appName) {
    return _sendRequest(
      {'action': 'status', 'app_name': appName},
      timeout: const Duration(seconds: 10),
    );
  }

  /// Stops a running container without removing it — its data volume is
  /// untouched, so it can be started again with a fresh deploy.
  Future<Map<String, dynamic>> stopApp(String appName) {
    return _sendRequest(
      {'action': 'stop', 'app_name': appName},
      timeout: const Duration(seconds: 20),
    );
  }

  /// Fully uninstalls a container. The daemon keeps the named Docker
  /// volume by default, so reinstalling the same app later picks its
  /// data back up.
  Future<Map<String, dynamic>> uninstallApp(String appName) {
    return _sendRequest(
      {'action': 'delete', 'app_name': appName},
      timeout: const Duration(seconds: 20),
    );
  }

  Future<Map<String, dynamic>> _sendRequest(
    Map<String, dynamic> payload, {
    required Duration timeout,
  }) {
    final channel = _channel;
    if (channel == null) {
      return Future.error(StateError('Not connected to the daemon.'));
    }

    final completer = Completer<Map<String, dynamic>>();
    _pending.add(completer);

    try {
      channel.sink.add(jsonEncode(payload));
    } catch (error) {
      _pending.remove(completer);
      return Future.error(error);
    }

    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(completer);
        throw TimeoutException('The daemon did not respond in time.');
      },
    );
  }

  void _handleIncoming(dynamic raw) {
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      decoded = {'status': 'error', 'message': raw.toString()};
    }

    _events.add(decoded);

    final status = decoded['status'];
    if (status != 'progress' && _pending.isNotEmpty) {
      _pending.removeFirst().complete(decoded);
    }
  }

  void _handleDisconnect() {
    if (_channel == null && _pending.isEmpty) return;
    _channel = null;

    while (_pending.isNotEmpty) {
      final completer = _pending.removeFirst();
      if (!completer.isCompleted) {
        completer.completeError(StateError('The daemon connection was lost.'));
      }
    }

    _events.add({'status': 'disconnected', 'message': 'Lost connection to your server.'});
  }

  /// Deliberate, user-initiated disconnect. Cancels the subscription
  /// first so the normal `onDone` handler doesn't also fire and post a
  /// spurious "lost connection" event.
  /// Accepts whatever the user typed — `192.168.1.42:8000`,
  /// `ws://192.168.1.42:8000`, or the full
  /// `ws://192.168.1.42:8000/ws/deploy` — and always resolves to the
  /// daemon's one real endpoint. Without this, typing just `host:port`
  /// connects to `/` instead of `/ws/deploy`, which the daemon has no
  /// handler for and rejects with a 403.
  String _normalizeUrl(String input, {String? token}) {
    final withScheme = input.startsWith('ws://') || input.startsWith('wss://') ? input : 'ws://$input';
    final withPath = withScheme.endsWith('/ws/deploy') ? withScheme : '$withScheme/ws/deploy';
    if (token == null || token.isEmpty) return withPath;
    final separator = withPath.contains('?') ? '&' : '?';
    return '$withPath${separator}token=$token';
  }

  Future<void> disconnect() async {
    await _sub?.cancel();
    await _channel?.sink.close();
    _channel = null;
    _sub = null;

    while (_pending.isNotEmpty) {
      final completer = _pending.removeFirst();
      if (!completer.isCompleted) {
        completer.completeError(StateError('Disconnected.'));
      }
    }
  }
}
