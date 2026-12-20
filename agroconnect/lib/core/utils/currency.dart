import 'package:intl/intl.dart';

final NumberFormat _inrFormat = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// Formats an amount in Indian rupees, for example `₹1,25,000.00`.
///
/// Money values from the database are exact decimals. Never use this helper
/// for arithmetic; only format values that were calculated on the backend or
/// with exact decimal types.
String formatInr(num amount) => _inrFormat.format(amount);
