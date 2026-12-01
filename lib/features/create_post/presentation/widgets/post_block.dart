import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/models/trip_content.dart';
import '../../../../core/theme/app_colors.dart';
import 'composer_sheet.dart';
import 'post_spot_details.dart';
import '../../../../shared/widgets/cover_image.dart';
import '../../../../shared/widgets/full_image_viewer.dart';
import '../../domain/models/post_draft.dart';

class PostBlockItem {
  const PostBlockItem({
    required this.id,
    required this.bodyController,
    required this.imagePaths,
    this.place,
    this.location,
    this.legacyMapId,
    this.details = const PostSpotDetails(),
    this.locationFieldKey,
    this.locationHasError = false,
  });

  /// Stable across adds/removes/reorders — never the item's position.
  final String id;
  final TextEditingController bodyController;
  final List<String> imagePaths;
  final PostPlace? place;
  final ContentLocation? location;
  final String? legacyMapId;

  /// When to go, how to get there, and the tip — this item's own, never
  /// shared with any sibling under the same heading.
  final PostSpotDetails details;

  /// Where "เพิ่มจุดต่อไป"/"Next" scroll to when this item failed its
  /// location check, and whether it currently has.
  final Key? locationFieldKey;
  final bool locationHasError;
}

typedef PostPhotoMove = ({int block, int item, int photo});

/// The extras a spot offers that the trip API has no field for yet.
///
/// They are real rows in the design, so they are drawn; the screen answers for
/// them in one place rather than each row inventing somewhere to be stored.
enum PostSpotExtra {
  tripHack('Trip Hack'),
  recommendTime('เวลาที่แนะนำ'),
  howToGetHere('การเดินทาง'),
  contact('ติดต่อ');

  const PostSpotExtra(this.label);

  final String label;
}

/// One spot (จุด) of the post: its name, where it is, the story, the photos,
/// and the extras underneath.
///
/// The composer repeats this whole unit — "เพิ่มจุดต่อไป" adds the next one.
class PostBlock extends StatefulWidget {
  const PostBlock({
    super.key,
    required this.titleController,
    required this.titleFocus,
    this.showHeading = false,
    this.onHideHeading,
    required this.bodyController,
    required this.imagePath,
    required this.imagePaths,
    required this.place,
    required this.onPickImage,
    required this.onClearImage,
    required this.onPickPlace,
    required this.onClearPlace,
    required this.onExtra,
    this.blockIndex = 0,
    this.items,
    this.unavailableImages = const {},
    this.coverPath,
    this.onSelectCover,
    this.onRemoveImage,
    this.onMoveImage,
    this.onDropImage,
    this.onDropBeforeImage,
    this.onRemoveItem,
    this.onPickImageInItem,
    this.onClearImagesInItem,
    this.onRemoveImageInItem,
    this.onMoveImageInItem,
    this.onDropImageInItem,
    this.onDropBeforeImageInItem,
    this.onPickPlaceInItem,
    this.onClearPlaceInItem,
    this.onConfirmLocationInItem,
    this.onManagePhotosInItem,
    this.onRemove,
    this.locationErrorText,
  });

  /// "จัดการรูป" on an item's photo grid — the composer opens the screen
  /// itself, since what it hands back changes the draft. Null keeps the
  /// per-tile pencil sheets instead.
  final ValueChanged<int>? onManagePhotosInItem;

  final void Function((int, int), int)? onDropBeforeImage;
  final ValueChanged<int>? onMoveImage;
  final ValueChanged<(int, int)>? onDropImage;
  final List<PostBlockItem>? items;
  final ValueChanged<int>? onRemoveItem;
  final ValueChanged<int>? onPickImageInItem;
  final ValueChanged<int>? onClearImagesInItem;
  final void Function(int, int)? onRemoveImageInItem;
  final void Function(int, int)? onMoveImageInItem;
  final void Function(PostPhotoMove, int)? onDropImageInItem;
  final void Function(PostPhotoMove, int, int)? onDropBeforeImageInItem;
  final ValueChanged<int>? onPickPlaceInItem;
  final ValueChanged<int>? onClearPlaceInItem;
  final ValueChanged<int>? onConfirmLocationInItem;
  final int blockIndex;
  final TextEditingController titleController;
  final FocusNode titleFocus;

  /// "เพิ่มหัวข้อ" from the "+" menu turned this on, or the spot already has
  /// a title of its own (checked again below, so a reopened post with one
  /// still shows it even if this happens to be false).
  final bool showHeading;

  /// The × at the end of the heading row: clears the name and puts the row
  /// away again. Null leaves the row without one.
  final VoidCallback? onHideHeading;
  final TextEditingController bodyController;
  final String? coverPath;
  final ValueChanged<String>? onSelectCover;
  final String? imagePath;
  final List<String> imagePaths;
  final Set<String> unavailableImages;
  final ValueChanged<int>? onRemoveImage;
  final PostPlace? place;

  final VoidCallback onPickImage;

  final VoidCallback onClearImage;
  final VoidCallback onPickPlace;
  final VoidCallback onClearPlace;

  /// Answers for the rows the API cannot store yet — per item, since each
  /// item in a section has its own now.
  final void Function(int itemIndex, PostSpotExtra extra) onExtra;

  /// Null on the only spot — a post always keeps one.
  final VoidCallback? onRemove;

  /// The message every flagged item's row shows — the per-item key/flag
  /// themselves live on each `PostBlockItem` now, not here.
  final String? locationErrorText;

  @override
  State<PostBlock> createState() => _PostBlockState();
}

class _PostBlockState extends State<PostBlock> {
  @override
  void initState() {
    super.initState();
    widget.titleController.addListener(_refresh);
    widget.titleFocus.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.titleController.removeListener(_refresh);
    widget.titleFocus.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final blockItems = widget.items ??
        [
          PostBlockItem(
              // The single-item legacy fallback below `widget.items` never has
              // a sibling to disambiguate from, so a constant id is fine.
              id: 'legacy',
              bodyController: widget.bodyController,
              imagePaths: [
                ...widget.imagePaths,
                if (widget.imagePath != null) widget.imagePath!
              ],
              place: widget.place)
        ];

    return DragTarget<PostPhotoMove>(
      onAcceptWithDetails: (drop) =>
          (widget.onDropImageInItem ?? _legacyDropImage)(drop.data, 0),
      builder: (context, candidates, rejected) => Container(
        decoration: BoxDecoration(
          border: candidates.isEmpty
              ? null
              : Border.all(color: AppColors.postPurple),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showHeading ||
                widget.titleController.text.trim().isNotEmpty) ...[
              _TitleRow(
                controller: widget.titleController,
                focusNode: widget.titleFocus,
                onHide: widget.onHideHeading,
              ),
              const _Hairline(),
            ],
            for (var item = 0; item < blockItems.length; item++) ...[
              if (item > 0) const _Hairline(),
              _PostBlockContentItem(
                key: ValueKey(blockItems[item].id),
                blockIndex: widget.blockIndex,
                itemIndex: item,
                item: blockItems[item],
                locationFieldKey: blockItems[item].locationFieldKey,
                locationHasError: blockItems[item].locationHasError,
                locationErrorText: widget.locationErrorText,
                onExtra: (extra) => widget.onExtra(item, extra),
                unavailableImages: widget.unavailableImages,
                coverPath: widget.coverPath,
                onSelectCover: widget.onSelectCover,
                onPickImage: () {
                  final handler = widget.onPickImageInItem;
                  if (handler == null) {
                    widget.onPickImage();
                  } else {
                    handler(item);
                  }
                },
                onRemoveImage: (photo) => (widget.onRemoveImageInItem ??
                    _legacyRemoveImage)(item, photo),
                onMoveImage: (photo) =>
                    (widget.onMoveImageInItem ?? _legacyMoveImage)(item, photo),
                onDropImage: (move) =>
                    (widget.onDropImageInItem ?? _legacyDropImage)(move, item),
                onDropBeforeImage: (move, position) =>
                    (widget.onDropBeforeImageInItem ?? _legacyDropBeforeImage)(
                        move, item, position),
                onPickPlace: () =>
                    (widget.onPickPlaceInItem ?? _legacyPickPlace)(item),
                onClearPlace: () =>
                    (widget.onClearPlaceInItem ?? _legacyClearPlace)(item),
                onConfirmLocation: widget.onConfirmLocationInItem == null
                    ? null
                    : () => widget.onConfirmLocationInItem!(item),
                onRemoveItem:
                    blockItems.length > 1 && widget.onRemoveItem != null
                        ? () => widget.onRemoveItem!(item)
                        : null,
                onRemoveSpot: widget.onRemove,
                onManagePhotos: widget.onManagePhotosInItem == null
                    ? null
                    : () => widget.onManagePhotosInItem!(item),
              ),
            ],
            const SizedBox(height: 16),
            const _Hairline(),
          ],
        ),
      ),
    );
  }

  void _legacyMoveImage(int item, int photo) {
    if (item == 0) widget.onMoveImage?.call(photo);
  }

  void _legacyRemoveImage(int item, int photo) {
    if (item == 0) widget.onRemoveImage?.call(photo);
  }

  void _legacyDropImage(PostPhotoMove move, int item) {
    if (item == 0) widget.onDropImage?.call((move.block, move.photo));
  }

  void _legacyDropBeforeImage(PostPhotoMove move, int item, int position) {
    if (item == 0)
      widget.onDropBeforeImage?.call((move.block, move.photo), position);
  }

  void _legacyPickPlace(int item) {
    if (item == 0) widget.onPickPlace();
  }

  void _legacyClearPlace(int item) {
    if (item == 0) widget.onClearPlace();
  }
}

/// The spot's heading: a purple + and the name beside it, which is how the
/// design offers it — one line, no label.
/// The spot's heading, once the options row has asked for it.
class _TitleRow extends StatefulWidget {
  const _TitleRow({
    required this.controller,
    required this.focusNode,
    this.onHide,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback? onHide;

  @override
  State<_TitleRow> createState() => _TitleRowState();
}

class _TitleRowState extends State<_TitleRow> {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // The plus stays on a filled row too, as the design draws it.
        IconButton(
          onPressed: widget.focusNode.requestFocus,
          icon: const Icon(Icons.add, size: 21),
          color: AppColors.postPurple,
          tooltip: 'ตั้งชื่อหัวข้อ',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            // iOS draws no Done key on a multiline field — a tap anywhere else
            // puts the keyboard away.
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            controller: widget.controller,
            maxLength: 200,
            focusNode: widget.focusNode,
            textInputAction: TextInputAction.next,
            style: const TextStyle(
              color: AppColors.foreground,
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w700,
            ),
            decoration: const InputDecoration(
              counterText: '',
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 12),
              hintText: 'ชื่อหัวข้อ  (เช่น รวมร้านอาหาร, จุดห้ามพลาด)',
              hintStyle: TextStyle(
                color: AppColors.postFieldHint,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        if (widget.onHide != null)
          IconButton(
            onPressed: widget.onHide,
            icon: const Icon(Icons.close, size: 20),
            color: AppColors.muted,
            tooltip: 'ซ่อนหัวข้อ',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          ),
      ],
    );
  }
}

/// A small "+ something" pill for a part of the post that is optional.
///
/// The composer's default state should read as the shortest post worth
/// publishing; anything beyond that announces itself as a choice rather than
/// as a blank waiting to be filled.
class PostAddOption extends StatelessWidget {
  const PostAddOption({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: CustomPaint(
        painter:
            const PostDashedBorder(radius: 99, color: AppColors.postDashed),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, size: 15, color: AppColors.postPurple),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.postPurple,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostBlockContentItem extends StatelessWidget {
  const _PostBlockContentItem({
    super.key,
    required this.blockIndex,
    required this.itemIndex,
    required this.item,
    required this.unavailableImages,
    required this.coverPath,
    required this.onSelectCover,
    required this.onPickImage,
    required this.onRemoveImage,
    required this.onMoveImage,
    required this.onDropImage,
    required this.onDropBeforeImage,
    required this.onPickPlace,
    required this.onClearPlace,
    required this.onConfirmLocation,
    required this.onExtra,
    this.onRemoveItem,
    this.onRemoveSpot,
    this.onManagePhotos,
    this.locationFieldKey,
    this.locationHasError = false,
    this.locationErrorText,
  });

  final int blockIndex, itemIndex;
  final PostBlockItem item;

  final Set<String> unavailableImages;
  final String? coverPath;
  final ValueChanged<String>? onSelectCover;
  final VoidCallback onPickImage;
  final ValueChanged<int> onRemoveImage, onMoveImage;
  final ValueChanged<PostPhotoMove> onDropImage;
  final void Function(PostPhotoMove, int) onDropBeforeImage;
  final VoidCallback onPickPlace, onClearPlace;
  final VoidCallback? onConfirmLocation;

  /// Null on the only item under a heading — a section always keeps one.
  final VoidCallback? onRemoveItem;

  /// "ลบจุดนี้" — the whole spot. Null on the only spot, since a post always
  /// keeps one.
  final VoidCallback? onRemoveSpot;

  /// Opens "จัดการรูป" for this item's photos; null falls back to the
  /// per-tile pencil sheets.
  final VoidCallback? onManagePhotos;

  /// Answers for this item's own rows the API cannot store yet.
  final ValueChanged<PostSpotExtra> onExtra;

  /// Where "+ เพิ่มจุดต่อไป"/"Next" scroll to when this item failed its
  /// location check.
  final Key? locationFieldKey;
  final bool locationHasError;
  final String? locationErrorText;

  /// What the location row reads: the place over its distance and address, or
  /// the prompt when nothing is pinned yet.
  (String, String?, bool) get _locationLabel {
    final pinned = item.place;
    if (pinned != null) {
      final subtitle = pinned.subtitle;
      return (pinned.name, subtitle.isEmpty ? pinned.area : subtitle, true);
    }

    final location = item.location;
    if (location != null && location.status != ContentLocationStatus.none) {
      final name = location.name;
      if (location.status == ContentLocationStatus.suggested) {
        // Not "จากรูป": a suggestion can come from the photo's coordinates, from
        // a sign the assistant read in the picture, or from where the traveller
        // is standing. Which one it was is spelled out in the picker, where
        // there is room to say it and a decision to make.
        return (name ?? 'รอยืนยัน', 'ผู้ช่วยแนะนำ ยังไม่ยืนยัน', true);
      }
      return (name ?? 'สถานที่ที่ยืนยัน', null, true);
    }

    if (item.legacyMapId != null) {
      return ('สถานที่เดิม', 'ยังไม่ยืนยัน', true);
    }
    return ('Add Location', null, false);
  }

  @override
  Widget build(BuildContext context) {
    final (label, sublabel, pinned) = _locationLabel;
    final suggested =
        item.location?.status == ContentLocationStatus.suggested ||
            (item.legacyMapId != null && item.location == null);
    // Only once there is something to remove: a second content set, or
    // another spot. Moving a lone photo alone is not worth the ⋮ — จัดการรูป
    // already has ย้ายรูป.
    final menuButton = onRemoveItem != null || onRemoveSpot != null
        ? IconButton(
            onPressed: () => _showItemMenu(context),
            icon: const Icon(Icons.more_vert, size: 20),
            color: AppColors.muted,
            tooltip: 'ตัวเลือก',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          )
        : null;

    return DragTarget<PostPhotoMove>(
      onAcceptWithDetails: (details) => onDropImage(details.data),
      builder: (context, candidates, rejected) => DecoratedBox(
        decoration: BoxDecoration(
            border: candidates.isEmpty
                ? null
                : Border.all(color: AppColors.postPurple)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Always shown — "Add Location*" until a place is pinned, since
            // the สถานที่ shortcut is gone.
            _LocationRow(
              key: locationFieldKey,
              label: label,
              sublabel: sublabel,
              pinned: pinned,
              onTap: onPickPlace,
              hasError: locationHasError,
              errorText: locationErrorText,
              trailing: menuButton,
            ),
            if (suggested && onConfirmLocation != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: onConfirmLocation,
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.postPurple),
                  child: const Text('ยืนยันสถานที่'),
                ),
              ),
            const _Hairline(),
            if (item.imagePaths.isEmpty) ...[
              const SizedBox(height: 12),
              _AddPhotosPlaceholder(onTap: onPickImage),
            ] else if (item.imagePaths.length == 1) ...[
              const SizedBox(height: 12),
              DragTarget<PostPhotoMove>(
                onAcceptWithDetails: (details) =>
                    onDropBeforeImage(details.data, 0),
                builder: (context, candidates, rejected) => DecoratedBox(
                  decoration: BoxDecoration(
                      border: candidates.isEmpty
                          ? null
                          : Border.all(color: AppColors.postPurple, width: 3)),
                  child: LongPressDraggable<PostPhotoMove>(
                    data: (block: blockIndex, item: itemIndex, photo: 0),
                    feedback: Material(
                      color: AppColors.postPurple,
                      borderRadius: BorderRadius.circular(12),
                      child: const Padding(
                        padding: EdgeInsets.all(16),
                        child: Icon(Icons.photo, color: Colors.white),
                      ),
                    ),
                    child: _BlockPhoto(
                      source: item.imagePaths[0],
                      unavailable:
                          unavailableImages.contains(item.imagePaths[0]),
                      isCover: item.imagePaths[0] == coverPath,
                      onSelectCover: onSelectCover == null
                          ? null
                          : () => onSelectCover!(item.imagePaths[0]),
                      onClear: () => onRemoveImage(0),
                      onManage: onManagePhotos,
                      onView: () =>
                          showFullImages(context, urls: item.imagePaths),
                    ),
                  ),
                ),
              ),
            ] else if (item.imagePaths.length > 1) ...[
              const SizedBox(height: 12),
              _PhotoCluster(
                paths: item.imagePaths,
                coverPath: coverPath,
                unavailableImages: unavailableImages,
                onManage: onManagePhotos,
                onTapPhoto: (index) => _managePhoto(context, index),
                onTapMore: () => _showAllPhotos(context),
                onViewPhoto: (index) => showFullImages(
                  context,
                  urls: item.imagePaths,
                  initialIndex: index,
                ),
              ),
            ],
            TextField(
              // iOS draws no Done key on a multiline field — a tap anywhere else
              // puts the keyboard away.
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              controller: item.bodyController,
              maxLength: 10000,
              minLines: 3,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(
                color: AppColors.foreground,
                fontSize: 16,
                height: 1.6,
                fontWeight: FontWeight.w500,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
                counterText: '',
                hintText: 'Tell us about your trip..',
                hintStyle: TextStyle(
                  color: AppColors.postFieldHint,
                  fontSize: 16,
                  height: 1.6,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const _Hairline(),
            const SizedBox(height: 14),
            _DetailsCard(
              details: item.details,
              onOpen: () => _showDetailsSheet(context),
              onEdit: (detail) => onExtra(switch (detail) {
                PostSpotDetail.time => PostSpotExtra.recommendTime,
                PostSpotDetail.transport => PostSpotExtra.howToGetHere,
                PostSpotDetail.hack => PostSpotExtra.tripHack,
                PostSpotDetail.contact => PostSpotExtra.contact,
              }),
            ),
          ],
        ),
      ),
    );
  }

  /// "รายละเอียดสถานที่" — the four detail rows, in a sheet. Each closes the
  /// sheet before running, since each opens an editor sheet of its own.
  Future<void> _showDetailsSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (sheetContext) {
        void run(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return ComposerSheet(
          title: 'รายละเอียดสถานที่',
          child: _ItemExtrasRow(
            onExtra: (extra) => run(() => onExtra(extra)),
            details: item.details,
          ),
        );
      },
    );
  }

  /// The ⋮ beside the item itself — ย้ายรูป (only when it carries exactly
  /// one photo; several have their own grid-based reordering) and ลบชุด
  /// ข้อมูลนี้ (only when a sibling item exists to leave behind), and ลบจุด
  /// นี้ (only when another spot exists to leave behind).
  Future<void> _showItemMenu(BuildContext context) async {
    final canMoveImage = item.imagePaths.length == 1;
    final action = await showModalBottomSheet<_ItemAction>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ItemActionsSheet(
        canMoveImage: canMoveImage,
        canRemove: onRemoveItem != null,
        canRemoveSpot: onRemoveSpot != null,
      ),
    );
    switch (action) {
      case _ItemAction.moveImage:
        onMoveImage(0);
      case _ItemAction.remove:
        onRemoveItem?.call();
      case _ItemAction.removeSpot:
        onRemoveSpot?.call();
      case null:
        break;
    }
  }

  /// The pencil on a grid tile — ลบ / ตั้งเป็นปก / ย้ายรูป, the same three
  /// things the full-width single photo already offered, just reached
  /// through one sheet instead of three separate controls once there is no
  /// room for them on the tile itself.
  Future<void> _managePhoto(BuildContext context, int index) async {
    final path = item.imagePaths[index];
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PhotoActionsSheet(
        canSetCover: onSelectCover != null,
        isCover: path == coverPath,
      ),
    );
    switch (action) {
      case _PhotoAction.remove:
        onRemoveImage(index);
      case _PhotoAction.setCover:
        onSelectCover?.call(path);
      case _PhotoAction.move:
        onMoveImage(index);
      case null:
        break;
    }
  }

  /// "+N" on the last visible tile — every photo this item has, so the ones
  /// the grid had no room for are still reachable.
  Future<void> _showAllPhotos(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => _AllPhotosSheet(
        paths: item.imagePaths,
        coverPath: coverPath,
        unavailableImages: unavailableImages,
        onTapPhoto: (index) {
          Navigator.of(sheetContext).pop();
          _managePhoto(context, index);
        },
      ),
    );
  }
}

/// "Add Location", required (the asterisk), or the place over its distance
/// and address once there is one. Taking a pin off again happens in the
/// sheet — the row itself carries only a chevron, plus an error glyph and a
/// line of help text underneath once validation has failed it.
class _LocationRow extends StatelessWidget {
  const _LocationRow({
    super.key,
    required this.label,
    required this.sublabel,
    required this.pinned,
    required this.onTap,
    this.hasError = false,
    this.errorText,
    this.trailing,
  });

  final String label;

  /// "240 m. • ถนนพระสุเมรุ …", when the place came with either.
  final String? sublabel;

  /// A place is set, so the row reads as a value rather than a prompt.
  final bool pinned;

  final VoidCallback onTap;

  /// "เพิ่มจุดต่อไป"/"Next" asked for a location and this spot had none.
  final bool hasError;
  final String? errorText;

  /// The item's own ⋮, sharing this row instead of one of its own — outside
  /// the tappable area below so it keeps answering to its own menu.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tint = hasError ? AppColors.brandOrangeDeep : AppColors.postPurple;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _buildRow(tint)),
            if (trailing != null) trailing!,
          ],
        ),
        if (hasError && errorText != null && errorText!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 46, bottom: 4),
            child: Text(
              errorText!,
              style: const TextStyle(
                color: AppColors.brandOrangeDeep,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRow(Color tint) {
    return DecoratedBox(
      decoration: hasError
          ? const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.brandOrangeDeep),
              ),
            )
          : const BoxDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                // A plain purple pin, the size of the heading's plus
                // above it — this pass drops the tinted plate the last
                // one had.
                SizedBox(
                  width: 34,
                  child: Icon(
                    Icons.location_on_outlined,
                    size: 21,
                    color: tint,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: hasError
                                    ? AppColors.brandOrangeDeep
                                    : pinned
                                        ? AppColors.foreground
                                        : AppColors.postFieldHint,
                                fontSize: 15,
                                fontWeight:
                                    pinned ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (!pinned)
                            Text(
                              '*',
                              style: TextStyle(
                                color: hasError
                                    ? AppColors.brandOrangeDeep
                                    : AppColors.postFieldHint,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      if (sublabel != null && sublabel!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          sublabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasError) ...[
                  const Icon(
                    Icons.error,
                    size: 18,
                    color: AppColors.brandOrangeDeep,
                  ),
                  const SizedBox(width: 6),
                ],
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right,
                  size: 22,
                  color: Color(0xFF9A9A95),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A full-width photo with a single-cover selector.
class _BlockPhoto extends StatelessWidget {
  const _BlockPhoto(
      {required this.source,
      required this.onClear,
      this.isCover = false,
      this.unavailable = false,
      this.onSelectCover,
      this.onManage,
      this.onView});

  /// "จัดการรูป" — the way to add more photos to a spot that has one.
  final VoidCallback? onManage;

  final bool isCover;
  final bool unavailable;
  final VoidCallback? onSelectCover;

  /// Opens the photo full-screen. Null (and so untappable) when there is
  /// nothing real to show, same as the `unavailable` placeholder itself.
  final VoidCallback? onView;

  final String source;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: GestureDetector(
            onTap: unavailable ? null : onView,
            child: AspectRatio(
              aspectRatio: 1.6,
              child: unavailable
                  ? const ColoredBox(
                      color: AppColors.line,
                      child: Center(child: Text('รูปนี้ไม่พร้อมใช้งาน')))
                  : CoverImage(source: source),
            ),
          ),
        ),
        // With จัดการรูป on the photo, the cover pick and removal live in
        // that screen; the photo itself carries only the one pill.
        if (onManage == null && onSelectCover != null && !unavailable)
          Positioned(
            bottom: 8,
            left: 8,
            child: Semantics(
              selected: isCover,
              child: FilledButton.icon(
                onPressed: onSelectCover,
                style: FilledButton.styleFrom(
                  backgroundColor: isCover
                      ? AppColors.postPurple
                      : Colors.black.withValues(alpha: 0.65),
                  foregroundColor: Colors.white,
                ),
                icon: Icon(isCover ? Icons.check_circle : Icons.image_outlined,
                    size: 18),
                label: Text(isCover ? 'รูปหน้าปก' : 'ใช้เป็นหน้าปก'),
              ),
            ),
          ),
        if (onManage != null)
          Positioned(
            bottom: 10,
            right: 10,
            child: _ManagePill(more: null, onTap: onManage!),
          ),
        if (onManage == null)
          Positioned(
            top: 8,
            right: 8,
            child: GestureDetector(
              onTap: onClear,
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 17, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}

/// Two or more photos, shown as a compact row rather than stacked full-width
/// cards — there is no room for that once a spot has more than one picture.
/// Only the first two tiles ever show; past that the second tile also
/// carries a "+N" badge for the rest.
class _PhotoCluster extends StatelessWidget {
  const _PhotoCluster({
    required this.paths,
    required this.coverPath,
    required this.unavailableImages,
    required this.onTapPhoto,
    required this.onTapMore,
    required this.onViewPhoto,
    this.onManage,
  });

  static const _visible = 2;

  /// "จัดการรูป (+N)" on the last tile, in place of the pencils and the
  /// "+N" badge.
  final VoidCallback? onManage;

  final List<String> paths;
  final String? coverPath;
  final Set<String> unavailableImages;
  final ValueChanged<int> onTapPhoto;
  final VoidCallback onTapMore;
  final ValueChanged<int> onViewPhoto;

  @override
  Widget build(BuildContext context) {
    final shown = paths.length < _visible ? paths.length : _visible;
    final remaining = paths.length - shown;

    return Row(
      children: [
        for (var i = 0; i < shown; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _PhotoTile(
              source: paths[i],
              isCover: paths[i] == coverPath,
              unavailable: unavailableImages.contains(paths[i]),
              moreCount: (i == shown - 1 && remaining > 0) ? remaining : null,
              onManage: i == shown - 1 ? onManage : null,
              manageMode: onManage != null,
              onTap: () => onTapPhoto(i),
              onTapMore: onTapMore,
              onView: () => onViewPhoto(i),
            ),
          ),
        ],
      ],
    );
  }
}

/// One square tile in the cluster — the photo itself opens it full-screen;
/// the pencil always reopens this photo's own actions instead; the "+N"
/// badge, only on the last tile when more exist, reaches the rest.
class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.source,
    required this.isCover,
    required this.unavailable,
    required this.onTap,
    required this.onTapMore,
    required this.onView,
    this.moreCount,
    this.onManage,
    this.manageMode = false,
  });

  /// Set on the last tile only: the "จัดการรูป" pill.
  final VoidCallback? onManage;

  /// The cluster has a manage screen — no pencil, no bare "+N".
  final bool manageMode;

  final String source;
  final bool isCover;
  final bool unavailable;
  final int? moreCount;
  final VoidCallback onTap;
  final VoidCallback onTapMore;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: unavailable ? null : onView,
              child: unavailable
                  ? const ColoredBox(
                      color: AppColors.line,
                      child: Center(
                        child: Icon(Icons.image_not_supported_outlined,
                            color: AppColors.muted),
                      ),
                    )
                  : CoverImage(source: source),
            ),
            if (isCover)
              const Positioned(
                bottom: 8,
                left: 8,
                child: Icon(Icons.check_circle,
                    color: AppColors.postPurple, size: 20),
              ),
            if (onManage != null)
              Positioned(
                bottom: 10,
                right: 10,
                child: _ManagePill(more: moreCount, onTap: onManage!),
              ),
            if (moreCount != null && !manageMode)
              Positioned(
                bottom: 8,
                right: 8,
                child: GestureDetector(
                  onTap: onTapMore,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '+$moreCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            if (!manageMode)
              Positioned(
                top: 8,
                right: 8,
                child: GestureDetector(
                  onTap: onTap,
                  child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child:
                        const Icon(Icons.edit, size: 14, color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A spot with no photos yet: one dashed, full-width "เพิ่มรูปภาพ" box.
class _AddPhotosPlaceholder extends StatelessWidget {
  const _AddPhotosPlaceholder({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'รูปภาพ',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: CustomPaint(
          painter:
              const PostDashedBorder(color: AppColors.postDashed, radius: 16),
          child: SizedBox(
            height: 112,
            width: double.infinity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SvgPicture.asset('assets/icons/add_photo_alternate.svg',
                    width: 28, height: 28),
                const SizedBox(height: 8),
                const Text(
                  'เพิ่มรูปภาพ',
                  style: TextStyle(
                    color: AppColors.postPurple,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "✎ จัดการรูป (+N)" — the purple pill that opens the item's photo manager.
class _ManagePill extends StatelessWidget {
  const _ManagePill({required this.more, required this.onTap});

  final int? more;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.postPurple,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.edit_outlined, size: 15, color: Colors.white),
              const SizedBox(width: 5),
              Text(
                more == null ? 'จัดการรูป' : 'จัดการรูป (+$more)',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _ItemAction { moveImage, remove, removeSpot }

/// What the item's own ⋮ opens: ย้ายรูป, ลบชุดข้อมูลนี้, ลบจุดนี้ — never all
/// missing, or the ⋮ itself would not have shown.
class _ItemActionsSheet extends StatelessWidget {
  const _ItemActionsSheet({
    required this.canMoveImage,
    required this.canRemove,
    required this.canRemoveSpot,
  });

  final bool canMoveImage;
  final bool canRemove;
  final bool canRemoveSpot;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 10, bottom: 4),
            child: _SheetGrabber(),
          ),
          if (canMoveImage)
            ListTile(
              leading: const Icon(Icons.drive_file_move_outline,
                  color: AppColors.postPurple),
              title: const Text('ย้ายรูป'),
              onTap: () => Navigator.of(context).pop(_ItemAction.moveImage),
            ),
          if (canRemove)
            ListTile(
              leading: const Icon(Icons.delete_outline,
                  color: AppColors.brandOrangeDeep),
              title: const Text('ลบชุดข้อมูลนี้'),
              onTap: () => Navigator.of(context).pop(_ItemAction.remove),
            ),
          if (canRemoveSpot)
            ListTile(
              leading: const Icon(Icons.delete_outline,
                  color: AppColors.brandOrangeDeep),
              title: const Text('ลบจุดนี้'),
              onTap: () => Navigator.of(context).pop(_ItemAction.removeSpot),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

enum _PhotoAction { remove, setCover, move }

/// What the pencil opens: ตั้งเป็นปก (when there is a cover to set at all and
/// this is not already it), ย้ายรูป, ลบรูปนี้ — a sheet in place of the three
/// separate controls the single-photo card could afford to spread out.
class _PhotoActionsSheet extends StatelessWidget {
  const _PhotoActionsSheet({required this.canSetCover, required this.isCover});

  final bool canSetCover;
  final bool isCover;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 10, bottom: 4),
            child: _SheetGrabber(),
          ),
          if (canSetCover && !isCover)
            ListTile(
              leading:
                  const Icon(Icons.image_outlined, color: AppColors.postPurple),
              title: const Text('ตั้งเป็นรูปปก'),
              onTap: () => Navigator.of(context).pop(_PhotoAction.setCover),
            ),
          ListTile(
            leading: const Icon(Icons.drive_file_move_outline,
                color: AppColors.postPurple),
            title: const Text('ย้ายรูป'),
            onTap: () => Navigator.of(context).pop(_PhotoAction.move),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline,
                color: AppColors.brandOrangeDeep),
            title: const Text('ลบรูปนี้'),
            onTap: () => Navigator.of(context).pop(_PhotoAction.remove),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Every photo this item has, so the ones the grid had no room for are still
/// reachable — tapping any of them reopens the same pencil actions.
class _AllPhotosSheet extends StatelessWidget {
  const _AllPhotosSheet({
    required this.paths,
    required this.coverPath,
    required this.unavailableImages,
    required this.onTapPhoto,
  });

  final List<String> paths;
  final String? coverPath;
  final Set<String> unavailableImages;
  final ValueChanged<int> onTapPhoto;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetGrabber(),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'รูปทั้งหมด (${paths.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.foreground,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                itemCount: paths.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemBuilder: (context, index) => ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: GestureDetector(
                    onTap: () => onTapPhoto(index),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        unavailableImages.contains(paths[index])
                            ? const ColoredBox(color: AppColors.line)
                            : CoverImage(source: paths[index]),
                        if (paths[index] == coverPath)
                          const Positioned(
                            bottom: 4,
                            left: 4,
                            child: Icon(Icons.check_circle,
                                color: AppColors.postPurple, size: 16),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetGrabber extends StatelessWidget {
  const _SheetGrabber();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: AppColors.line,
        borderRadius: BorderRadius.circular(99),
      ),
    );
  }
}

/// The รายละเอียด pill's sheet: when to go, how to get there, who to call,
/// and the one tip worth passing on. All four stay listed — a filled one
/// shows its answer under its name and opens its editor again.
class _ItemExtrasRow extends StatelessWidget {
  const _ItemExtrasRow({required this.onExtra, required this.details});

  final ValueChanged<PostSpotExtra> onExtra;
  final PostSpotDetails details;

  @override
  Widget build(BuildContext context) {
    PostAddChip row(IconData icon, PostSpotExtra extra, bool filled) =>
        PostAddChip(
          icon: icon,
          label: extra.label,
          tooltip: extra.label,
          done: filled,
          onTap: () => onExtra(extra),
        );
    final rows = [
      row(Icons.schedule, PostSpotExtra.recommendTime, details.hasTime),
      row(Icons.directions_car_outlined, PostSpotExtra.howToGetHere,
          details.hasTransport),
      row(Icons.call_outlined, PostSpotExtra.contact, details.hasContact),
      row(Icons.info_outline, PostSpotExtra.tripHack, details.hasHack),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.line),
          rows[i],
        ],
      ],
    );
  }
}

/// One "add something" row: an icon, its label, then a chevron.
class PostAddChip extends StatelessWidget {
  const PostAddChip({
    super.key,
    required IconData this.icon,
    required this.onTap,
    required this.tooltip,
    this.label,
    this.done = false,
  })  : tile = false,
        asset = null;

  /// A dashed square beside the details card — the รูปภาพ and สถานที่
  /// shortcuts — drawing [asset] (an SVG) in place of an icon.
  const PostAddChip.tile({
    super.key,
    required String this.asset,
    required this.onTap,
    required this.tooltip,
    this.label,
  })  : icon = null,
        tile = true,
        done = false;

  final IconData? icon;
  final String? asset;
  final String? label;
  final String tooltip;
  final VoidCallback onTap;
  final bool tile;

  /// A row whose answer is already in — a check in place of the chevron.
  final bool done;

  @override
  Widget build(BuildContext context) {
    if (tile) {
      return Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: label ?? tooltip,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: CustomPaint(
              painter: const PostDashedBorder(
                  radius: 12, color: AppColors.postDashed),
              child: SizedBox(
                width: 52,
                height: 56,
                child: Center(
                  child: SvgPicture.asset(asset!, width: 18, height: 18),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Icon(icon!, size: 18, color: AppColors.postPurple),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label ?? tooltip,
                      style: const TextStyle(
                        color: AppColors.foreground,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  done
                      ? const Icon(Icons.check_circle,
                          size: 20, color: AppColors.postPurple)
                      : const Icon(Icons.chevron_right,
                          size: 20, color: AppColors.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "รายละเอียดสถานที่" under the story. Empty, it is one tappable card
/// naming what it holds; once anything is filled, those answers sit in a
/// white panel inside it, with "แก้ไข" opening the same sheet.
class _DetailsCard extends StatelessWidget {
  const _DetailsCard({
    required this.details,
    required this.onOpen,
    required this.onEdit,
  });

  final PostSpotDetails details;
  final VoidCallback onOpen;
  final ValueChanged<PostSpotDetail> onEdit;

  static const _title = Text(
    'รายละเอียด',
    style: TextStyle(
      color: AppColors.postPurple,
      fontSize: 14,
      fontWeight: FontWeight.w800,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final empty = details.isEmpty;
    return Material(
      color: AppColors.postDraftBg,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: EdgeInsets.fromLTRB(13, 12, 9, empty ? 12 : 9),
          child: empty ? _emptyContent() : _filledContent(),
        ),
      ),
    );
  }

  Widget _emptyContent() {
    return Row(
      children: [
        const Icon(Icons.playlist_add, size: 23, color: AppColors.postPurple),
        const SizedBox(width: 11),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title,
              SizedBox(height: 1),
              Text(
                'เวลาทำการ วิธีเดินทาง ช่องทางติดต่อ เคล็ดลับการเที่ยว',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(width: 7),
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.chevron_right,
              size: 18, color: AppColors.foreground),
        ),
      ],
    );
  }

  Widget _filledContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.playlist_add,
                size: 23, color: AppColors.postPurple),
            const SizedBox(width: 8),
            const Expanded(child: _title),
            Material(
              color: Colors.white,
              shape: const StadiumBorder(),
              child: InkWell(
                onTap: onOpen,
                customBorder: const StadiumBorder(),
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(13, 6, 8, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'แก้ไข',
                        style: TextStyle(
                          color: AppColors.foreground,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 1),
                      Icon(Icons.chevron_right,
                          size: 16, color: AppColors.foreground),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
          ),
          child: PostSpotDetailRows(details: details, onEdit: onEdit),
        ),
      ],
    );
  }
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, thickness: 1, color: AppColors.line);
}

/// Flutter has no dashed border, and this design leans on one: the attachment
/// chips and the "เพิ่มจุดต่อไป" button.
class PostDashedBorder extends CustomPainter {
  const PostDashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const _dash = 5.0, _gap = 4.0, _strokeWidth = 1.4;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
          RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;

    for (final metric in outline.computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        final end = start + _dash;
        canvas.drawPath(
            metric.extractPath(start, end.clamp(0, metric.length)), paint);
        start = end + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(PostDashedBorder old) =>
      old.color != color || old.radius != radius;
}
