/// Compile-time application configuration.
///
/// Values are supplied at build time, for example:
/// `flutter run --dart-define-from-file=config/dev.json`.
/// Secrets must never be committed or placed in source code.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.environment,
  });

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
      environment: String.fromEnvironment(
        'APP_ENV',
        defaultValue: 'development',
      ),
    );
  }

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String environment;

  bool get isProduction => environment == 'production';

  /// True when the Supabase URL and public anon key look usable.
  ///
  /// The service-role key must never be used in the client. A key starting
  /// with `sb_secret_` is rejected here to catch that mistake early.
  bool get isSupabaseConfigured {
    final key = supabaseAnonKey.trim();
    if (key.isEmpty || key.startsWith('sb_secret_') || key.contains('YOUR_')) {
      return false;
    }

    final uri = Uri.tryParse(supabaseUrl.trim());
    if (uri == null || uri.host.isEmpty || !uri.hasScheme) {
      return false;
    }
    if (uri.scheme == 'https') {
      return true;
    }
    if (uri.scheme == 'http') {
      return uri.host == 'localhost' ||
          uri.host == '127.0.0.1' ||
          uri.host == '10.0.2.2';
    }
    return false;
  }
}
