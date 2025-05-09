// lib/service_locator.dart
import 'package:get_it/get_it.dart';
import 'services/helmet_service.dart';
import 'services/logging_service.dart';

final locator = GetIt.instance;

void setupLocator() {
  // Services
  locator.registerLazySingleton<HelmetService>(() => HelmetServiceImpl());
  locator.registerLazySingleton<LoggingService>(() => LoggingServiceImpl());
}
