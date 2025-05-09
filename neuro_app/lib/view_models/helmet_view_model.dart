// lib/viewmodels/helmet_viewmodel.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models.dart';
import '../services/helmet_service.dart';
import '../services/logging_service.dart';
import '../service_locator.dart';

class HelmetViewModel extends ChangeNotifier {
  final HelmetService _helmetService = locator<HelmetService>();
  final LoggingService _loggingService = locator<LoggingService>();

  late String _userId;
  String get userId => _userId;

  AppConnectionStatus _connectionStatus = AppConnectionStatus.disconnected;
  AppConnectionStatus get connectionStatus => _connectionStatus;

  ProgramStatus _programStatus = ProgramStatus.idle;
  ProgramStatus get programStatus => _programStatus;

  String _lastCommandSent = "None";
  String get lastCommandSent => _lastCommandSent;

  String _lastResponseReceived = "None";
  String get lastResponseReceived => _lastResponseReceived;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  Timer? _autoStopTimer; // For the 60-second auto-stop from simulator

  HelmetViewModel() {
    _userId = Uuid().v4(); // Generate a unique user ID for this session
    _helmetService.connectionStatusStream.listen((status) {
      _connectionStatus = status;
      if (status == AppConnectionStatus.disconnected ||
          status == AppConnectionStatus.failed) {
        _programStatus =
            ProgramStatus.idle; // Reset program status on disconnect
        _clearAutoStopTimer();
      }
      if (status == AppConnectionStatus.connected) {
        _errorMessage = null; // Clear error on successful connection
      }
      if (status == AppConnectionStatus.failed) {
        _errorMessage = "Failed to connect to helmet.";
      }
      notifyListeners();
    });

    _helmetService.responses.listen(
      (response) {
        _lastResponseReceived = response.status;
        _handleHelmetResponse(response);
        notifyListeners();
      },
      onError: (error) {
        _errorMessage = error.toString();
        _lastResponseReceived = "Error: $error";
        notifyListeners();
      },
    );
    _connectionStatus =
        _helmetService.currentConnectionStatus; // Initial status
  }

  void _clearAutoStopTimer() {
    _autoStopTimer?.cancel();
    _autoStopTimer = null;
  }

  void _handleHelmetResponse(HelmetResponse response) {
    _lastResponseReceived = response.toString();
    switch (response.status) {
      case 'connected':
        _connectionStatus = AppConnectionStatus.connected;
        _programStatus = ProgramStatus.idle;
        break;
      case 'start':
        _programStatus = ProgramStatus.running;
        _clearAutoStopTimer(); // Clear any existing timer
        // The simulator automatically sends "stop" after 60s.
        // We don't need a client-side timer to send stop, but can use one for UI.
        // For now, we rely on the simulator's "stop" message.
        break;
      case 'pause':
        if (_programStatus == ProgramStatus.running) {
          _programStatus = ProgramStatus.paused;
          _clearAutoStopTimer(); // Pausing stops the countdown for auto-stop
        }
        break;
      case 'continue': // Assuming simulator sends 'continue' on successful continue
        if (_programStatus == ProgramStatus.paused) {
          _programStatus = ProgramStatus.running;
          // If there was a concept of remaining time, resume countdown here
        }
        break;
      case 'stop':
        _programStatus = ProgramStatus.idle;
        _clearAutoStopTimer();
        break;
      case 'not_connected':
        _connectionStatus = AppConnectionStatus.disconnected;
        _programStatus = ProgramStatus.idle;
        _errorMessage = "Helmet reported not connected.";
        break;
      case 'not_running':
        _lastResponseReceived += " (Cannot pause/stop, not running)";
        break;
      case 'not_paused':
        _lastResponseReceived += " (Cannot continue, not paused)";
        break;
      default:
        if (response.error != null) {
          _errorMessage = "Helmet error: ${response.error}";
        }
        break;
    }
    notifyListeners();
  }

  Future<void> _executeCommand(HelmetCommandType command) async {
    if (_isBusy) return;
    _isBusy = true;
    _errorMessage = null;
    _lastCommandSent = command.name;
    notifyListeners();

    bool success = false;
    if (command == HelmetCommandType.pair) {
      if (_connectionStatus != AppConnectionStatus.connected) {
        await _helmetService.connect(); // connect internally sends pair
        // Success is determined by connection status stream update
        success =
            _helmetService.currentConnectionStatus ==
            AppConnectionStatus.connected;
      } else {
        _lastCommandSent = "Already Paired";
        success = true; // No action needed if already paired
      }
    } else {
      success = await _helmetService.sendCommand(command);
    }

    if (success) {
      _lastCommandSent = "${command.name} acknowledged by helmet";
      await _loggingService.logHelmetAction(_userId, command, "confirmed");
    } else {
      _lastCommandSent = "${command.name} failed or timed out";
      _errorMessage = "Command ${command.name} failed.";
      await _loggingService.logHelmetAction(_userId, command, "failed");
      // If pair failed, status is already updated by helmetService stream
      if (command != HelmetCommandType.pair &&
          _connectionStatus != AppConnectionStatus.connected) {
        _errorMessage = "Command failed. Helmet disconnected.";
      }
    }

    _isBusy = false;
    notifyListeners();
  }

  Future<void> pair() => _executeCommand(HelmetCommandType.pair);
  Future<void> start() => _executeCommand(HelmetCommandType.start);
  Future<void> pause() => _executeCommand(HelmetCommandType.pause);
  Future<void> stop() => _executeCommand(HelmetCommandType.stop);
  Future<void> continueProgram() =>
      _executeCommand(HelmetCommandType.continueCmd);

  Future<void> disconnect() async {
    _isBusy = true;
    notifyListeners();
    await _helmetService.disconnect();
    // Connection status will be updated by the stream
    _programStatus = ProgramStatus.idle;
    _lastCommandSent = "Disconnected";
    _isBusy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _clearAutoStopTimer();
    // _helmetService.dispose(); // If HelmetService had a dispose method
    super.dispose();
  }
}
