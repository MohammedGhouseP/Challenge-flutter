import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import '../supabase/supabase_client.dart';
import 'app_logger.dart';

/// Sits at the root of the widget tree and reacts to:
///   - app resume:  validates that the Supabase session is still alive.
///   - auth events: handles `signedOut` / `tokenRefreshed` failures by
///     kicking the user to /login.
///
/// Wire it in just below MaterialApp.router; it has no UI of its own.
class AppLifecycleObserver extends ConsumerStatefulWidget {
  final Widget child;
  const AppLifecycleObserver({super.key, required this.child});

  @override
  ConsumerState<AppLifecycleObserver> createState() =>
      _AppLifecycleObserverState();
}

class _AppLifecycleObserverState extends ConsumerState<AppLifecycleObserver>
    with WidgetsBindingObserver {
  GoRouter? _router;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscribeAuth();
  }

  void _subscribeAuth() {
    SupabaseService.auth.onAuthStateChange.listen((event) {
      switch (event.event) {
        case AuthChangeEvent.signedOut:
          _bounceToLogin();
          break;
        case AuthChangeEvent.tokenRefreshed:
          // Healthy refresh — nothing to do.
          break;
        default:
          break;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Capture the router off the first build so we can navigate even
    // when the lifecycle callback fires outside a build context.
    _router ??= GoRouter.maybeOf(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verifySession();
    }
  }

  Future<void> _verifySession() async {
    final session = SupabaseService.auth.currentSession;
    if (session == null) return; // public route, nothing to verify

    if (session.isExpired) {
      try {
        await SupabaseService.auth.refreshSession();
      } catch (e) {
        AppLogger.debug('Session refresh failed on resume: $e');
        await SupabaseService.auth.signOut();
        _bounceToLogin();
      }
    }
  }

  void _bounceToLogin() {
    final router = _router;
    if (router == null) return;
    final loc = router.routerDelegate.currentConfiguration.uri.toString();
    if (loc == '/login' || loc == '/onboarding' || loc == '/signup') return;
    router.go('/login');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
