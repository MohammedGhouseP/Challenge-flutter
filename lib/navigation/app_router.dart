import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase/supabase_client.dart';
import '../features/admin/presentation/screens/admin_shell.dart';
import '../features/admin/presentation/screens/report_detail_screen.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/screens/onboarding_screen.dart';
import '../features/auth/presentation/screens/reset_password_screen.dart';
import '../features/auth/presentation/screens/signup_screen.dart';
import '../features/auth/presentation/screens/splash_screen.dart';
import '../features/chat/presentation/screens/chat_list_screen.dart';
import '../features/chat/presentation/screens/chat_screen.dart';
import '../features/chat/presentation/screens/group_info_screen.dart';
import '../features/challenges/screens/challenge_calls_screen.dart';
import '../features/challenges/screens/challenge_detail_screen.dart';
import '../features/challenges/screens/create_challenge_screen.dart';
import '../features/challenges/screens/submit_proof_screen.dart';
import '../features/challenges/screens/vote_screen.dart';
import '../features/create/create_screen.dart';
import '../features/create/presentation/screens/post_creation_screen.dart';
import '../features/create/presentation/widgets/create_type_sheet.dart';
import '../features/explore/presentation/screens/challenge_detail_screen.dart';
import '../features/explore/presentation/screens/explore_screen.dart';
import '../features/home/presentation/screens/edit_post_screen.dart';
import '../features/home/presentation/screens/home_screen.dart';
import '../features/profile/presentation/screens/edit_profile_screen.dart';
import '../features/profile/presentation/screens/blocked_users_screen.dart';
import '../features/profile/presentation/screens/email_change_screen.dart';
import '../features/profile/presentation/screens/followers_screen.dart';
import '../features/profile/presentation/screens/insights_screen.dart';
import '../features/profile/presentation/screens/my_profile_screen.dart';
import '../features/profile/presentation/screens/notification_screen.dart';
import '../features/profile/presentation/screens/notification_settings_screen.dart';
import '../features/profile/presentation/screens/settings_screen.dart';
import '../features/profile/presentation/screens/user_profile_screen.dart';
import '../features/stories/data/story_models.dart';
import '../features/stories/screens/create_story_screen.dart';
import '../features/stories/screens/story_viewer_screen.dart';
import '../shared/models/chat_model.dart';
import '../shared/models/post_model.dart';
import 'main_shell.dart';

final _rootNavKey = GlobalKey<NavigatorState>(debugLabel: 'root');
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
      final inRecovery = _SupabaseAuthRefresh.inRecovery;

      const publicRoutes = {
        '/',
        '/login',
        '/signup',
        '/reset-password',
      };
      final isPublic = publicRoutes.contains(loc);

      // While in recovery, force the user to the reset screen even if
      // Supabase has briefly authenticated them via the recovery token.
      if (inRecovery && loc != '/reset-password') return '/reset-password';

      if (!isAuthed && !isPublic) return '/login';
      // If user is logged in and lands on login/signup, send them through
      // splash so the database-backed onboarding/admin landing check runs.
      if (isAuthed && (loc == '/login' || loc == '/signup')) return '/';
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
        path: '/reset-password',
        builder: (_, __) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/post-creation',
        builder: (_, state) {
          final args = state.extra;
          if (args is PostCreationArgs) {
            return PostCreationScreen.fromArgs(args);
          }
          final q = state.uri.queryParameters;
          final type =
              q['type'] == 'challenge' ? PostType.challenge : PostType.post;
          final keyword = q['keyword'];
          return PostCreationScreen(type: type, prefilledKeyword: keyword);
        },
      ),
      GoRoute(
        path: '/posts/:postId/edit',
        builder: (_, state) {
          final post = state.extra;
          if (post is PostModel) return EditPostScreen(post: post);
          return const Scaffold(
            body: Center(child: Text('Post not available for editing.')),
          );
        },
      ),
      GoRoute(
        path: '/stories',
        builder: (_, state) {
          final args = state.extra;
          if (args is StoryViewerArgs && args.groups.isNotEmpty) {
            return StoryViewerScreen(args: args);
          }
          return const Scaffold(
            body: Center(child: Text('Stories are not available.')),
          );
        },
      ),
      GoRoute(
        path: '/stories/create',
        builder: (_, __) => const CreateStoryScreen(),
      ),
      GoRoute(
        path: '/challenges/create',
        builder: (_, __) => const CreateChallengeScreen(),
      ),
      GoRoute(
        path: '/challenges/:challengeId',
        builder: (_, state) => StructuredChallengeDetailScreen(
          challengeId: state.pathParameters['challengeId']!,
        ),
        routes: [
          GoRoute(
            path: 'submit',
            builder: (_, state) => SubmitProofScreen(
              challengeId: state.pathParameters['challengeId']!,
            ),
          ),
          GoRoute(
            path: 'vote',
            builder: (_, state) => VoteScreen(
              challengeId: state.pathParameters['challengeId']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/challenge-calls',
        builder: (_, __) => const ChallengeCallsScreen(),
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
        path: '/profile/change-email',
        builder: (_, __) => const EmailChangeScreen(),
      ),
      GoRoute(
        path: '/profile/notification-settings',
        builder: (_, __) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: '/profile/blocked',
        builder: (_, __) => const BlockedUsersScreen(),
      ),
      GoRoute(
        path: '/profile/insights',
        builder: (_, __) => const InsightsScreen(),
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
      GoRoute(
        path: '/admin',
        builder: (_, __) => const AdminShell(),
        routes: [
          GoRoute(
            path: 'reports/:reportId',
            builder: (_, state) => AdminAccessGate(
              child: ReportDetailScreen(
                reportId: state.pathParameters['reportId']!,
              ),
            ),
          ),
        ],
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
                path: '/profile', builder: (_, __) => const MyProfileScreen()),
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
/// on login/logout without manually pushing routes. Also tracks whether
/// we are currently in a `passwordRecovery` flow so the redirect can
/// force the user to /reset-password even though Supabase considers
/// them authenticated via the recovery token.
class _SupabaseAuthRefresh extends ChangeNotifier {
  _SupabaseAuthRefresh() {
    _sub = SupabaseService.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _inRecovery = true;
      } else if (state.event == AuthChangeEvent.userUpdated ||
          state.event == AuthChangeEvent.signedOut) {
        // updateUser succeeds → recovery flow done. signOut also resets.
        _inRecovery = false;
      }
      notifyListeners();
    });
  }

  late final StreamSubscription<AuthState> _sub;

  static bool _inRecovery = false;
  static bool get inRecovery => _inRecovery;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
