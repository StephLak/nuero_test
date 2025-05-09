// lib/models.dart

enum AppConnectionStatus { disconnected, pairing, connected, failed }

enum ProgramStatus {
  idle, // Not running, or after a stop
  running,
  paused,
}

// Commands sent TO the helmet
enum HelmetCommandType {
  pair,
  start,
  pause,
  stop,
  continueCmd, // Renamed to avoid conflict with 'continue' keyword
}

// Status/responses FROM the helmet (simplified)
class HelmetResponse {
  final String
  status; // e.g., "connected", "start", "pause", "stop", "not_connected", etc.
  final String? error; // e.g., "Invalid JSON", "Unknown command"
  final Map<String, dynamic> rawData;

  HelmetResponse({required this.status, this.error, required this.rawData});

  factory HelmetResponse.fromJson(Map<String, dynamic> json) {
    return HelmetResponse(
      status:
          json['status'] ??
          json['error'] ??
          'unknown', // Prioritize status, then error
      error: json['error'],
      rawData: json,
    );
  }

  @override
  String toString() =>
      'HelmetResponse(status: $status, error: $error, raw: $rawData)';
}
