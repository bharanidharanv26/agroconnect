import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/localization/locale_controller.dart';
import 'core/services/backend_bootstrap.dart';
import 'core/services/backend_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();
  final preferences = await SharedPreferences.getInstance();
  final backendStatus = await initializeBackend(config);

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        backendStatusProvider.overrideWithValue(backendStatus),
      ],
      child: const AgroConnectApp(),
    ),
  );
}
