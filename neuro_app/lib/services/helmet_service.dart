// lib/services/helmet_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart'; // For kDebugMode
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/status.dart' as status;
import '../models.dart';

abstract class HelmetService {
  Stream<HelmetResponse> get responses;
  Stream<AppConnectionStatus> get connectionStatusStream;
  AppConnectionStatus get currentConnectionStatus;

  Future<void> connect();
  Future<void> disconnect();
  Future<bool> sendCommand(
    HelmetCommandType command, {
    Map<String, dynamic> data = const {},
  });
}

class HelmetServiceImpl implements HelmetService {
  // For Android Emulator to connect to host's localhost: 10.0.2.2
  // For iOS Simulator or Desktop (if server on same machine): localhost or 127.0.0.1
  // For physical device on same network: Your computer's Wi-Fi IP address
  static const String _simulatorUrl = 'ws://10.0.2.2:8000';
  // static const String _simulatorUrl = 'ws://YOUR_COMPUTER_IP:8000'; // For physical device

  IOWebSocketChannel? _channel;
  final StreamController<HelmetResponse> _responseController =
      StreamController.broadcast();
  final StreamController<AppConnectionStatus> _connectionStatusController =
      StreamController.broadcast();

  AppConnectionStatus _currentStatus = AppConnectionStatus.disconnected;

  // To manage command-response with retries
  final Map<String, Completer<bool>> _pendingCommands = {};
  final int _commandRetryCount = 2; // Number of retries
  final Duration _commandTimeout = Duration(
    seconds: 4,
  ); // Timeout for each attempt

  HelmetServiceImpl() {
    _connectionStatusController.add(_currentStatus);
  }

  @override
  Stream<HelmetResponse> get responses => _responseController.stream;
  @override
  Stream<AppConnectionStatus> get connectionStatusStream =>
      _connectionStatusController.stream;
  @override
  AppConnectionStatus get currentConnectionStatus => _currentStatus;

  void _updateConnectionStatus(AppConnectionStatus status) {
    if (_currentStatus != status) {
      _currentStatus = status;
      _connectionStatusController.add(status);
      if (kDebugMode) {
        print("HelmetService: Connection status updated to $status");
      }
    }
  }

  @override
  Future<void> connect() async {
    if (_currentStatus == AppConnectionStatus.connected ||
        _currentStatus == AppConnectionStatus.pairing) {
      return;
    }
    _updateConnectionStatus(AppConnectionStatus.pairing);
    try {
      _channel = IOWebSocketChannel.connect(Uri.parse(_simulatorUrl));
      _channel!.stream.listen(
        _handleMessage,
        onDone: () {
          if (kDebugMode) {
            print('HelmetService: WebSocket disconnected (onDone)');
          }
          _updateConnectionStatus(AppConnectionStatus.disconnected);
        },
        onError: (error) {
          if (kDebugMode) print('HelmetService: WebSocket error: $error');
          _updateConnectionStatus(AppConnectionStatus.failed);
        },
      );
      // After establishing connection, send "pair" command
      bool paired = await _sendCommandInternal(
        HelmetCommandType.pair,
        _getCommandPayload(HelmetCommandType.pair),
      );
      if (paired) {
        // The _handleMessage will set it to connected based on "connected" status response
        // _updateConnectionStatus(AppConnectionStatus.connected); // Let response handler do this
      } else {
        _updateConnectionStatus(AppConnectionStatus.failed);
        await disconnect(); // Clean up
      }
    } catch (e) {
      if (kDebugMode) print('HelmetService: Error connecting: $e');
      _updateConnectionStatus(AppConnectionStatus.failed);
    }
  }

  void _handleMessage(dynamic message) {
    if (kDebugMode) print('HelmetService RX: $message');
    try {
      final Map<String, dynamic> jsonData = jsonDecode(message as String);
      final response = HelmetResponse.fromJson(jsonData);
      _responseController.add(response);

      // Handle connection status specifically for "pair" response
      if (response.status == 'connected') {
        _updateConnectionStatus(AppConnectionStatus.connected);
      }
      if (response.status == 'not_connected') {
        // This might happen if we send a command before pairing is fully confirmed
        // or if simulator loses connection state.
        _updateConnectionStatus(AppConnectionStatus.disconnected);
      }

      // Try to complete a pending command
      // The key in _pendingCommands is the string representation of HelmetCommandType
      String commandKey = response.status; // e.g. "start", "pause"
      if (response.status == "connected") {
        commandKey = HelmetCommandType.pair.name;
      }

      if (_pendingCommands.containsKey(commandKey) &&
          !_pendingCommands[commandKey]!.isCompleted) {
        _pendingCommands[commandKey]!.complete(true);
      }
    } catch (e) {
      if (kDebugMode) print('HelmetService: Error parsing message: $e');
      _responseController.addError('Error parsing message: $e');
    }
  }

  @override
  Future<void> disconnect() async {
    _pendingCommands.forEach((key, completer) {
      if (!completer.isCompleted) {
        completer.completeError('Disconnected');
      }
    });
    _pendingCommands.clear();
    await _channel?.sink.close(status.goingAway);
    _channel = null;
    _updateConnectionStatus(AppConnectionStatus.disconnected);
    if (kDebugMode) print('HelmetService: Manually disconnected.');
  }

  Map<String, String> _getCommandPayload(HelmetCommandType command) {
    String commandString = command.name;
    if (command == HelmetCommandType.continueCmd) commandString = "continue";
    return {"command": commandString};
  }

  Future<bool> _sendCommandInternal(
    HelmetCommandType commandType,
    Map<String, dynamic> payload,
  ) async {
    if (_currentStatus != AppConnectionStatus.connected &&
        commandType != HelmetCommandType.pair) {
      if (kDebugMode) {
        print(
          "HelmetService: Cannot send command ${commandType.name}, not connected.",
        );
      }
      return false;
    }
    if (_channel == null && commandType != HelmetCommandType.pair) {
      if (kDebugMode) {
        print("HelmetService: Channel is null, cannot send command.");
      }
      return false;
    }

    String commandKey = commandType.name; // "pair", "start", etc.

    for (int attempt = 0; attempt <= _commandRetryCount; attempt++) {
      final completer = Completer<bool>();
      _pendingCommands[commandKey] = completer;

      if (kDebugMode) {
        print(
          'HelmetService TX: ${jsonEncode(payload)} (Attempt ${attempt + 1})',
        );
      }
      _channel!.sink.add(jsonEncode(payload));

      try {
        await completer.future.timeout(_commandTimeout);
        _pendingCommands.remove(commandKey); // Clean up successful command
        return true; // Command acknowledged
      } on TimeoutException {
        if (kDebugMode) {
          print(
            'HelmetService: Command ${commandType.name} timed out (Attempt ${attempt + 1})',
          );
        }
        _pendingCommands.remove(commandKey); // Clean up timed-out completer
        if (attempt == _commandRetryCount) {
          if (kDebugMode) {
            print(
              'HelmetService: Command ${commandType.name} failed after all retries.',
            );
          }
          return false; // All retries failed
        }
        // else, loop will retry
      } catch (e) {
        if (kDebugMode) {
          print('HelmetService: Error sending command ${commandType.name}: $e');
        }
        _pendingCommands.remove(commandKey);
        return false; // Error during send/wait
      }
    }
    return false; // Should not be reached if logic is correct
  }

  @override
  Future<bool> sendCommand(
    HelmetCommandType command, {
    Map<String, dynamic> data = const {},
  }) async {
    if (_currentStatus != AppConnectionStatus.connected) {
      if (kDebugMode) print("Cannot send ${command.name}, not connected.");
      // For pair command, connect() handles it.
      if (command == HelmetCommandType.pair) {
        await connect(); // This will internally send pair
        // The success is determined by the connection status change
        return _currentStatus == AppConnectionStatus.connected;
      }
      return false;
    }
    return _sendCommandInternal(command, _getCommandPayload(command));
  }

  void dispose() {
    disconnect();
    _responseController.close();
    _connectionStatusController.close();
  }
}
