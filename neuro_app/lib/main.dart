// lib/main.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'service_locator.dart';
import 'view_models/helmet_view_model.dart';
import 'models.dart'; // For enums

void main() {
  setupLocator(); // Setup GetIt for service injection
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => HelmetViewModel(),
      child: MaterialApp(
        title: 'Helmet Control',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          primaryColor: Colors.teal,
          colorScheme: ColorScheme.fromSwatch(
            brightness: Brightness.dark,
            primarySwatch: Colors.teal,
          ).copyWith(secondary: Colors.amberAccent),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              textStyle: const TextStyle(fontSize: 16),
            ),
          ),
        ),
        home: const HelmetControlScreen(),
      ),
    );
  }
}

class HelmetControlScreen extends StatelessWidget {
  const HelmetControlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final viewModel = Provider.of<HelmetViewModel>(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Helmet Control Panel')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusDisplay(viewModel: viewModel),
            const SizedBox(height: 20),
            if (viewModel.isBusy)
              const Center(child: CircularProgressIndicator()),
            if (viewModel.errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  viewModel.errorMessage!,
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 20),
            _ControlButtons(viewModel: viewModel),
            const Spacer(),
            Text(
              "User ID: ${viewModel.userId}",
              style: TextStyle(color: Colors.grey[600], fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'Last Sent: ${viewModel.lastCommandSent}',
              style: TextStyle(color: Colors.grey[400]),
              textAlign: TextAlign.center,
            ),
            Text(
              'Last Received: ${viewModel.lastResponseReceived}',
              style: TextStyle(color: Colors.grey[400]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusDisplay extends StatelessWidget {
  final HelmetViewModel viewModel;
  const _StatusDisplay({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    String connectionText;
    Color connectionColor;

    switch (viewModel.connectionStatus) {
      case AppConnectionStatus.disconnected:
        connectionText = 'Disconnected';
        connectionColor = Colors.redAccent;
        break;
      case AppConnectionStatus.pairing:
        connectionText = 'Pairing...';
        connectionColor = Colors.orangeAccent;
        break;
      case AppConnectionStatus.connected:
        connectionText = 'Connected';
        connectionColor = Colors.greenAccent;
        break;
      case AppConnectionStatus.failed:
        connectionText = 'Connection Failed';
        connectionColor = Colors.red;
        break;
    }

    String programText;
    switch (viewModel.programStatus) {
      case ProgramStatus.idle:
        programText = 'Program Idle';
        break;
      case ProgramStatus.running:
        programText = 'Program Running';
        break;
      case ProgramStatus.paused:
        programText = 'Program Paused';
        break;
    }

    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Text(
              connectionText,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: connectionColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              programText,
              style: TextStyle(fontSize: 16, color: Colors.grey[300]),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlButtons extends StatelessWidget {
  final HelmetViewModel viewModel;
  const _ControlButtons({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    bool isConnected =
        viewModel.connectionStatus == AppConnectionStatus.connected;
    bool isRunning = viewModel.programStatus == ProgramStatus.running;
    bool isPaused = viewModel.programStatus == ProgramStatus.paused;
    bool isIdle = viewModel.programStatus == ProgramStatus.idle;

    return Column(
      children: [
        if (viewModel.connectionStatus != AppConnectionStatus.connected &&
            viewModel.connectionStatus != AppConnectionStatus.pairing)
          ElevatedButton.icon(
            icon: const Icon(Icons.bluetooth_searching),
            label: const Text('Pair with Helmet'),
            onPressed: viewModel.isBusy ? null : viewModel.pair,
          ),
        if (viewModel.connectionStatus == AppConnectionStatus.connected)
          ElevatedButton.icon(
            icon: const Icon(Icons.bluetooth_disabled),
            label: const Text('Disconnect'),
            onPressed: viewModel.isBusy ? null : viewModel.disconnect,
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red[700]),
          ),

        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            ElevatedButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start'),
              onPressed:
                  viewModel.isBusy || !isConnected || isRunning
                      ? null
                      : viewModel.start,
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.pause),
              label: const Text('Pause'),
              onPressed:
                  viewModel.isBusy || !isConnected || !isRunning
                      ? null
                      : viewModel.pause,
            ),
            ElevatedButton.icon(
              icon: const Icon(
                Icons.play_circle_filled,
              ), // Or Icons.replay for resume
              label: const Text('Continue'),
              onPressed:
                  viewModel.isBusy || !isConnected || !isPaused
                      ? null
                      : viewModel.continueProgram,
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.stop),
              label: const Text('Stop'),
              onPressed:
                  viewModel.isBusy || !isConnected || isIdle
                      ? null
                      : viewModel.stop,
            ),
          ],
        ),
      ],
    );
  }
}
