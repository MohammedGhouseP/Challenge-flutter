import 'dart:io';

import 'package:path/path.dart' as p;

/// Defensive input sanitization. Every repository method that writes
/// user-supplied text to Supabase should pipe the value through one
/// of these helpers first. Validation (return-bool) variants are
/// available alongside cleaning (return-string) variants.
class InputSanitizer {
  InputSanitizer._();

  // ------------------------------------------------------------------
  // Regexes
  // ------------------------------------------------------------------

  static final RegExp _htmlTag    = RegExp(r'<[^>]*>');
  static final RegExp _nullByte   = RegExp(r'\x00');
  static final RegExp _scriptUrl  = RegExp(
    r'javascript:|data:text/html|vbscript:',
    caseSensitive: false,
  );
  static final RegExp _onHandler  = RegExp(
    r'on\w+\s*=',
    caseSensitive: false,
  );
  static final RegExp _email      = RegExp(
    // Pragmatic RFC-5322-ish — same shape as common backend regexes.
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+"
    r'@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
    r'(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$',
  );

  // ------------------------------------------------------------------
  // Generic text
  // ------------------------------------------------------------------

  /// Trim, strip null bytes + HTML tags + obvious script-injection
  /// patterns, and enforce [maxLength]. Returns an empty string when
  /// the input becomes empty.
  static String sanitizeText(String input, {int maxLength = 1000}) {
    var v = input.replaceAll(_nullByte, '');
    v = v.replaceAll(_htmlTag, '');
    v = v.replaceAll(_scriptUrl, '');
    v = v.replaceAll(_onHandler, '');
    v = v.trim();
    if (v.length > maxLength) v = v.substring(0, maxLength);
    return v;
  }

  // ------------------------------------------------------------------
  // Usernames
  // ------------------------------------------------------------------

  /// Force a username to the canonical lower-snake form:
  /// `^[a-z0-9](?:[a-z0-9._]{1,28}[a-z0-9])$` with no `..` / `__` runs.
  /// Returns an empty string if the cleaned value would be invalid; the
  /// caller should treat empty as "ask the user to fix it".
  static String sanitizeUsername(String input) {
    var v = input.trim().toLowerCase();
    v = v.replaceAll(_nullByte, '');
    v = v.replaceAll(RegExp(r'[^a-z0-9._]'), '');
    // Collapse runs of dot/underscore.
    v = v.replaceAll(RegExp(r'\.{2,}'), '.');
    v = v.replaceAll(RegExp(r'_{2,}'), '_');
    // No leading / trailing dot or underscore.
    v = v.replaceAll(RegExp(r'^[._]+|[._]+$'), '');
    if (v.length < 3 || v.length > 30) return '';
    return v;
  }

  // ------------------------------------------------------------------
  // Challenge keywords
  // ------------------------------------------------------------------

  /// `#PartyTime  Now` → `partytime_now`. Returns empty when invalid.
  static String sanitizeChallengeKeyword(String input) {
    var v = input.trim();
    if (v.startsWith('#')) v = v.substring(1);
    v = v.toLowerCase();
    v = v.replaceAll(_nullByte, '');
    v = v.replaceAll(RegExp(r'\s+'), '_');
    v = v.replaceAll(RegExp(r'[^a-z0-9_]'), '');
    v = v.replaceAll(RegExp(r'_{2,}'), '_');
    v = v.replaceAll(RegExp(r'^_+|_+$'), '');
    if (v.length < 3 || v.length > 30) return '';
    return v;
  }

  // ------------------------------------------------------------------
  // Captions
  // ------------------------------------------------------------------

  /// Captions allow emoji / unicode but never script-injection vectors.
  /// Max length is 2200 chars (Instagram's limit, a sensible upper
  /// bound).
  static String sanitizeCaption(String input) {
    var v = input.replaceAll(_nullByte, '');
    v = v.replaceAll(_htmlTag, '');
    v = v.replaceAll(_scriptUrl, '');
    v = v.replaceAll(_onHandler, '');
    v = v.trim();
    const max = 2200;
    if (v.length > max) v = v.substring(0, max);
    return v;
  }

  // ------------------------------------------------------------------
  // Email
  // ------------------------------------------------------------------

  static bool validateEmail(String email) {
    final v = email.trim();
    if (v.isEmpty || v.length > 254) return false;
    return _email.hasMatch(v);
  }

  // ------------------------------------------------------------------
  // Files
  // ------------------------------------------------------------------

  static bool validateFileSize(File file, {int maxMB = 50}) {
    try {
      return file.lengthSync() <= maxMB * 1024 * 1024;
    } on FileSystemException {
      return false;
    }
  }

  /// Returns true when [path]'s extension (case-insensitive, leading
  /// dot stripped) is in [allowed]. Always returns false for an empty
  /// or missing extension.
  static bool validateFileType(String path, List<String> allowed) {
    final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
    if (ext.isEmpty) return false;
    return allowed.map((e) => e.toLowerCase()).contains(ext);
  }

  /// Allowed media extensions for image + short-form video uploads.
  static const List<String> allowedMediaExts = [
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif', 'bmp',
    'mp4', 'mov', 'm4v', 'webm',
  ];

  /// Allowed MIME prefixes for media uploads (used in tandem with
  /// extension checks to defeat extension-spoofing).
  static const List<String> allowedMediaMimePrefixes = [
    'image/',
    'video/',
  ];

  // ------------------------------------------------------------------
  // URLs
  // ------------------------------------------------------------------

  /// Returns true when [url] points to one of the trusted Supabase
  /// storage/auth hosts. The check is conservative — it requires
  /// https, a non-empty host, and either a *.supabase.co or
  /// *.supabase.in suffix.
  static bool isTrustedMediaUrl(String url) {
    if (url.isEmpty) return false;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    return host == 'supabase.co' ||
        host.endsWith('.supabase.co') ||
        host == 'supabase.in' ||
        host.endsWith('.supabase.in');
  }
}
