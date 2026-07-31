import 'package:shared_preferences/shared_preferences.dart';

import '../models/pairing_payload.dart';

/// Wraps SharedPreferences so pairing details survive an app restart.
/// This is new — the project didn't have a persistence layer before —
/// so swap this out if you already have a preferred storage solution.
class PairingStorage {
  static const _ipKey = 'omnihost_paired_ip';
  static const _portKey = 'omnihost_paired_port';
  static const _tokenKey = 'omnihost_paired_token';

  Future<void> save(PairingPayload payload) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ipKey, payload.ip);
    await prefs.setInt(_portKey, payload.port);
    await prefs.setString(_tokenKey, payload.token);
  }

  Future<PairingPayload?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final ip = prefs.getString(_ipKey);
    final port = prefs.getInt(_portKey);
    final token = prefs.getString(_tokenKey);
    if (ip == null || port == null || token == null) return null;
    return PairingPayload(ip: ip, port: port, token: token);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_ipKey);
    await prefs.remove(_portKey);
    await prefs.remove(_tokenKey);
  }
}
