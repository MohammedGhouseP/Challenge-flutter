import '../constants/app_constants.dart';

/// Possible strengths returned by [Validators.passwordStrength].
enum PasswordStrength { weak, fair, strong, veryStrong }

class Validators {
  Validators._();

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  static final RegExp _usernameRegex = RegExp(r'^[a-zA-Z0-9_\.]+$');
  static final RegExp _hasUpper   = RegExp(r'[A-Z]');
  static final RegExp _hasLower   = RegExp(r'[a-z]');
  static final RegExp _hasDigit   = RegExp(r'[0-9]');
  static final RegExp _hasSpecial = RegExp(r'''[!@#\$%^&*(),.?":{}|<>_\-+=/\\\[\]~`;']''');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Email is required';
    if (!_emailRegex.hasMatch(v)) return 'Enter a valid email';
    return null;
  }

  /// Enforces the password policy:
  ///   - 8+ chars
  ///   - at least one uppercase letter
  ///   - at least one digit
  ///   - at least one special character
  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Password is required';
    if (v.length < AppConstants.passwordMinLength) {
      return 'Password must be at least ${AppConstants.passwordMinLength} characters';
    }
    if (!_hasUpper.hasMatch(v)) {
      return 'Add at least one uppercase letter';
    }
    if (!_hasDigit.hasMatch(v)) {
      return 'Add at least one number';
    }
    if (!_hasSpecial.hasMatch(v)) {
      return 'Add at least one special character';
    }
    return null;
  }

  /// Rough strength meter used by the signup screen's indicator. Each
  /// satisfied bucket (length >= 8, length >= 12, upper, lower, digit,
  /// special) contributes to the score.
  static PasswordStrength passwordStrength(String value) {
    if (value.isEmpty) return PasswordStrength.weak;
    var score = 0;
    if (value.length >= 8)  score++;
    if (value.length >= 12) score++;
    if (_hasUpper.hasMatch(value))   score++;
    if (_hasLower.hasMatch(value))   score++;
    if (_hasDigit.hasMatch(value))   score++;
    if (_hasSpecial.hasMatch(value)) score++;

    if (score <= 2) return PasswordStrength.weak;
    if (score <= 3) return PasswordStrength.fair;
    if (score <= 4) return PasswordStrength.strong;
    return PasswordStrength.veryStrong;
  }

  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != original) return 'Passwords do not match';
    return null;
  }

  static String? username(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Username is required';
    if (v.length < AppConstants.usernameMinLength) {
      return 'Min ${AppConstants.usernameMinLength} characters';
    }
    if (v.length > AppConstants.usernameMaxLength) {
      return 'Max ${AppConstants.usernameMaxLength} characters';
    }
    if (!_usernameRegex.hasMatch(v)) {
      return 'Letters, numbers, "_" and "." only';
    }
    return null;
  }

  static String? notEmpty(String? value, {String field = 'Field'}) {
    if (value == null || value.trim().isEmpty) return '$field is required';
    return null;
  }
}
