import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pluno/core/config/feature_flags.dart';
import 'package:pluno/shared/models/feed_rows.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/core/router/app_router.dart';
import 'package:pluno/features/auth/domain/auth_session.dart';
import 'package:pluno/features/home/presentation/widgets/pun_guide_card.dart';
import 'package:pluno/features/my_trips/presentation/delete_trip.dart';
import 'package:pluno/features/profile/presentation/profile_screen.dart';
import 'package:pluno/features/profile/presentation/providers/profile_providers.dart';
import 'package:pluno/features/profile/presentation/widgets/profile_albums_view.dart';
import 'package:pluno/features/profile/presentation/widgets/profile_hero.dart';
import 'package:pluno/features/profile/presentation/widgets/profile_tab_bar.dart';
import 'package:pluno/features/profile/presentation/widgets/profile_top_bar.dart';
import 'package:pluno/features/puntok/presentation/puntok_viewer_screen.dart';
import 'package:pluno/features/puntok/presentation/widgets/puntok_card.dart';
import 'package:pluno/shared/widgets/app_bottom_nav.dart';
import 'package:pluno/shared/widgets/moderation_notice.dart';

import 'support/home_feed_fixtures.dart';

final _mine = <TripListItem>[
  feedTrip(id: 'plan-1', title: 'เที่ยวดานัง 4 วัน'),
  feedTrip(id: 'post-1', title: 'รวมคาเฟ่ลับย่านพระนคร', type: 'content'),
  // The live server still sends a clip as type "content" with a video cover,
  // which is exactly the row the two tabs must not both claim.
  feedTrip(
    id: 'clip-1',
    title: 'คลิปเยาวราช',
    destination: 'เยาวราช, กรุงเทพฯ',
    type: 'content',
    coverUrl: 'https://cdn.test/videos/clip-1.mov',
    coverMediaType: 'video',
  ),
];

final _albums = <TripListItem>[
  feedTrip(id: 'album-1', title: 'มุมถ่ายรูปย่านเมืองเก่า', type: 'content'),
  feedTrip(id: 'album-2', title: 'ของอร่อยเยาวราช', type: 'content'),
];

/// The four header figures as `GET /users/me-1` answers them.
const _me = PublicUserProfile(
  id: 'me-1',
  username: 'me',
  followerCount: 1200,
  followingCount: 42,
  remixCount: 48300,
  likeCount: 7600,
  isFollowing: false,
  followsYou: false,
  isMe: true,
);

final _saved = <TripListItem>[
  feedTrip(id: 'saved-1', title: 'ทริปที่บุ๊กมาร์กไว้', isSaved: true),
];

/// Enough rows that the wall is taller than the viewport — the sticky-bar
/// cases need something to scroll past.
List<TripListItem> _tallWall() => <TripListItem>[
      for (var i = 0; i < 10; i++) feedTrip(id: 'tall-$i', title: 'ทริปที่ $i'),
    ];

Widget _harness({
  List<TripListItem>? mine,
  List<TripListItem>? saved,
  List<TripListItem>? albums,
  AuthSession? session = AuthSession.demo,
  PublicUserProfile? me = _me,
}) {
  return ProviderScope(
    overrides: profileOverrides(
      mine: mine ?? _mine,
      saved: saved ?? _saved,
      albums: albums ?? _albums,
      me: me,
      session: session,
    ),
    child: MaterialApp.router(
      routerConfig: GoRouter(
        routes: [
          GoRoute(
            path: '/',
            name: AppRoute.profile.name,
            builder: (_, __) => const ProfileScreen(),
          ),
          GoRoute(
            path: '/profile/account',
            name: AppRoute.profileAccount.name,
            builder: (_, __) => const Scaffold(body: Text('account-stub')),
          ),
          GoRoute(
            path: '/trips/:tripId',
            name: AppRoute.tripDetail.name,
            builder: (_, __) => const Scaffold(body: Text('detail-stub')),
          ),
          GoRoute(
            path: '/albums/:albumId',
            name: AppRoute.albumDetail.name,
            builder: (_, __) => const Scaffold(body: Text('album-stub')),
          ),
          GoRoute(
            path: '/users/:userId/follows',
            name: AppRoute.userFollows.name,
            builder: (_, state) => Scaffold(
              body: Text(
                'follows-stub ${state.params['userId']} '
                '${state.queryParams['tab']}',
              ),
            ),
          ),
          GoRoute(
            path: '/profile/edit',
            name: AppRoute.profileEdit.name,
            builder: (_, __) => const Scaffold(body: Text('edit-stub')),
          ),
          GoRoute(
            path: '/puntok/view',
            name: AppRoute.puntokViewer.name,
            builder: (_, state) => PuntokViewerScreen(
              args: state.extra as PuntokViewerArgs?,
            ),
          ),
        ],
      ),
    ),
  );
}

void _usePhone(WidgetTester tester, {double width = 393, double height = 852}) {
  tester.view.physicalSize = Size(width * 3, height * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Taps a tab by name — the bar renders in enum order, so this survives the
/// strip being reordered or added to.
Future<void> _tapTab(WidgetTester tester, ProfileTab tab) async {
  final tabs = find.descendant(
    of: find.byType(ProfileTabBar),
    matching: find.byType(InkWell),
  );
  await tester.tap(tabs.at(ProfileTabBar.visibleTabs.indexOf(tab)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the hero prints the account and the four counts',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // The name is printed twice on purpose: large on the hero, and again in
    // the pinned bar, which is what shows once the hero scrolls away.
    expect(
      find.descendant(
        of: find.byType(ProfileHero),
        matching: find.text(AuthSession.demo.displayName),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ProfileTopBar),
        matching: find.text(AuthSession.demo.displayName),
      ),
      findsOneWidget,
    );
    expect(find.text(AuthSession.demo.handle), findsOneWidget);

    // All four figures come from the profile read — see the group below.
    for (final label in <String>['Remix', 'Like', 'Follower', 'Following']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('1.2K'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);

    // Back and menu both ride on the cover.
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);

    // The old row-menu profile is gone.
    expect(find.text('ทริปของฉัน'), findsNothing);
    expect(find.text('ตั้งค่าระบบ'), findsNothing);
  });

  testWidgets('Follower and Following open the account\'s own lists',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follower'));
    await tester.pumpAndSettle();
    expect(find.text('follows-stub me-1 followers'), findsOneWidget);
  });

  testWidgets('the top bar stays put while the wall scrolls under it',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness(mine: _tallWall()));
    await tester.pumpAndSettle();

    final before = tester.getTopLeft(find.byType(ProfileTopBar));
    // Far enough that the hero itself is long gone.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileTopBar), findsOneWidget);
    expect(tester.getTopLeft(find.byType(ProfileTopBar)), before);
    // Back and จัดการบัญชี stay reachable from anywhere on the wall.
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byType(ProfileHero), findsNothing);
  });

  testWidgets('the bar hands over from glyphs-on-cover to a titled bar',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness(mine: _tallWall()));
    await tester.pumpAndSettle();

    double progress() =>
        tester.widget<ProfileTopBar>(find.byType(ProfileTopBar)).progress;

    expect(progress(), 0);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(progress(), 1);
  });

  testWidgets('the strip carries every visible tab, albums among them',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    final tabs = find.descendant(
      of: find.byType(ProfileTabBar),
      matching: find.byType(InkWell),
    );
    expect(tabs, findsNWidgets(ProfileTabBar.visibleTabs.length));
    expect(ProfileTab.values, contains(ProfileTab.albums));
  });

  testWidgets('the albums tab shows the Personal shelf as a grid',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.albums);

    expect(find.byType(ProfileAlbumsView), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    // Share has no endpoint, so it is hidden rather than shown as a dead tab.
    expect(find.text('Share'), findsNothing);

    for (final album in _albums) {
      expect(find.text(album.title), findsOneWidget);
    }
    // It is not a wall of trips.
    expect(find.byType(PunGuideCard), findsNothing);
  });

  testWidgets('an album opens the album page, not the post page',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.albums);

    await tester.tap(find.text(_albums.first.title));
    await tester.pumpAndSettle();

    expect(find.text('album-stub'), findsOneWidget);
    expect(find.text('detail-stub'), findsNothing);
  });

  testWidgets('an empty album shelf says so', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness(albums: const <TripListItem>[]));
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.albums);

    expect(find.text('ยังไม่มีอัลบั้มของคุณ'), findsOneWidget);
  });

  testWidgets('own trips offer no bookmark at all', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // You cannot bookmark your own trip, so the corner stays empty rather
    // than holding a button that answers "no".
    final cards = tester.widgetList<PunGuideCard>(find.byType(PunGuideCard));
    expect(cards, isNotEmpty);
    expect(cards.every((card) => card.onSave == null), isTrue);
  });

  testWidgets('the delete on own trips follows its flag', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // Saving your own trip does nothing, so when the trash is on it takes
    // that corner — one per card, clip cards included.
    expect(
      find.byIcon(Icons.delete_outline),
      tripDeleteEnabled ? findsNWidgets(_mine.length) : findsNothing,
    );
  });

  testWidgets('deleting asks first, then drops the card', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();

    // Cancelling leaves the wall alone.
    await tester.tap(find.widgetWithText(TextButton, 'ยกเลิก'));
    await tester.pumpAndSettle();
    expect(find.text(_mine.first.title), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'ลบ'));
    await tester.pumpAndSettle();

    expect(find.text(_mine.first.title), findsNothing);
  }, skip: !tripDeleteEnabled);

  testWidgets('albums carry no delete, whatever the flag says', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.albums);

    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });

  testWidgets('a clip gets the plainer card, a plan does not', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.clips);

    expect(find.byType(PuntokCard), findsOneWidget);
    expect(find.byType(PunGuideCard), findsNothing);

    // The card prints the title and where it was shot, and nothing else the
    // reference leaves off.
    expect(find.text('คลิปเยาวราช'), findsOneWidget);
    expect(find.text('เยาวราช, กรุงเทพฯ'), findsOneWidget);
    expect(find.text('Editing'), findsNothing);
  }, skip: !kPuntokEnabled);

  testWidgets('tab 1 walls everything the traveller owns', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    for (final trip in _mine) {
      // With Puntok off, a clip has no card anywhere.
      final shown = kPuntokEnabled || !trip.isClip;
      expect(find.text(trip.title), shown ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('tab 2 keeps posts and leaves the clip to the Puntok tab',
      (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.content);

    expect(find.text('รวมคาเฟ่ลับย่านพระนคร'), findsOneWidget);
    // Same wire type, but a video cover makes it a clip, not a post.
    expect(find.text('คลิปเยาวราช'), findsNothing);
    expect(find.text('เที่ยวดานัง 4 วัน'), findsNothing);
  });

  testWidgets('tab 3 keeps only plan trips', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.plans);

    expect(find.text('เที่ยวดานัง 4 วัน'), findsOneWidget);
    expect(find.text('รวมคาเฟ่ลับย่านพระนคร'), findsNothing);
    expect(find.text('คลิปเยาวราช'), findsNothing);
  });

  testWidgets('tab 4 keeps only the clips', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _tapTab(tester, ProfileTab.clips);

    expect(find.text('คลิปเยาวราช'), findsOneWidget);
    expect(find.text('รวมคาเฟ่ลับย่านพระนคร'), findsNothing);
    expect(find.text('เที่ยวดานัง 4 วัน'), findsNothing);
  }, skip: !kPuntokEnabled);

  testWidgets('an empty shelf explains itself per tab', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness(mine: const <TripListItem>[]));
    await tester.pumpAndSettle();

    expect(find.text('ยังไม่มีอะไรของคุณที่นี่'), findsOneWidget);
  });

  testWidgets('a guest sees neither counts nor a wall', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness(session: null));
    await tester.pumpAndSettle();

    expect(find.text('ผู้เยี่ยมชม'), findsOneWidget);
    expect(find.text('ยังไม่ได้เข้าสู่ระบบ'), findsOneWidget);
    expect(find.byType(ProfileCountsRow), findsNothing);
    expect(find.byIcon(Icons.edit), findsNothing);
    expect(find.text('เข้าสู่ระบบเพื่อดูโพสต์และทริปของคุณ'), findsOneWidget);
  });

  testWidgets('the avatar pencil opens the profile editor', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.edit));
    await tester.pumpAndSettle();

    expect(find.text('edit-stub'), findsOneWidget);
  });

  testWidgets('the menu button opens จัดการบัญชี', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.text('account-stub'), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
  });

  testWidgets('a card opens the trip behind it', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.tap(find.text('รวมคาเฟ่ลับย่านพระนคร'));
    await tester.pumpAndSettle();

    expect(find.text('detail-stub'), findsOneWidget);
  });

  testWidgets('the shared nav is present and labelled Profile', (tester) async {
    _usePhone(tester);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.byType(AppBottomNav), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    // The tab was called "My Post" until the nav took the reference's wording.
    expect(find.text('My Post'), findsNothing);
  });

  testWidgets('profile lays out on a narrow phone without overflow',
      (tester) async {
    _usePhone(tester, width: 320, height: 700);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.byType(AppBottomNav), findsOneWidget);
  });

  group('the content check shows on the owner\'s own wall', () {
    testWidgets('a refused row wears its verdict', (tester) async {
      _usePhone(tester);
      await tester.pumpWidget(_harness(
        mine: <TripListItem>[
          feedTrip(
            id: 'post-1',
            title: 'ขายกระเป๋า',
            type: 'content',
            moderation: const <String, dynamic>{
              'status': 'REJECTED',
              'reasonCode': 'NOT_TRAVEL_RELATED',
              'canAppeal': true,
            },
          ),
        ],
      ));
      await tester.pumpAndSettle();

      expect(find.byType(ModerationBadge), findsOneWidget);
      expect(find.text('เนื้อหาไม่เหมาะสม'), findsOneWidget);
    });

    testWidgets('a row still being checked says so', (tester) async {
      _usePhone(tester);
      await tester.pumpWidget(_harness(
        mine: <TripListItem>[
          feedTrip(
            id: 'post-1',
            type: 'content',
            moderation: const <String, dynamic>{
              'status': 'PENDING',
              'reasonCode': 'UNDER_REVIEW',
              'canAppeal': false,
            },
          ),
        ],
      ));
      await tester.pumpAndSettle();

      expect(find.text('กำลังตรวจสอบ'), findsOneWidget);
    });

    testWidgets('an approved row and a draft wear nothing', (tester) async {
      _usePhone(tester);
      await tester.pumpWidget(_harness(
        mine: <TripListItem>[
          feedTrip(
            id: 'post-1',
            type: 'content',
            moderation: const <String, dynamic>{
              'status': 'APPROVED',
              'reasonCode': 'APPROVED',
              'canAppeal': false,
            },
          ),
          // Never shared, so the server sends no `moderation` at all.
          feedTrip(id: 'post-2', type: 'content'),
        ],
      ));
      await tester.pumpAndSettle();

      expect(find.byType(ModerationBadge), findsNothing);
    });
  });

  group('the header figures', () {
    testWidgets('come from the profile read, not the design', (tester) async {
      _usePhone(tester);
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();

      final hero = find.byType(ProfileHero);
      for (final figure in <String>['48.3K', '7.6K', '1.2K', '42']) {
        expect(
          find.descendant(of: hero, matching: find.text(figure)),
          findsOneWidget,
          reason: figure,
        );
      }
      // The design's own placeholders are gone.
      expect(
          find.descendant(of: hero, matching: find.text('2.9K')), findsNothing);
    });

    testWidgets('read as a dash, never a zero, when the read fails',
        (tester) async {
      _usePhone(tester);
      await tester.pumpWidget(_harness(me: null));
      await tester.pumpAndSettle();

      // A zero here would read as fact; this account may have thousands.
      expect(
        find.descendant(of: find.byType(ProfileHero), matching: find.text('–')),
        findsNWidgets(4),
      );
    });
  });
}
