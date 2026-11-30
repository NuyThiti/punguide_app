import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/pluno_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_frame.dart';
import '../../../shared/widgets/cover_image.dart';
import '../../../shared/widgets/full_image_viewer.dart';
import '../../trip_detail/presentation/share_trip.dart';
import '../../trips/presentation/itinerary_display.dart' show dayMonthYear;
import '../../trips/presentation/providers/trip_providers.dart';
import '../domain/album_sections.dart';
import 'providers/profile_providers.dart';

/// An album opened from the profile's อัลบั้ม tab.
///
/// The trip gives the cover, the title and the date; the pictures come from
/// the trip's **gallery**, not from `contents` — see [albumGalleryProvider]
/// for why that distinction matters.
class AlbumDetailScreen extends ConsumerWidget {
  const AlbumDetailScreen({super.key, required this.albumId});

  final String albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final album = ref.watch(apiTripProvider(albumId));

    return AppFrame(
      background: AppColors.screen,
      child: album.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _AlbumMessage(
          message: 'เปิดอัลบั้มไม่สำเร็จ',
          actionLabel: 'ลองอีกครั้ง',
          onAction: () => ref.invalidate(apiTripProvider(albumId)),
          onBack: () => _close(context),
        ),
        data: (trip) => _AlbumBody(trip: trip),
      ),
    );
  }

  static void _close(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRoute.profile.name);
    }
  }
}

class _AlbumBody extends ConsumerStatefulWidget {
  const _AlbumBody({required this.trip});

  final ApiTrip trip;

  @override
  ConsumerState<_AlbumBody> createState() => _AlbumBodyState();
}

class _AlbumBodyState extends ConsumerState<_AlbumBody> {
  /// The chosen chip's label; null is ทั้งหมด. A label rather than an
  /// index, because a newly loaded page can add a day ahead of the chosen one.
  String? _section;

  bool get _isPlan => widget.trip.type == TripType.planTrip;

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final gallery = ref.watch(albumGalleryProvider(trip.id));
    final notifier = ref.read(albumGalleryProvider(trip.id).notifier);
    final photos = gallery.valueOrNull ?? const <GalleryImage>[];

    // The server's own count, so the header is right even while only the
    // first page is on screen. The trip's summary stands in until then.
    final count =
        gallery.hasValue ? notifier.total : trip.mediaSummary.totalImages;

    // A post's chips are its headings, holding the pictures embedded under
    // each in full. A plan has no headings, so its chips are its days,
    // sorted out of the gallery pages read so far.
    final sections = _isPlan
        ? albumDaySectionsOf(trip.days, photos)
        : albumSectionsOf(trip.contents);

    // ทั้งหมด is the whole gallery, paged.
    AlbumSection? section;
    for (final candidate in sections) {
      if (candidate.label == _section) section = candidate;
    }
    final List<MediaUrls> shown =
        section?.photos ?? [for (final photo in photos) photo.urls];

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _AlbumHero(
            trip: trip,
            photoCount: count,
            onBack: () => AlbumDetailScreen._close(context),
          ),
        ),
        SliverToBoxAdapter(
          child: _SectionChips(
            total: count,
            sections: sections,
            active: section?.label,
            onSelected: (next) => setState(() => _section = next),
          ),
        ),
        if (section != null)
          _photoGrid(shown)
        else if (gallery.isLoading && photos.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (gallery.hasError && photos.isEmpty)
          SliverToBoxAdapter(
            child: _AlbumMessage(
              message: 'โหลดรูปไม่สำเร็จ',
              actionLabel: 'ลองอีกครั้ง',
              onAction: notifier.refresh,
            ),
          )
        else if (photos.isEmpty)
          const SliverToBoxAdapter(
            child: _AlbumMessage(message: 'อัลบั้มนี้ยังไม่มีรูป'),
          )
        else
          _photoGrid(shown),
        // A day's pictures come from the gallery too, so more may be on the
        // next page; a heading's are already complete.
        if ((section == null || _isPlan) &&
            photos.isNotEmpty &&
            notifier.hasMore)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: TextButton(
                  onPressed: gallery.isLoading ? null : notifier.loadMore,
                  child: Text(
                    gallery.isLoading ? 'กำลังโหลด…' : 'โหลดรูปเพิ่ม',
                  ),
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
        ),
      ],
    );
  }
}

Widget _photoGrid(List<MediaUrls> shown) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 7),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 1.5,
          mainAxisSpacing: 1.5,
          // Landscape tiles, as drawn: 294 × 232 in the reference.
          childAspectRatio: 1.27,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => _PhotoTile(
            thumbnail: shown[index].thumbnail,
            onTap: () => showFullImages(
              context,
              urls: [for (final photo in shown) photo.large],
              initialIndex: index,
            ),
          ),
          childCount: shown.length,
        ),
      ),
    );

/// The cover, rounded off at the bottom, with back and Share riding on it
/// and the title burned into its foot.
class _AlbumHero extends ConsumerWidget {
  const _AlbumHero({
    required this.trip,
    required this.photoCount,
    required this.onBack,
  });

  final ApiTrip trip;
  final int photoCount;
  final VoidCallback onBack;

  static const _radius = Radius.circular(28);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cover = trip.coverImage?.urls.large;
    final top = MediaQuery.of(context).padding.top;

    return ClipRRect(
      borderRadius:
          const BorderRadius.only(bottomLeft: _radius, bottomRight: _radius),
      child: SizedBox(
        // 222 on a 47pt-inset phone; a taller notch pushes it down rather
        // than squeezing the title into the buttons.
        height: (top + 176).clamp(222, double.infinity).toDouble(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (cover == null)
              const ColoredBox(color: AppColors.optionIconBg)
            else
              CoverImage(source: cover, fit: BoxFit.cover),
            // Two scrims: a light one under the status bar, and a heavy one
            // for the white title — a cover can be as bright as a plate of
            // toast under a flash.
            const _HeroScrim(
              alignment: Alignment.topCenter,
              extent: 0.3,
              strength: 0.35,
            ),
            const _HeroScrim(
              alignment: Alignment.bottomCenter,
              extent: 0.65,
              strength: 0.85,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14, top + 4, 14, 0),
              child: Align(
                alignment: Alignment.topCenter,
                child: Row(
                  children: [
                    _BackButton(onTap: onBack),
                    const Spacer(),
                    // Albums are the traveller's own trips, so the owner-only
                    // POST /trips/:id/share always applies here.
                    Builder(
                      builder: (origin) => _SharePill(
                        onTap: () => shareTripLink(
                          context,
                          ref,
                          tripId: trip.id,
                          title: trip.title,
                          origin: origin,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    trip.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${dayMonthYear(trip.createdAt)} • $photoCount รูป',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'ย้อนกลับ',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.chevron_left,
            color: AppColors.foreground,
            size: 24,
          ),
        ),
      ),
    );
  }
}

class _SharePill extends StatelessWidget {
  const _SharePill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.asset(
              'assets/icons/share_send.svg',
              width: 18,
              height: 18,
              colorFilter: const ColorFilter.mode(
                AppColors.postPurple,
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              'Share',
              style: TextStyle(
                color: AppColors.postPurple,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ทั้งหมด (n), then one chip per heading of the post that has pictures.
class _SectionChips extends StatelessWidget {
  const _SectionChips({
    required this.total,
    required this.sections,
    required this.active,
    required this.onSelected,
  });

  final int total;
  final List<AlbumSection> sections;
  final String? active;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(11, 15, 11, 15),
      child: Row(
        children: [
          _Chip(
            label: 'ทั้งหมด ($total)',
            selected: active == null,
            onTap: () => onSelected(null),
          ),
          for (var i = 0; i < sections.length; i++) ...[
            const SizedBox(width: 11),
            _Chip(
              label: '${sections[i].label} (${sections[i].photos.length})',
              selected: active == sections[i].label,
              onTap: () => onSelected(sections[i].label),
            ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// The outline the idle chips wear — the selected chip's fill, deepened.
  static const _idleBorder = Color(0xFFEDE3CF);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.createBg : Colors.white,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: selected ? AppColors.createBg : _idleBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.foreground : AppColors.muted,
              fontSize: 15,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.thumbnail, required this.onTap});

  final String thumbnail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CoverImage(source: thumbnail, fit: BoxFit.cover),
    );
  }
}

class _HeroScrim extends StatelessWidget {
  const _HeroScrim({
    required this.alignment,
    required this.extent,
    required this.strength,
  });

  final Alignment alignment;
  final double extent;
  final double strength;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: FractionallySizedBox(
        heightFactor: extent,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: alignment,
              end: alignment == Alignment.topCenter
                  ? Alignment.bottomCenter
                  : Alignment.topCenter,
              colors: [
                Colors.black.withValues(alpha: strength),
                Colors.black.withValues(alpha: 0),
              ],
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _AlbumMessage extends StatelessWidget {
  const _AlbumMessage({
    required this.message,
    this.actionLabel,
    this.onAction,
    this.onBack,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
          if (onBack != null)
            TextButton(onPressed: onBack, child: const Text('ย้อนกลับ')),
        ],
      ),
    );
  }
}
