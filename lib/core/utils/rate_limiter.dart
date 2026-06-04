/// Lightweight, in-memory client-side rate limiter. Useful for damping
/// runaway taps (e.g. spam-tapping the like button) and protecting the
/// backend from accidental write storms. **Not** a security boundary —
/// server-side limits / RLS are still the authoritative check.
class RateLimiter {
  RateLimiter._();

  static final Map<String, List<DateTime>> _history = {};

  /// Returns true when the action is allowed under [maxCount] within
  /// the rolling [window]. Side effect: records the timestamp when it
  /// allows, prunes expired timestamps when called.
  static bool isAllowed(
    String action, {
    int maxCount = 5,
    Duration window = const Duration(seconds: 10),
  }) {
    final now = DateTime.now();
    final hist = _history.putIfAbsent(action, () => <DateTime>[]);
    hist.removeWhere((t) => now.difference(t) > window);
    if (hist.length >= maxCount) return false;
    hist.add(now);
    return true;
  }

  /// Visible-for-test helper: clears all recorded history so tests
  /// don't have to wait out a real wall-clock window.
  static void reset() => _history.clear();

  // ------------------------------------------------------------------
  // Canonical action labels — keep these centralized so call-sites
  // can't drift on spelling.
  // ------------------------------------------------------------------

  static const actionLikePost     = 'like_post';
  static const actionAddComment   = 'add_comment';
  static const actionSendMessage  = 'send_message';
  static const actionFollowUser   = 'follow_user';
  static const actionCreatePost   = 'create_post';
  static const actionSearch       = 'search';

  /// One-stop check matching the limits in the security spec.
  static bool check(String action) {
    switch (action) {
      case actionLikePost:
        return isAllowed(action,
            maxCount: 30, window: const Duration(minutes: 1));
      case actionAddComment:
        return isAllowed(action,
            maxCount: 10, window: const Duration(minutes: 1));
      case actionSendMessage:
        return isAllowed(action,
            maxCount: 30, window: const Duration(minutes: 1));
      case actionFollowUser:
        return isAllowed(action,
            maxCount: 20, window: const Duration(minutes: 1));
      case actionCreatePost:
        return isAllowed(action,
            maxCount: 5, window: const Duration(minutes: 1));
      case actionSearch:
        return isAllowed(action,
            maxCount: 20, window: const Duration(minutes: 1));
      default:
        return isAllowed(action);
    }
  }
}

/// Thrown by repository write methods when [RateLimiter] denies the
/// action. Repositories prefer this over returning false so the UI
/// has a single error type to catch and show the snackbar from.
class RateLimitException implements Exception {
  final String message;
  const RateLimitException(
      [this.message = 'Slow down! Try again in a moment.']);
  @override
  String toString() => message;
}
