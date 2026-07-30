import 'dart:convert';

/// The pairing details encoded in the daemon's QR code:
/// `{"ip": "192.168.1.15", "port": 8000, "token": "sec_token_xyz123"}`.
class PairingPayload {
  final String ip;
  final int port;
  final String token;

  const PairingPayload({
    required this.ip,
    required this.port,
    required this.token,
  });

  String get httpBaseUrl => 'http://$ip:$port';
  String get wsBaseUrl => 'ws://$ip:$port';

  @override
  String toString() => 'PairingPayload(ip: $ip, port: $port, token: ****)';
}

/// Thrown by [parsePairingPayload] with a message safe to show directly
/// to the user.
class PairingParseException implements Exception {
  final String message;
  const PairingParseException(this.message);

  @override
  String toString() => message;
}

/// Parses and validates a scanned QR string against the daemon's pairing
/// contract. Never throws anything other than [PairingParseException], so
/// callers can catch just that one type and show `e.message` directly.
PairingPayload parsePairingPayload(String raw) {
  dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    throw const PairingParseException('That QR code is not valid OmniHost pairing data.');
  }

  if (decoded is! Map<String, dynamic>) {
    throw const PairingParseException('That QR code is not valid OmniHost pairing data.');
  }

  final ip = decoded['ip'];
  final port = decoded['port'];
  final token = decoded['token'];

  if (ip is! String || ip.trim().isEmpty) {
    throw const PairingParseException("The QR code is missing a valid server address.");
  }

  // Port may arrive as an int or, depending on the encoder, a numeric
  // string — accept both, but validate the resulting range strictly.
  final parsedPort = port is int ? port : int.tryParse(port?.toString() ?? '');
  if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
    throw const PairingParseException('The QR code has an invalid port.');
  }

  if (token is! String || token.trim().isEmpty) {
    throw const PairingParseException('The QR code is missing a pairing token.');
  }

  final trimmedIp = ip.trim();
  final dottedQuad = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
  if (dottedQuad.hasMatch(trimmedIp)) {
    final outOfRange = trimmedIp.split('.').map(int.parse).any((octet) => octet > 255);
    if (outOfRange) {
      throw const PairingParseException('The QR code has an invalid server address.');
    }
  }

  return PairingPayload(ip: trimmedIp, port: parsedPort, token: token.trim());
}
