import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backend_bootstrap.dart';

/// Overridden in `main()` with the real result, and in tests with fakes.
/// Defaults to "not configured" so previews never touch the network.
final backendStatusProvider = Provider<BackendStatus>(
  (ref) => const BackendStatus.notConfigured(),
);
