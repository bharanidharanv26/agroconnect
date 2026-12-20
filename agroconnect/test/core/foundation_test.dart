import 'package:agroconnect/core/config/app_config.dart';
import 'package:agroconnect/core/localization/app_localizations.dart';
import 'package:agroconnect/core/utils/currency.dart';
import 'package:agroconnect/core/utils/validators.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig', () {
    test('is not configured when values are empty', () {
      const config = AppConfig(
        supabaseUrl: '',
        supabaseAnonKey: '',
        environment: 'development',
      );
      expect(config.isSupabaseConfigured, isFalse);
    });

    test('accepts an https project URL with an anon key', () {
      const config = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'sb_publishable_example',
        environment: 'development',
      );
      expect(config.isSupabaseConfigured, isTrue);
      expect(config.isProduction, isFalse);
    });

    test('accepts a local Supabase URL for development', () {
      const config = AppConfig(
        supabaseUrl: 'http://127.0.0.1:54321',
        supabaseAnonKey: 'local-anon-key',
        environment: 'development',
      );
      expect(config.isSupabaseConfigured, isTrue);
    });

    test('rejects plain http for non-local hosts', () {
      const config = AppConfig(
        supabaseUrl: 'http://example.supabase.co',
        supabaseAnonKey: 'anon-key',
        environment: 'development',
      );
      expect(config.isSupabaseConfigured, isFalse);
    });

    test('rejects placeholder and secret keys', () {
      const placeholder = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'YOUR_SUPABASE_ANON_KEY',
        environment: 'development',
      );
      const secret = AppConfig(
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'sb_secret_do_not_use_in_client',
        environment: 'production',
      );
      expect(placeholder.isSupabaseConfigured, isFalse);
      expect(secret.isSupabaseConfigured, isFalse);
    });
  });

  group('Indian phone and pincode validators', () {
    test('normalizes common Indian mobile formats', () {
      expect(normalizeIndianPhone('+91 98765 43210'), '9876543210');
      expect(normalizeIndianPhone('098765-43210'), '9876543210');
      expect(normalizeIndianPhone('919876543210'), '9876543210');
      expect(normalizeIndianPhone('9876543210'), '9876543210');
    });

    test('rejects invalid mobile numbers', () {
      expect(normalizeIndianPhone('5876543210'), isNull);
      expect(normalizeIndianPhone('98765'), isNull);
      expect(validateIndianPhone(''), isNotNull);
      expect(
        validateIndianPhone('12345'),
        'Enter a valid 10-digit Indian mobile number',
      );
      expect(validateIndianPhone('+91 98765 43210'), isNull);
    });

    test('validates six-digit pincodes', () {
      expect(validatePincode('641001'), isNull);
      expect(validatePincode('041001'), isNotNull);
      expect(validatePincode('64100'), isNotNull);
      expect(validatePincode('64100a'), isNotNull);
    });

    test('validates required fields', () {
      expect(
        validateRequired('  ', field: 'Farm name'),
        'Farm name is required',
      );
      expect(validateRequired('Green Valley'), isNull);
    });
  });

  group('Indian currency formatting', () {
    test('formats rupees with Indian digit grouping', () {
      expect(formatInr(1250.5), '₹1,250.50');
      expect(formatInr(125000), '₹1,25,000.00');
      expect(formatInr(0), '₹0.00');
    });
  });

  group('Localisation', () {
    test('provides natural English and Tamil strings', () {
      const english = AppLocalizations(Locale('en'));
      const tamil = AppLocalizations(Locale('ta'));

      expect(english.tagline, 'Farm Fresh. Direct to You.');
      expect(tamil.tagline, 'பண்ணையிலிருந்து நேரடியாக உங்களுக்கு.');
      expect(tamil.schemaVersion('1'), 'திட்ட அமைப்பு பதிப்பு 1');
      expect(english.statusConnected, isNot(tamil.statusConnected));
    });

    test('falls back to English for an unknown language code', () {
      const unknown = AppLocalizations(Locale('fr'));
      expect(unknown.languageCode, 'en');
      expect(unknown.statusTitle, 'Backend status');
    });
  });
}
