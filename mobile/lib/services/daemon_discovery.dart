import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_multicast_lock/flutter_multicast_lock.dart';
import 'package:multicast_dns/multicast_dns.dart';

const _serviceType = '_omnihost._tcp.local';

/// A daemon found on the local network via mDNS, with its currently
/// resolved IP and port.
class DiscoveredDaemon {
  final String ip;
  final int port;
  const DiscoveredDaemon({required this.ip, required this.port});
}

/// Browses the local network for a running OmniHost daemon and matches it
/// against a token the app already trusts (from its last successful
/// pairing), so it can follow the daemon across a DHCP-assigned IP change
/// without the user re-scanning the QR code.
///
/// Matching is done via [PairingPayload.token] hashed the same way the
/// daemon hashes it for its TXT record (see pairing.py's get_token_hash) —
/// the raw token itself is never sent back out over the network here,
/// only compared locally against what the daemon already broadcast.
class DaemonDiscovery {
  /// Searches for up to [timeout] and returns the first daemon whose
  /// advertised `token_hash` matches [expectedToken]'s hash, or `null` if
  /// none was found in time. Never throws — a failure to discover is a
  /// normal, expected outcome (e.g. the daemon is off, or mDNS is blocked
  /// by the router), not an error.
  Future<DiscoveredDaemon?> findMatchingDaemon({
    required String expectedToken,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final expectedHash = sha256.convert(utf8.encode(expectedToken)).toString().substring(0, 16);

    // Required on Android for the Wi-Fi radio to actually deliver
    // multicast packets to the app at all — without it, discovery works
    // fine on emulators/desktop but silently finds nothing on most real
    // phones. No-op on every other platform.
    final lock = FlutterMulticastLock();
    await lock.acquireMulticastLock();

    final client = MDnsClient();
    try {
      await client.start();
      final completer = Completer<DiscoveredDaemon?>();
      unawaited(_search(client, expectedHash, completer));
      return await completer.future.timeout(timeout, onTimeout: () => null);
    } catch (_) {
      return null;
    } finally {
      client.stop();
      await lock.releaseMulticastLock();
    }
  }

  Future<void> _search(
    MDnsClient client,
    String expectedHash,
    Completer<DiscoveredDaemon?> completer,
  ) async {
    try {
      await for (final PtrResourceRecord ptr in client.lookup<PtrResourceRecord>(
        ResourceRecordQuery.serverPointer(_serviceType),
      )) {
        if (completer.isCompleted) return;

        await for (final SrvResourceRecord srv in client.lookup<SrvResourceRecord>(
          ResourceRecordQuery.service(ptr.domainName),
        )) {
          if (completer.isCompleted) return;

          final props = <String, String>{};
          await for (final TxtResourceRecord txt in client.lookup<TxtResourceRecord>(
            ResourceRecordQuery.text(ptr.domainName),
          )) {
            // Each TXT entry (e.g. "token_hash=abc123") comes back on its
            // own line — see the multicast_dns package's TXT decoder.
            for (final line in txt.text.split('\n')) {
              final separator = line.indexOf('=');
              if (separator == -1) continue;
              props[line.substring(0, separator)] = line.substring(separator + 1);
            }
            break; // one TXT response is enough
          }

          if (props['token_hash'] != expectedHash) continue;

          await for (final IPAddressResourceRecord ip in client.lookup<IPAddressResourceRecord>(
            ResourceRecordQuery.addressIPv4(srv.target),
          )) {
            if (!completer.isCompleted) {
              completer.complete(DiscoveredDaemon(ip: ip.address.address, port: srv.port));
            }
            return;
          }
        }
      }
    } catch (_) {
      // Fall through — the caller's timeout already resolves to "not
      // found", which is exactly the right outcome here too.
    }
  }
}
