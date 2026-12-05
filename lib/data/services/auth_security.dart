import 'dart:convert';
import 'dart:math';

/// Pure-Dart credential hashing, validation, and contact-identifier
/// normalization helpers for WeCare local + Supabase authentication.
class AuthSecurity {
  const AuthSecurity._();

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _tenDigitPattern = RegExp(r'^\d{10}$');
  static final RegExp _fourDigitPinPattern = RegExp(r'^\d{4}$');

  /// Extracts normalized 10-digit Indian mobile number when possible.
  static String normalizePhoneDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      return digits.substring(1);
    }
    return digits;
  }

  /// Formats a valid 10-digit Indian mobile number as `+91 XXXXXXXXXX`.
  static String formatIndianPhone(String raw) {
    final digits = normalizePhoneDigits(raw);
    if (_tenDigitPattern.hasMatch(digits)) {
      return '+91 $digits';
    }
    return raw.trim();
  }

  static bool isValidPhone(String raw) {
    return _tenDigitPattern.hasMatch(normalizePhoneDigits(raw));
  }

  static bool isValidEmail(String raw) {
    return _emailPattern.hasMatch(raw.trim());
  }

  static bool isValidEmailOrPhone(String raw) {
    return isValidEmail(raw) || isValidPhone(raw);
  }

  static String? validatePassword(String password) {
    if (password.isEmpty) {
      return 'Please enter a password.';
    }
    if (password.length < 6) {
      return 'Password must be at least 6 characters long.';
    }
    return null;
  }

  static String? validatePin(String pin) {
    if (!_fourDigitPinPattern.hasMatch(pin.trim())) {
      return 'PIN must be exactly 4 digits (for example, 1234).';
    }
    return null;
  }

  /// Normalizes either an email address or phone number for canonical lookup.
  static String normalizeIdentifier(String raw) {
    final trimmed = raw.trim();
    if (trimmed.contains('@')) {
      return trimmed.toLowerCase();
    }
    if (isValidPhone(trimmed)) {
      return '+91 ${normalizePhoneDigits(trimmed)}';
    }
    return trimmed.toLowerCase();
  }

  /// Compares two email/phone identifiers regardless of `+91` or spacing.
  static bool identifiersMatch(String a, String b) {
    final normA = normalizeIdentifier(a);
    final normB = normalizeIdentifier(b);
    return normA.isNotEmpty && normA == normB;
  }

  /// Generates a 16-char hexadecimal salt using cryptographically secure RNG.
  static String generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(8, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Generates a 4-digit OTP between 1000 and 9999.
  static String generateOtpCode() {
    final rng = Random.secure();
    return (1000 + rng.nextInt(9000)).toString();
  }

  /// Produces a salted 256-bit iterative digest formatted as `v1:<salt>:<hex>`.
  static String hashSecret(String secret, {String? salt}) {
    final resolvedSalt = salt ?? generateSalt();
    final input = utf8.encode('wecare::$resolvedSalt::$secret');

    // Four 64-bit mixing lanes updated across multiple rounds.
    final lanes = List<int>.generate(8, (i) => (i + 1) * 0x243F6A88);
    const mask32 = 0xFFFFFFFF;

    for (var round = 0; round < 64; round++) {
      for (var i = 0; i < input.length; i++) {
        final idx = (i + round) & 7;
        final prev = lanes[(idx + 7) & 7];
        final cur = lanes[idx];
        final mixed = (cur ^ ((input[i] + round * 31) & 0xFF)) * 0x9E3779B1;
        lanes[idx] = ((mixed ^ (prev >> 5) ^ (prev << 7)) & mask32);
      }
      for (var j = 0; j < 8; j++) {
        final next = lanes[(j + 1) & 7];
        lanes[j] = ((lanes[j] + next + 0x7F4A7C15) ^ (lanes[j] >> 11)) & mask32;
      }
    }

    final hex = lanes.map((v) => v.toRadixString(16).padLeft(8, '0')).join();
    return 'v1:$resolvedSalt:$hex';
  }

  /// Verifies a plaintext secret against a stored `v1:<salt>:<hex>` hash.
  static bool verifySecret(String secret, String? storedHash) {
    if (storedHash == null || storedHash.isEmpty) {
      return false;
    }
    final parts = storedHash.split(':');
    if (parts.length != 3 || parts[0] != 'v1') {
      return false;
    }
    final expected = hashSecret(secret, salt: parts[1]);
    if (expected.length != storedHash.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected.codeUnitAt(i) ^ storedHash.codeUnitAt(i);
    }
    return diff == 0;
  }
}
