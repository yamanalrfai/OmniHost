import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/pairing_payload.dart';

/// Thrown by [PairingService.handshake] with a message safe to show
/// directly to the user (toast/dialog copy, not a stack trace).
class PairingException implements Exception {
  final String message;
  const PairingException(this.message);

  @override
  String toString() => message;
}

/// Performs the HTTP half of pairing: `POST /api/pair` with the scanned
/// token. Doing this before opening the WebSocket means a wrong network,
/// an unreachable host, or a rejected/expired token fails fast — within
/// 5 seconds — with a clear reason, instead of the app silently hanging
/// on a socket that will never open.
class PairingService {
  Future<void> handshake(
    PairingPayload payload, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final uri = Uri.parse('${payload.httpBaseUrl}/api/pair');

    http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'token': payload.token}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const PairingException(
        "Couldn't connect to PC. Ensure both devices are on the same Wi-Fi network.",
      );
    } catch (_) {
      // Covers SocketException / connection refused / DNS failure, all of
      // which mean the same thing to the user: it couldn't reach the host.
      throw const PairingException(
        "Couldn't connect to PC. Ensure both devices are on the same Wi-Fi network.",
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const PairingException('That pairing code was rejected. Try scanning again.');
    }

    if (response.statusCode != 200) {
      throw const PairingException(
        "Couldn't connect to PC. Ensure both devices are on the same Wi-Fi network.",
      );
    }
  }
}
