import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Result of the read-only `health_check` RPC.
class HealthResult {
  const HealthResult({required this.ok, this.schemaVersion});

  final bool ok;
  final String? schemaVersion;
}

typedef HealthCheck = Future<HealthResult> Function();

/// Calls the Supabase health endpoint. Overridden in tests.
final healthCheckProvider = Provider<HealthCheck>((ref) {
  return () async {
    final data = await Supabase.instance.client.rpc('health_check');
    final map = Map<String, dynamic>.from(data as Map);
    return HealthResult(
      ok: map['status'] == 'ok',
      schemaVersion: map['schema_version']?.toString(),
    );
  };
});
