import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Overridden in `main()` after loading preferences before the app starts.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

class LocaleController extends Notifier<Locale> {
  static const String storageKey = 'app_locale';

  @override
  Locale build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return Locale(prefs.getString(storageKey) == 'ta' ? 'ta' : 'en');
  }

  Future<void> setLanguage(String languageCode) async {
    final next = languageCode == 'ta' ? const Locale('ta') : const Locale('en');
    if (state == next) return;
    state = next;
    await ref
        .read(sharedPreferencesProvider)
        .setString(storageKey, next.languageCode);
  }
}

final localeControllerProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);
