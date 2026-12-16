import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/cover_image.dart';
import '../../../auth/domain/auth_session.dart';
import 'profile_top_bar.dart';

/// One figure under the avatar. [onTap] null draws it inert.
typedef ProfileCount = ({String value, String label, VoidCallback? onTap});

/// The dark card the profile opens on (Figma 1539-8068): cover photo, the
/// avatar, the name, and the four counts. Back and จัดการบัญชี live in
/// [ProfileTopBar], which is pinned over this rather than scrolling with it.
///
/// Falls back to a guest presentation when there is no session.
class ProfileHero extends StatelessWidget {
  const ProfileHero({
    super.key,
    required this.session,
    required this.coverImage,
    required this.onEditAvatar,
    this.counts = designCounts,
  });

  final AuthSession? session;
  final String coverImage;
  final VoidCallback onEditAvatar;

  /// What the counts row prints. Defaults to the design's own figures.
  final List<ProfileCount> counts;

  static const double avatarSize = 92;

  /// Remix / Like / Follower / Following as the design prints them — the
  /// fallback for a hero with no profile read behind it (a preview, a test).
  /// Every screen that has one passes real figures from `GET /users/:id`.
  static const designCounts = <ProfileCount>[
    (value: '2.9K', label: 'Remix', onTap: null),
    (value: '1K', label: 'Like', onTap: null),
    (value: '828', label: 'Follower', onTap: null),
    (value: '342', label: 'Following', onTap: null),
  ];

  @override
  Widget build(BuildContext context) {
    final session = this.session;
    final signedIn = session != null;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      child: Stack(
        children: [
          Positioned.fill(
            child: ProfileHeroBackdrop(
              coverImage: coverImage,
              avatarImage: session?.avatarImage,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              // Clears the pinned bar, which overlays this card.
              ProfileTopBar.heightOf(context) + 4,
              16,
              18,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ProfileHeroAvatar(
                  avatarImage: session?.avatarImage,
                  onEdit: signedIn ? onEditAvatar : null,
                ),
                const SizedBox(height: 12),
                Text(
                  session?.displayName ?? 'ผู้เยี่ยมชม',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: profileNameStyle,
                ),
                const SizedBox(height: 3),
                Text(
                  session?.handle ?? 'ยังไม่ได้เข้าสู่ระบบ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: profileHandleStyle,
                ),
                if (signedIn) ...[
                  const SizedBox(height: 18),
                  ProfileCountsRow(counts: counts),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The counts, straight on the cover — no pill behind them.
class ProfileCountsRow extends StatelessWidget {
  const ProfileCountsRow({super.key, this.counts = ProfileHero.designCounts});

  final List<ProfileCount> counts;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (:value, :label, :onTap) in counts)
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        shadows: [
                          Shadow(color: Color(0x73000000), blurRadius: 10),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.74),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                        shadows: const [
                          Shadow(color: Color(0x59000000), blurRadius: 8),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The name, with a soft shadow so it survives a bright patch of backdrop.
const profileNameStyle = TextStyle(
  color: Colors.white,
  fontSize: 20,
  height: 1.2,
  fontWeight: FontWeight.w800,
  shadows: [
    Shadow(color: Color(0x8A000000), blurRadius: 12, offset: Offset(0, 1))
  ],
);

/// The @handle under it.
final profileHandleStyle = TextStyle(
  color: Colors.white.withValues(alpha: 0.72),
  fontSize: 12.5,
  fontWeight: FontWeight.w500,
  shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8)],
);

/// What fills the hero card behind the avatar.
///
/// Every profile used to open on the same bundled Osaka photo under a flat 78%
/// black wash, which left one grey card for everybody. When the account has an
/// avatar we blur that instead, so the card takes its colour from the person it
/// belongs to; [coverImage] stays the fallback for an account with no picture
/// (and for the guest card). The scrim is a gradient, not a flat wash: darkest
/// at the top where the back and ⋯ buttons sit, lightest across the middle so
/// the photo still reads as a photo, dark again at the bottom so the card meets
/// the white page below it without a seam.
class ProfileHeroBackdrop extends StatelessWidget {
  const ProfileHeroBackdrop({
    super.key,
    required this.coverImage,
    this.avatarImage,
  });

  final String coverImage;
  final String? avatarImage;

  @override
  Widget build(BuildContext context) {
    final avatar = avatarImage;
    final fromAvatar = avatar != null && avatar.isNotEmpty;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (fromAvatar)
          // Scaled up first: a blur samples past the edges, and without the
          // overscan the corners wash out to the transparent beyond them.
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: 26,
              sigmaY: 26,
              tileMode: TileMode.decal,
            ),
            child: Transform.scale(
              scale: 1.3,
              child: CoverImage(source: avatar, fit: BoxFit.cover),
            ),
          )
        else
          CoverImage(source: coverImage, fit: BoxFit.cover),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.42, 1],
              colors: [
                Colors.black.withValues(alpha: fromAvatar ? 0.62 : 0.74),
                Colors.black.withValues(alpha: fromAvatar ? 0.42 : 0.58),
                Colors.black.withValues(alpha: fromAvatar ? 0.78 : 0.86),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The round avatar with its white ring, and — when [onEdit] is given — the
/// orange pencil. Shared so the own profile and someone else's draw the same
/// picture; only the own one is editable.
class ProfileHeroAvatar extends StatelessWidget {
  const ProfileHeroAvatar({super.key, required this.avatarImage, this.onEdit});

  final String? avatarImage;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    const size = ProfileHero.avatarSize;
    final avatarImage = this.avatarImage;
    final onEdit = this.onEdit;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              // Lifts the circle off a backdrop that is now its own blur: with
              // no shadow the ring and the colours behind it run together.
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.38),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: avatarImage != null && avatarImage.isNotEmpty
                ? CoverImage(source: avatarImage, fit: BoxFit.cover)
                : const Icon(Icons.person, color: Colors.white, size: 44),
          ),
          if (onEdit != null)
            Positioned(
              right: -2,
              bottom: 2,
              child: GestureDetector(
                onTap: onEdit,
                child: Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.brandOrange,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                  ),
                  child: const Icon(Icons.edit, color: Colors.white, size: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
