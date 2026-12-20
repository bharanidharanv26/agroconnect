import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

enum BackendState { notConfigured, ready, failed }

/// Result of starting the Supabase client. Contains no credentials.
class BackendStatus {
  const BackendStatus._(this.state, {this.message});

  const BackendStatus.notConfigured() : this._(BackendState.notConfigured);
  const BackendStatus.ready() : this._(BackendState.ready);
  const BackendStatus.failed(String message)
    : this._(BackendState.failed, message: message);

  final BackendState state;
  final String? message;

  bool get isReady => state == BackendState.ready;
}

/// Starts Supabase only when URL and anon key are supplied.
///
/// Initialisation failures are captured as a status instead of crashing the
/// app, so the setup screen can explain what is wrong.
Future<BackendStatus> initializeBackend(AppConfig config) async {
  if (!config.isSupabaseConfigured) {
    return const BackendStatus.notConfigured();
  }
  try {
    await Supabase.initialize(
      url: config.supabaseUrl.trim(),
      publishableKey: config.supabaseAnonKey.trim(),
    );
    return const BackendStatus.ready();
  } catch (error) {
    return BackendStatus.failed(error.toString());
  }
}
