/// The mobile app's relationship to the daemon running on the home server.
enum DaemonStatus {
  /// Never paired this session.
  idle,

  /// Handshake in flight.
  connecting,

  /// Paired and the socket is alive.
  online,

  /// Was online, the socket dropped.
  offline,

  /// The last pairing attempt failed.
  error,
}
