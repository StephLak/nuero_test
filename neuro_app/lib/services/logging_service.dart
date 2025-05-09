// lib/services/logging_service.dart
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models.dart'; // For HelmetCommandType

abstract class LoggingService {
  Future<void> logHelmetAction(
    String userId,
    HelmetCommandType command,
    String status,
  );
}

class LoggingServiceImpl implements LoggingService {
  // For Android Emulator to connect to host's localhost: 10.0.2.2
  // For iOS Simulator or Desktop (if server on same machine): localhost or 127.0.0.1
  // For physical device on same network: Your computer's Wi-Fi IP address
  static const String _loggerServerUrl = 'http://10.0.2.2:3000/log';
  // static const String _loggerServerUrl = 'http://YOUR_COMPUTER_IP:3000/log';

  @override
  Future<void> logHelmetAction(
    String userId,
    HelmetCommandType command,
    String status,
  ) async {
    try {
      String commandString = command.name;
      if (command == HelmetCommandType.continueCmd) commandString = "continue";

      final response = await http
          .post(
            Uri.parse(_loggerServerUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'userId': userId,
              'command': commandString, // e.g., "start", "pause"
              'status': status, // "sent", "confirmed", "failed"
              'clientTimestamp': DateTime.now().toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 201) {
        if (kDebugMode) {
          print('LoggingService: Action logged: $commandString ($status)');
        }
      } else {
        if (kDebugMode) {
          print(
            'LoggingService: Failed to log action. Status: ${response.statusCode}, Body: ${response.body}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) print('LoggingService: Error logging action: $e');
    }
  }
}
