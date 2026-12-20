import 'package:agroconnect/app.dart';
import 'package:agroconnect/core/localization/locale_controller.dart';
import 'package:agroconnect/core/services/backend_bootstrap.dart';
import 'package:agroconnect/core/services/backend_providers.dart';
import 'package:agroconnect/core/services/health_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _preferences([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Widget _app({
  required SharedPreferences preferences,
  BackendStatus backendStatus = const BackendStatus.notConfigured(),
  HealthCheck? healthCheck,
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      backendStatusProvider.overrideWithValue(backendStatus),
      if (healthCheck != null)
        healthCheckProvider.overrideWithValue(healthCheck),
    ],
    child: const AgroConnectApp(),
  );
}

void main() {
  testWidgets('shows setup guidance when Supabase is not configured', (
    tester,
  ) async {
    final prefs = await _preferences();
    await tester.pumpWidget(_app(preferences: prefs));
    await tester.pumpAndSettle();

    expect(find.text('AgroConnect'), findsOneWidget);
    expect(find.text('Supabase is not configured'), findsOneWidget);
    expect(find.text('Phase 1 of 12'), findsOneWidget);
    expect(find.textContaining('config/dev.json'), findsOneWidget);
  });

  testWidgets('switches between English and Tamil and saves the choice', (
    tester,
  ) async {
    final prefs = await _preferences();
    await tester.pumpWidget(_app(preferences: prefs));
    await tester.pumpAndSettle();

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('தமிழ்').last);
    await tester.pumpAndSettle();

    expect(find.text('பண்ணையிலிருந்து நேரடியாக உங்களுக்கு.'), findsOneWidget);
    expect(find.text('Supabase இன்னும் அமைக்கப்படவில்லை'), findsOneWidget);
    expect(prefs.getString(LocaleController.storageKey), 'ta');
  });

  testWidgets('restores the saved Tamil language on start', (tester) async {
    final prefs = await _preferences({LocaleController.storageKey: 'ta'});
    await tester.pumpWidget(_app(preferences: prefs));
    await tester.pumpAndSettle();

    expect(find.text('பின்புல நிலை'), findsOneWidget);
    expect(find.text('Backend status'), findsNothing);
  });

  testWidgets('shows connected state when the database health check passes', (
    tester,
  ) async {
    final prefs = await _preferences();
    await tester.pumpWidget(
      _app(
        preferences: prefs,
        backendStatus: const BackendStatus.ready(),
        healthCheck: () async =>
            const HealthResult(ok: true, schemaVersion: '1'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Connected to Supabase'), findsOneWidget);
    expect(find.text('Schema version 1'), findsOneWidget);
    expect(find.text('Check connection again'), findsOneWidget);
  });

  testWidgets('retry recovers after a failed health check', (tester) async {
    final prefs = await _preferences();
    var attempts = 0;
    await tester.pumpWidget(
      _app(
        preferences: prefs,
        backendStatus: const BackendStatus.ready(),
        healthCheck: () async {
          attempts += 1;
          if (attempts == 1) {
            throw Exception('offline');
          }
          return const HealthResult(ok: true, schemaVersion: '1');
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Backend connection failed'), findsOneWidget);
    expect(find.textContaining('offline'), findsOneWidget);

    await tester.ensureVisible(find.text('Check connection again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check connection again'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('Connected to Supabase'), findsOneWidget);
  });

  testWidgets('shows initialisation failure without a retry button', (
    tester,
  ) async {
    final prefs = await _preferences();
    await tester.pumpWidget(
      _app(
        preferences: prefs,
        backendStatus: const BackendStatus.failed('Invalid Supabase URL'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Backend connection failed'), findsOneWidget);
    expect(find.text('Invalid Supabase URL'), findsOneWidget);
    expect(find.text('Check connection again'), findsNothing);
  });

  testWidgets('fits a narrow phone screen without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await _preferences();
    await tester.pumpWidget(_app(preferences: prefs));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Supabase is not configured'), findsOneWidget);
  });

  testWidgets('uses a two-column layout on wide screens', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await _preferences();
    await tester.pumpWidget(
      _app(
        preferences: prefs,
        backendStatus: const BackendStatus.ready(),
        healthCheck: () async =>
            const HealthResult(ok: true, schemaVersion: '1'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Connected to Supabase'), findsOneWidget);
    final hero = tester.getTopLeft(find.text('Phase 1 of 12'));
    final status = tester.getTopLeft(find.text('Backend status'));
    expect((hero.dy - status.dy).abs(), lessThan(120));
    expect(status.dx, greaterThan(hero.dx));
  });
}
