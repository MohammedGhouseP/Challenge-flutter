import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase/supabase_client.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/screens/onboarding_screen.dart';
import '../features/auth/presentation/screens/signup_screen.dart';
import '../features/auth/presentation/screens/splash_screen.dart';
import '../features/chat/presentation/screens/chat_list_screen.dart';
import '../features/chat/presentation/screens/chat_screen.dart';
import '../features/chat/presentation/screens/group_info_screen.dart';
import '../features/create/create_screen.dart';
import '../features/create/presentation/screens/post_creation_screen.dart';
import '../features/create/presentation/widgets/create_type_sheet.dart';
import '../features/explore/presentation/screens/challenge_detail_screen.dart';
import '../features/explore/presentation/screens/explore_screen.dart';
import '../features/home/presentation/screens/home_screen.dart';
import '../features/profile/presentation/screens/edit_profile_screen.dart';
import '../features/profile/presentation/screens/followers_screen.dart';
import '../features/profile/presentation/screens/my_profile_screen.dart';
import '../features/profile/presentation/screens/notification_screen.dart';
import '../features/profile/presentation/screens/settings_screen.dart';
import '../features/profile/presentation/screens/user_profile_screen.dart';
import '../shared/models/chat_model.dart';
import '../shared/models/post_model.dart';
import 'main_shell.dart';

final _rootNavKey  = GlobalKey<NavigatorState>(debugLabel: 'root');
final _shellNavKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

final goRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootNavKey,
    initialLocation: '/',
    debugLogDiagnostics: false,
    refreshListenable: _SupabaseAuthRefresh(),
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isAuthed = SupabaseService.isAuthenticated;

      const publicRoutes = {'/', '/login', '/signup', '/onboarding'};
      final isPublic = publicRoutes.contains(loc);

      if (!isAuthed && !isPublic) return '/login';
      // If user is logged in and lands on login/signup, send them home.
      if (isAuthed && (loc == '/login' || loc == '/signup')) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (_, __) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, __) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        builder: (_, __) => const SignupScreen(),
      ),
      GoRoute(
        path: '/post-creation',
        builder: (_, state) {
          final args = state.extra;
          if (args is PostCreationArgs) {
            return PostCreationScreen.fromArgs(args);
          }
          final q = state.uri.queryParameters;
          final type = q['type'] == 'challenge'
              ? PostType.challenge
              : PostType.post;
          final keyword = q['keyword'];
          return PostCreationScreen(type: type, prefilledKeyword: keyword);
        },
      ),
      // Profile detail routes — order matters: specifics first so they
      // win over /profile/:userId.
      GoRoute(
        path: '/profile/edit',
        builder: (_, __) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/profile/settings',
        builder: (_, __) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/profile/:userId/followers',
        builder: (_, state) => FollowersFollowingScreen(
          userId: state.pathParameters['userId']!,
          initialTab: 0,
        ),
      ),
      GoRoute(
        path: '/profile/:userId/following',
        builder: (_, state) => FollowersFollowingScreen(
          userId: state.pathParameters['userId']!,
          initialTab: 1,
        ),
      ),
      GoRoute(
        path: '/profile/:userId',
        builder: (_, state) => UserProfileScreen(
          userId: state.pathParameters['userId']!,
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, __) => const NotificationScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            navigatorKey: _shellNavKey,
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, __) => const HomeScreen(),
                routes: [
                  GoRoute(
                    path: 'challenge/:keyword',
                    builder: (_, state) => ChallengeDetailScreen(
                      keyword: state.pathParameters['keyword'] ?? '',
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/explore',
              builder: (_, __) => const ExploreScreen(),
              routes: [
                GoRoute(
                  path: 'challenge/:keyword',
                  builder: (_, state) => ChallengeDetailScreen(
                    keyword: state.pathParameters['keyword'] ?? '',
                  ),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/create', builder: (_, __) => const CreateScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/chat',
              builder: (_, __) => const ChatListScreen(),
              routes: [
                GoRoute(
                  path: ':chatId',
                  builder: (_, state) {
                    final extra = state.extra;
                    final chat = extra is ChatModel ? extra : null;
                    return ChatScreen(
                      chatId: state.pathParameters['chatId']!,
                      initialChat: chat,
                    );
                  },
                  routes: [
                    GoRoute(
                      path: 'group-info',
                      builder: (_, state) {
                        final extra = state.extra;
                        final chat = extra is ChatModel ? extra : null;
                        return GroupInfoScreen(
                          chatId: state.pathParameters['chatId']!,
                          initialChat: chat,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/profile',
                builder: (_, __) => const MyProfileScreen()),
          ]),
        ],
      ),
    ],
    errorBuilder: (_, state) => Scaffold(
      body: Center(child: Text('Route not found: ${state.matchedLocation}')),
    ),
  );
});

/// Bridges Supabase auth changes into GoRouter so redirects re-evaluate
/// on login/logout without manually pushing routes.
class _SupabaseAuthRefresh extends ChangeNotifier {
  _SupabaseAuthRefresh() {
    _sub = SupabaseService.auth.onAuthStateChange.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
