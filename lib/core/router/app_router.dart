import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/pluno_api.dart' show FollowListKind;

import '../../features/ai_chat/presentation/ai_chat_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/create_post/presentation/create_post_screen.dart';
import '../../features/create_post/presentation/edit_post_screen.dart';
import '../config/feature_flags.dart';
import '../../features/create_puntok/presentation/create_puntok_screen.dart';
import '../../features/create_trip/presentation/create_trip_screen.dart';
import '../../features/create_trip/presentation/edit_trip_brief_screen.dart';
import '../../features/create_trip/presentation/edit_trip_screen.dart';
import '../../features/follow/presentation/follow_list_screen.dart';
import '../../features/follow/presentation/user_profile_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/launch/presentation/launch_screen.dart';
import '../../features/trip_style/presentation/trip_style_screen.dart';
import '../../features/location_access/presentation/location_access_screen.dart';
import '../../features/location_access/presentation/location_picker_screen.dart';
import '../../features/location_access/presentation/providers/location_providers.dart';
import '../../features/my_trips/presentation/my_trips_screen.dart';
import '../../features/paigun/presentation/paigun_filter_screen.dart';
import '../../features/paigun/presentation/paigun_screen.dart';
import '../../features/profile/presentation/account_screen.dart';
import '../../features/profile/presentation/album_detail_screen.dart';
import '../../features/profile/presentation/delete_account_screen.dart';
import '../../features/safety/presentation/blocked_users_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/puntok/presentation/puntok_screen.dart';
import '../../features/puntok/presentation/puntok_viewer_screen.dart';
import '../../features/remix_trip/presentation/post_done_screen.dart';
import '../../features/remix_trip/presentation/remix_trip_screen.dart';
import '../../features/saved_trips/presentation/saved_trips_screen.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/trip_detail/presentation/post_share_settings_screen.dart';
import '../../features/trip_detail/presentation/trip_detail_screen.dart';

enum AppRoute {
  launch,
  tripStyle,
  home,
  aiChat,
  login,
  discover,
  paigun,
  paigunFilter,
  search,
  tripDetail,
  createTrip,
  createPost,
  editTrip,
  editTripBrief,
  shareSettings,
  editPost,
  myTrips,
  savedTrips,
  remixTrip,
  postDone,
  puntok,
  puntokViewer,
  createPuntok,
  profile,
  profileAccount,
  profileEdit,
  profileDelete,
  blockedUsers,
  albumDetail,
  locationAccess,
  locationPicker,
  userProfile,
  userFollows,
}

/// Holds a location-led screen behind the Location Access page until the
/// traveller has answered it.
///
/// Returns null — carry on — the moment there is any answer at all, including
/// "ไว้ทีหลังนะ": a refusal is a decision, and re-asking on the next tap would
/// make the board unreachable.
///
/// The answer lives in memory, so the page comes back once per run of the app.
/// Once a real location plugin lands this should ask it for the OS's actual
/// status instead, which survives restarts and is the real source of truth —
/// see [LocationService].
String? _locationGate(BuildContext context, GoRouterState state) {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(locationPermissionProvider) != null) return null;

  // Carry where they were heading, so answering puts them back on their way
  // instead of somewhere the app chose for them.
  return '/location?from=${Uri.encodeComponent(state.location)}';
}

/// Every route swaps instantly — no slide or fade. The bottom tabs are peers,
/// so a push animation would imply a hierarchy the app does not have.
Page<void> _instantPage(GoRouterState state, Widget child) =>
    NoTransitionPage<void>(key: state.pageKey, child: child);

final appRouter = GoRouter(
  // Every run opens on the launch screen, which decides between Login,
  // Location Access and Home once the session is back.
  initialLocation: '/start',
  routes: [
    GoRoute(
      path: '/start',
      name: AppRoute.launch.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const LaunchScreen()),
    ),
    GoRoute(
      path: '/',
      name: AppRoute.home.name,
      pageBuilder: (context, state) => _instantPage(state, const HomeScreen()),
    ),
    GoRoute(
      path: '/discover',
      name: AppRoute.discover.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        const HomeScreen(activeRoute: AppRoute.discover),
      ),
    ),
    GoRoute(
      path: '/paigun',
      name: AppRoute.paigun.name,
      // The whole board is ordered by where the traveller is standing, so the
      // ask comes before it rather than after.
      redirect: _locationGate,
      pageBuilder: (context, state) =>
          _instantPage(state, const PaigunScreen()),
    ),
    GoRoute(
      path: '/paigun/filter',
      name: AppRoute.paigunFilter.name,
      // Not gated: the wizard asks about dates, heads, budget and style, none
      // of which need to know where the traveller is standing.
      pageBuilder: (context, state) =>
          _instantPage(state, const PaigunFilterScreen()),
    ),
    GoRoute(
      path: '/search',
      name: AppRoute.search.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        SearchScreen(initialQuery: state.queryParams['q']),
      ),
    ),
    // Declared before `/trips/:tripId` so the literal wins: go_router matches
    // in declaration order, and below the pattern this would open a trip whose
    // id is "mine".
    GoRoute(
      path: '/trips/mine',
      name: AppRoute.myTrips.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const MyTripsScreen()),
    ),
    GoRoute(
      path: '/trips/:tripId',
      name: AppRoute.tripDetail.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        TripDetailScreen(tripId: state.params['tripId']!),
      ),
    ),
    GoRoute(
      path: '/trips/:tripId/edit',
      name: AppRoute.editTrip.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        EditTripScreen(tripId: state.params['tripId']!),
      ),
    ),
    GoRoute(
      path: '/trips/:tripId/edit/brief',
      name: AppRoute.editTripBrief.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        EditTripBriefScreen(tripId: state.params['tripId']!),
      ),
    ),
    GoRoute(
      path: '/trips/:tripId/share',
      name: AppRoute.shareSettings.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        PostShareSettingsScreen(tripId: state.params['tripId']!),
      ),
    ),
    GoRoute(
      path: '/trips/:tripId/edit-post',
      name: AppRoute.editPost.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        EditPostScreen(tripId: state.params['tripId']!),
      ),
    ),
    GoRoute(
      path: '/trips/:tripId/remix',
      name: AppRoute.remixTrip.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        RemixTripScreen(tripId: state.params['tripId']!),
      ),
    ),
    GoRoute(
      path: '/trips/:tripId/remix/done',
      name: AppRoute.postDone.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        PostDoneScreen(
          tripId: state.params['tripId']!,
          reason: state.queryParams['reason'] == 'remix'
              ? PostDoneReason.remix
              : PostDoneReason.published,
        ),
      ),
    ),
    GoRoute(
      path: '/create',
      name: AppRoute.createTrip.name,
      pageBuilder: (context, state) {
        final args = state.extra;
        return _instantPage(
          state,
          args is CreateTripRouteArgs
              ? CreateTripScreen(
                  initialDestination: args.destination,
                  initialDestinationPlace: args.destinationPlace,
                )
              : const CreateTripScreen(),
        );
      },
    ),
    GoRoute(
      path: '/posts/create',
      name: AppRoute.createPost.name,
      pageBuilder: (context, state) {
        final args = state.extra;
        return _instantPage(
          state,
          CreatePostScreen(
            initialAiImport: args is CreatePostRouteArgs ? args.aiImport : null,
            initialManualImport:
                args is CreatePostRouteArgs ? args.manualImport : null,
          ),
        );
      },
    ),
    GoRoute(
      path: '/saved',
      name: AppRoute.savedTrips.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const SavedTripsScreen()),
    ),
    GoRoute(
      path: '/puntok',
      redirect: _puntokGate,
      name: AppRoute.puntok.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const PuntokScreen()),
    ),
    // Opened from a wall of clips with its rows as `extra`, so the viewer can
    // keep swiping through them. Without it there is nothing to show.
    GoRoute(
      path: '/puntok/view',
      redirect: _puntokGate,
      name: AppRoute.puntokViewer.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        PuntokViewerScreen(
          args: state.extra is PuntokViewerArgs
              ? state.extra! as PuntokViewerArgs
              : null,
        ),
      ),
    ),
    GoRoute(
      path: '/puntok/create',
      redirect: _puntokGate,
      name: AppRoute.createPuntok.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const CreatePuntokScreen()),
    ),
    GoRoute(
      path: '/location',
      name: AppRoute.locationAccess.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        LocationAccessScreen(from: state.queryParams['from']),
      ),
    ),
    GoRoute(
      path: '/location/pick',
      name: AppRoute.locationPicker.name,
      // Reachable on its own, from the ไปกัน header — so it needs the same
      // gate. Arriving from the Location Access page passes it, because that
      // page records the answer before it navigates.
      redirect: _locationGate,
      pageBuilder: (context, state) => _instantPage(
        state,
        LocationPickerScreen(then: state.queryParams['then']),
      ),
    ),
    GoRoute(
      path: '/ai-chat',
      name: AppRoute.aiChat.name,
      // Pushed from Home rather than swapped, so backing out of the
      // conversation lands on the feed the traveller left.
      pageBuilder: (context, state) =>
          _instantPage(state, const AiChatScreen()),
    ),
    GoRoute(
      path: '/trip-style',
      name: AppRoute.tripStyle.name,
      // Not gated on location: the question is about what the traveller
      // likes, not where they are, and it is asked after Location Access has
      // already had its answer either way.
      pageBuilder: (context, state) => _instantPage(
        state,
        TripStyleScreen(then: state.queryParams['then']),
      ),
    ),
    GoRoute(
      path: '/login',
      name: AppRoute.login.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        LoginScreen(then: state.queryParams['then']),
      ),
    ),
    // Declared before '/profile' is irrelevant here (distinct literals), but
    // kept next to it so the pair stays obvious.
    GoRoute(
      path: '/albums/:albumId',
      name: AppRoute.albumDetail.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        AlbumDetailScreen(albumId: state.params['albumId']!),
      ),
    ),
    GoRoute(
      path: '/profile/delete',
      name: AppRoute.profileDelete.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const DeleteAccountScreen()),
    ),
    GoRoute(
      path: '/profile/edit',
      name: AppRoute.profileEdit.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const EditProfileScreen()),
    ),
    GoRoute(
      path: '/profile/blocked',
      name: AppRoute.blockedUsers.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const BlockedUsersScreen()),
    ),
    GoRoute(
      path: '/profile/account',
      name: AppRoute.profileAccount.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const AccountScreen()),
    ),
    GoRoute(
      path: '/users/:userId',
      name: AppRoute.userProfile.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        UserProfileScreen(userId: state.params['userId']!),
      ),
    ),
    // ?tab=followers|following picks the tab it opens on.
    GoRoute(
      path: '/users/:userId/follows',
      name: AppRoute.userFollows.name,
      pageBuilder: (context, state) => _instantPage(
        state,
        FollowListScreen(
          userId: state.params['userId']!,
          initial: state.queryParams['tab'] == FollowListKind.following.path
              ? FollowListKind.following
              : FollowListKind.followers,
        ),
      ),
    ),
    GoRoute(
      path: '/profile',
      name: AppRoute.profile.name,
      pageBuilder: (context, state) =>
          _instantPage(state, const ProfileScreen()),
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('Route not found')),
    body: Center(child: Text(state.error.toString())),
  ),
);

/// Every Puntok route sends the traveller home while the feature is off — a
/// deep link or a stale `goNamed` lands somewhere real instead of a hidden page.
String? _puntokGate(BuildContext context, GoRouterState state) =>
    kPuntokEnabled ? null : '/';
