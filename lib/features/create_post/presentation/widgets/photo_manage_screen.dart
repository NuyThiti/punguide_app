import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/cover_image.dart';
import '../../../../shared/widgets/full_image_viewer.dart';
import '../../data/photo_zoom_cropper.dart';
import 'post_block.dart' show PostDashedBorder;
import 'post_photo_review_screen.dart' show PhotoZoomRow, photoFrameAspect;

/// What "จัดการรูป" hands back to the composer. Nothing is applied while the
/// screen is open — the composer applies all of it at once, or nothing if
/// the traveller backed out (a null result).
class PhotoManageResult {
  const PhotoManageResult({
    required this.paths,
    this.replaced = const {},
    this.cover,
    this.addMore = false,
    this.moving = const [],
  });

  /// The item's photos in order, after deletions — a zoomed photo already
  /// under its cropped path.
  final List<String> paths;

  /// Original path → the cropped file that took its place.
  final Map<String, String> replaced;

  /// The photo marked "ตั้งเป็นรูปปก" here, if the traveller picked one.
  final String? cover;

  /// The dashed tile: save what was done, then open the photo picker.
  final bool addMore;

  /// "ย้ายรูป": save what was done, then move these photos elsewhere.
  final List<String> moving;
}

/// "จัดการรูป (N)" — every photo of one item: a large preview with zoom, a
/// grid underneath to pick which one is previewed or tick several, and a bar
/// that turns from ยกเลิก/บันทึก into ลบรูป/ย้ายรูป while any are ticked.
Future<PhotoManageResult?> showPhotoManageScreen(
  BuildContext context, {
  required List<String> paths,
  String? coverPath,
  bool canSetCover = true,
  Set<String> unavailable = const {},
  int initialIndex = 0,
}) =>
    Navigator.of(context).push<PhotoManageResult>(
      MaterialPageRoute(
        builder: (_) => _PhotoManagePage(
          paths: paths,
          coverPath: coverPath,
          canSetCover: canSetCover,
          unavailable: unavailable,
          initialIndex: initialIndex,
        ),
      ),
    );

class _PhotoManagePage extends StatefulWidget {
  const _PhotoManagePage({
    required this.paths,
    required this.coverPath,
    required this.canSetCover,
    required this.unavailable,
    required this.initialIndex,
  });

  final List<String> paths;
  final String? coverPath;
  final bool canSetCover;
  final Set<String> unavailable;
  final int initialIndex;

  @override
  State<_PhotoManagePage> createState() => _PhotoManagePageState();
}

class _PhotoManagePageState extends State<_PhotoManagePage> {
  late final List<String> _paths = List.of(widget.paths);
  late int _focus = widget.initialIndex
      .clamp(0, widget.paths.isEmpty ? 0 : widget.paths.length - 1);
  late String? _cover = widget.coverPath;
  final Map<String, double> _zooms = {};
  final Set<String> _selected = {};
  bool _saving = false;

  String? get _focused => _paths.isEmpty ? null : _paths[_focus];

  double get _zoom => _zooms[_focused] ?? 1;

  void _toggle(String path) => setState(() {
        if (!_selected.remove(path)) _selected.add(path);
      });

  void _deleteSelected() => setState(() {
        final focused = _focused;
        _paths.removeWhere(_selected.contains);
        for (final path in _selected) {
          _zooms.remove(path);
        }
        if (_selected.contains(_cover)) _cover = null;
        _selected.clear();
        final kept = focused == null ? -1 : _paths.indexOf(focused);
        _focus = kept >= 0 ? kept : 0;
      });

  /// Bakes every zoom into its own file, then pops with the lot.
  Future<void> _finish(
      {bool addMore = false, List<String> moving = const []}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final replaced = <String, String>{};
    for (final path in _paths) {
      final zoom = _zooms[path] ?? 1;
      if (zoom <= 1.001 || widget.unavailable.contains(path)) continue;
      try {
        replaced[path] =
            await cropToZoom(path, frameAspect: photoFrameAspect, zoom: zoom);
      } catch (_) {
        // Remote or undecodable — the photo stays as it was.
      }
    }
    if (!mounted) return;
    String swap(String path) => replaced[path] ?? path;
    Navigator.of(context).pop(PhotoManageResult(
      paths: _paths.map(swap).toList(),
      replaced: replaced,
      cover: _cover == null ||
              _cover == widget.coverPath ||
              !_paths.contains(_cover)
          ? null
          : swap(_cover!),
      addMore: addMore,
      moving: moving.map(swap).toList(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focused;
    final selecting = _selected.isNotEmpty;
    return Scaffold(
      backgroundColor: AppColors.screen,
      body: Column(
        children: [
          _ManageHeader(
            count: _paths.length,
            onBack: () => Navigator.of(context).pop(),
          ),
          ColoredBox(
            color: Colors.black,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              // Full width on a phone; never more than about half the screen
              // tall, so the grid always keeps room. The frame itself stays
              // the crop's shape either way.
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.42),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: photoFrameAspect,
                    child: focused == null
                        ? const SizedBox.shrink()
                        : _Preview(
                            path: focused,
                            zoom: _zoom,
                            unavailable: widget.unavailable.contains(focused),
                            isCover: focused == _cover,
                            onSetCover: widget.canSetCover
                                ? () => setState(() => _cover = focused)
                                : null,
                          ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: PhotoZoomRow(
              zoom: _zoom,
              onZoomChanged: focused == null
                  ? (_) {}
                  : (value) => setState(() => _zooms[focused] = value),
              onReset: () => setState(() => _zooms.remove(focused)),
              onFullScreen: () {
                if (_paths.isEmpty) return;
                showFullImages(context, urls: _paths, initialIndex: _focus);
              },
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
              ),
              itemCount: _paths.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _AddTile(
                    onTap: _saving ? null : () => _finish(addMore: true),
                  );
                }
                final path = _paths[index - 1];
                return _GridPhoto(
                  key: ValueKey('photo-manage-tile-$index'),
                  path: path,
                  unavailable: widget.unavailable.contains(path),
                  focused: index - 1 == _focus,
                  selected: _selected.contains(path),
                  index: index,
                  onTap: () => setState(() => _focus = index - 1),
                  onToggle: () => _toggle(path),
                );
              },
            ),
          ),
          _ManageBar(
            selected: _selected.length,
            busy: _saving,
            onCancel: () => Navigator.of(context).pop(),
            onSave: () => _finish(),
            onDelete: selecting ? _deleteSelected : null,
            onMove: selecting
                ? () =>
                    _finish(moving: _paths.where(_selected.contains).toList())
                : null,
          ),
        ],
      ),
    );
  }
}

class _ManageHeader extends StatelessWidget {
  const _ManageHeader({required this.count, required this.onBack});

  final int count;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.postHeader,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: 'ย้อนกลับ',
                    child: Material(
                      color: Colors.black,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: onBack,
                        customBorder: const CircleBorder(),
                        child: const SizedBox.square(
                          dimension: 44,
                          child: Icon(Icons.chevron_left,
                              color: Colors.white, size: 28),
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  'จัดการรูป ($count)',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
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

/// The previewed photo, letterboxed on black and scaled by its zoom, with
/// "ตั้งเป็นรูปปก" at the bottom.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.path,
    required this.zoom,
    required this.unavailable,
    required this.isCover,
    required this.onSetCover,
  });

  final String path;
  final double zoom;
  final bool unavailable;
  final bool isCover;
  final VoidCallback? onSetCover;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (unavailable)
            const Center(
              child: Text('รูปนี้ไม่พร้อมใช้งาน',
                  style: TextStyle(color: Colors.white70)),
            )
          else
            Transform.scale(
              scale: zoom,
              child: CoverImage(source: path, fit: BoxFit.contain),
            ),
          if (onSetCover != null && !unavailable)
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Center(
                child: Semantics(
                  selected: isCover,
                  child: Material(
                    color: AppColors.postPurple,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      onTap: isCover ? null : onSetCover,
                      customBorder: const StadiumBorder(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isCover) ...[
                              const Icon(Icons.check_circle,
                                  color: Colors.white, size: 16),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              isCover ? 'รูปปก' : 'ตั้งเป็นรูปปก',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'เพิ่มรูป',
      child: InkWell(
        onTap: onTap,
        child: CustomPaint(
          painter:
              const PostDashedBorder(color: AppColors.postPurple, radius: 0),
          child: Center(
            child: SvgPicture.asset(
              'assets/icons/add_photo_alternate.svg',
              width: 40,
              height: 40,
            ),
          ),
        ),
      ),
    );
  }
}

/// One grid photo: tap it to preview, tap its ring to tick it.
class _GridPhoto extends StatelessWidget {
  const _GridPhoto({
    super.key,
    required this.path,
    required this.unavailable,
    required this.focused,
    required this.selected,
    required this.index,
    required this.onTap,
    required this.onToggle,
  });

  final String path;
  final bool unavailable, focused, selected;
  final int index;
  final VoidCallback onTap, onToggle;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          unavailable
              ? const ColoredBox(
                  color: AppColors.line,
                  child: Icon(Icons.image_not_supported_outlined,
                      color: AppColors.muted),
                )
              : CoverImage(source: path),
          if (selected) ColoredBox(color: Colors.white.withValues(alpha: 0.35)),
          if (focused)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.postPurple, width: 3),
              ),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: Semantics(
              checked: selected,
              label: 'เลือกรูปที่ $index',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.25),
                      border: Border.all(
                        color: selected ? AppColors.postPurple : Colors.white,
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(Icons.check,
                            size: 18, color: AppColors.foreground)
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ยกเลิก / บันทึก — or, while any photo is ticked, ลบรูป (n) / ย้ายรูป.
class _ManageBar extends StatelessWidget {
  const _ManageBar({
    required this.selected,
    required this.busy,
    required this.onCancel,
    required this.onSave,
    required this.onDelete,
    required this.onMove,
  });

  final int selected;
  final bool busy;
  final VoidCallback onCancel, onSave;
  final VoidCallback? onDelete, onMove;

  static const _deleteBg = Color(0xFFFFE5E5);
  static const _deleteFg = Color(0xFFE5484D);

  @override
  Widget build(BuildContext context) {
    final Widget left, right;
    if (selected > 0) {
      left = _BarButton(
        background: _deleteBg,
        onTap: onDelete,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset('assets/icons/delete.svg', height: 22),
            const SizedBox(width: 10),
            Flexible(
              child: Text('ลบรูป ($selected)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: _deleteFg,
                      fontSize: 17,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
      right = _BarButton(
        background: AppColors.createBg,
        onTap: busy ? null : onMove,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.drive_file_move_outline,
                color: AppColors.foreground, size: 22),
            SizedBox(width: 10),
            Flexible(
              child: Text('ย้ายรูป',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: AppColors.foreground,
                      fontSize: 17,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
    } else {
      left = _BarButton(
        background: AppColors.screen,
        border: const Color(0xFFEAE4D8),
        onTap: onCancel,
        child: const Text('ยกเลิก',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: AppColors.muted,
                fontSize: 17,
                fontWeight: FontWeight.w700)),
      );
      right = _BarButton(
        background: AppColors.foreground,
        onTap: busy ? null : onSave,
        child: busy
            ? const Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                ),
              )
            : const Text('บันทึก',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700)),
      );
    }
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 20, 16, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: AppColors.screen,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.background,
    required this.onTap,
    required this.child,
    this.border,
  });

  final Color background;
  final Color? border;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      shape: StadiumBorder(
        side: border == null ? BorderSide.none : BorderSide(color: border!),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(height: 54, child: Center(child: child)),
      ),
    );
  }
}
