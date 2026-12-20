import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../localization/app_localizations.dart';

/// Converts backend and auth errors into short, user-facing messages.
String appErrorMessage(BuildContext context, Object error) {
  String? raw;
  if (error is AuthException) {
    raw = error.message;
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return context.tr('Incorrect email or password.');
    }
    if (lower.contains('email not confirmed')) {
      return context.tr('Please confirm your email first. Check your inbox.');
    }
    if (lower.contains('user already registered') ||
        lower.contains('already been registered')) {
      return context.tr('An account already exists for this email.');
    }
    if (lower.contains('password should be at least') ||
        lower.contains('password is too short')) {
      return context.tr('Password must be at least 8 characters.');
    }
    if (lower.contains('rate limit') || lower.contains('too many')) {
      return context.tr('Too many attempts. Please wait and try again.');
    }
  } else if (error is PostgrestException) {
    raw = error.message;
    final lower = raw.toLowerCase();
    if (lower.contains('row-level security') ||
        lower.contains('permission denied') ||
        lower.contains('not allowed') ||
        lower.contains('violates row-level security')) {
      return context.tr('You do not have permission to do this.');
    }
    if (lower.contains('duplicate key') || lower.contains('already exists')) {
      if (lower.contains('reviews') || lower.contains('customer_id_product_id')) {
        return context.tr('You already reviewed this product.');
      }
      return context.tr('This record already exists.');
    }
    if (lower.contains('function') && lower.contains('not find')) {
      return context.tr('The database is missing a required function. Apply the latest migrations.');
    }
  } else if (error is StorageException) {
    raw = error.message;
    return context.tr('Upload failed. Use a JPG, PNG, or WebP image within the size limit.');
  } else {
    raw = error.toString().replaceFirst('Exception: ', '');
  }
  raw = raw.replaceFirst('Exception: ', '').trim();
  if (raw.length > 300) raw = '${raw.substring(0, 300)}...';
  return raw;
}

final DateFormat _dateTimeFormat = DateFormat('dd MMM yyyy, HH:mm');
final DateFormat _dateFormat = DateFormat('dd MMM yyyy');

String formatDateTime(String? iso) {
  if (iso == null || iso.isEmpty) return '-';
  final value = DateTime.tryParse(iso)?.toLocal();
  return value == null ? iso : _dateTimeFormat.format(value);
}

String formatDate(String? iso) {
  if (iso == null || iso.isEmpty) return '-';
  final value = DateTime.tryParse(iso)?.toLocal();
  return value == null ? iso : _dateFormat.format(value);
}

String formatQty(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

String unitLabel(BuildContext context, String unit) => context.tr('unit.$unit');

String statusLabel(BuildContext context, String status) =>
    context.tr('status.$status');

String roleLabel(BuildContext context, String role) => context.tr('role.$role');

String addressLine(Map<String, dynamic> address) {
  String? s(String key) {
    final v = address[key];
    if (v == null) return null;
    final t = v.toString().trim();
    return t.isEmpty ? null : t;
  }

  return [
    s('recipient_name'),
    s('line1'),
    s('line2'),
    s('village'),
    s('taluk'),
    s('city'),
    s('district'),
    s('state'),
    s('pincode'),
  ].whereType<String>().join(', ');
}

String? stringField(Map<String, dynamic>? map, String key) {
  final v = map?[key];
  if (v == null) return null;
  final t = v.toString().trim();
  return t.isEmpty ? null : t;
}
