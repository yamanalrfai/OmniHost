enum LogLevel { info, success, error, progress }

class LogEntry {
  final DateTime time;
  final String message;
  final LogLevel level;

  const LogEntry({
    required this.time,
    required this.message,
    required this.level,
  });
}
