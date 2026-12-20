/// Shared form validators for Indian phone numbers, pincodes, and required text.
library;

final RegExp _indianMobile = RegExp(r'^[6-9][0-9]{9}$');
final RegExp _indianPincode = RegExp(r'^[1-9][0-9]{5}$');

/// Returns the 10-digit Indian mobile number, or null when it is not valid.
///
/// Accepts spaces, hyphens, a leading `+91`, `91`, or `0`.
String? normalizeIndianPhone(String? value) {
  if (value == null) return null;
  var digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  } else if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  return _indianMobile.hasMatch(digits) ? digits : null;
}

String? validateIndianPhone(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Enter your mobile number';
  }
  if (normalizeIndianPhone(value) == null) {
    return 'Enter a valid 10-digit Indian mobile number';
  }
  return null;
}

String? validatePincode(String? value) {
  final pincode = value?.trim() ?? '';
  if (pincode.isEmpty) {
    return 'Enter your 6-digit pincode';
  }
  if (!_indianPincode.hasMatch(pincode)) {
    return 'Enter a valid 6-digit pincode';
  }
  return null;
}

String? validateRequired(String? value, {String field = 'This field'}) {
  if (value == null || value.trim().isEmpty) {
    return '$field is required';
  }
  return null;
}

final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email';
  if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address';
  return null;
}

String? validatePassword(String? value) {
  if (value == null || value.isEmpty) return 'Enter a password';
  if (value.length < 8) return 'Use at least 8 characters';
  return null;
}
