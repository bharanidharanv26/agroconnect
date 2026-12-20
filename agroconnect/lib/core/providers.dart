import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/models.dart';

final supabaseProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

/// Emits auth changes except routine token refreshes.
final authStateProvider = StreamProvider<AuthState>((ref) {
  final client = ref.watch(supabaseProvider);
  return client.auth.onAuthStateChange.where(
    (state) => state.event != AuthChangeEvent.tokenRefreshed,
  );
});

final currentUserProvider = Provider<User?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(supabaseProvider).auth.currentUser;
});

final currentProfileProvider = FutureProvider<Profile?>((ref) async {
  ref.watch(authStateProvider);
  final client = ref.watch(supabaseProvider);
  final user = client.auth.currentUser;
  if (user == null) return null;
  for (var attempt = 0; attempt < 4; attempt++) {
    final row = await client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
    if (row != null) return Profile.fromMap(Map<String, dynamic>.from(row));
    await Future<void>.delayed(const Duration(milliseconds: 450));
  }
  throw StateError('Your profile was not found. Please sign out and try again.');
});

final currentFarmerProvider = FutureProvider<FarmerProfile?>((ref) async {
  final profile = await ref.watch(currentProfileProvider.future);
  if (profile == null || !profile.isFarmer) return null;
  final client = ref.watch(supabaseProvider);
  final row = await client
      .from('farmer_profiles')
      .select()
      .eq('user_id', profile.id)
      .maybeSingle();
  if (row == null) return null;
  return FarmerProfile.fromMap(Map<String, dynamic>.from(row));
});

/// Bumped after mutations that affect the current user's cart badge.
final cartRevisionProvider = NotifierProvider<CartRevision, int>(
  CartRevision.new,
);

class CartRevision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state = state + 1;
}

final cartCountProvider = FutureProvider<int>((ref) async {
  ref.watch(cartRevisionProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) return 0;
  final rows = await ref
      .watch(supabaseProvider)
      .from('cart_items')
      .select('quantity')
      .eq('customer_id', user.id);
  return rows.length;
});

final unreadNotificationsProvider = FutureProvider<int>((ref) async {
  ref.watch(authStateProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) return 0;
  final rows = await ref
      .watch(supabaseProvider)
      .from('notifications')
      .select('id')
      .eq('user_id', user.id)
      .eq('is_read', false);
  return rows.length;
});
