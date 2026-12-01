import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';

/// A bare "+" — opens the menu between "เพิ่มเนื้อหา" (another item under
/// this spot) and "เพิ่มจุดถัดไป" (a whole new spot), rather than doing
/// either one itself.
class AddMenuButton extends StatelessWidget {
  const AddMenuButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // A filled circle, same height as the two pills beside it on the bar —
    // a dashed square read as an empty placeholder next to them.
    return SizedBox(
      height: 52,
      width: 52,
      child: Material(
        color: AppColors.postPurpleSoft,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Center(
            child: Semantics(
              label: 'เพิ่ม',
              child: SvgPicture.asset('assets/icons/category.svg',
                  width: 24, height: 24),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bar pinned to the bottom: add another spot, keep it for later, or
/// share it now.
class PostActionBar extends StatelessWidget {
  const PostActionBar({
    super.key,
    required this.onAddSpot,
    this.onSaveDraft,
    required this.onShare,
    this.canSaveDraft = false,
    required this.canShare,
    required this.busy,
  });

  /// Null hides the "+" — the same spot-must-have-something condition the
  /// button has always used, decided by the caller.
  final VoidCallback? onAddSpot;

  /// Null hides "Save Draft" — the composer asks on the way out instead.
  final VoidCallback? onSaveDraft;
  final VoidCallback onShare;

  /// Nothing worth keeping yet — same condition as [canShare], so an empty
  /// composer can't save a blank draft either.
  final bool canSaveDraft;

  /// Nothing worth sharing yet — the action greys out rather than
  /// disappearing, so its place on the bar stays predictable.
  final bool canShare;

  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.screen,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          if (onAddSpot != null) ...[
            AddMenuButton(onTap: onAddSpot!),
            const SizedBox(width: 12),
          ],
          if (onSaveDraft != null) ...[
            Expanded(
              flex: 4,
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: busy || !canSaveDraft ? null : onSaveDraft,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.postDraftBg,
                    foregroundColor: AppColors.foreground,
                    disabledBackgroundColor: AppColors.postDraftBg,
                    disabledForegroundColor: AppColors.muted,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26)),
                  ),
                  child: const Text(
                    'Save Draft',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            flex: 5,
            child: SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: canShare ? onShare : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.sheetConfirm,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.postPurpleSoft,
                  disabledForegroundColor: AppColors.sheetConfirm,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26)),
                ),
                child: const Text(
                  'Next',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "บันทึกฉบับร่าง?" — what leaving the composer asks once there is
/// something to keep. Pops `true` for บันทึกร่าง, `false` for ยกเลิก (leave
/// without saving); tapping outside pops nothing and the traveller stays.
class SaveDraftDialog extends StatelessWidget {
  const SaveDraftDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.screen,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'บันทึกฉบับร่าง?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.foreground,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'เก็บทริปนี้ไว้ แล้วกลับมาแก้ไขต่อภายหลัง',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _DialogPill(
                    label: 'ยกเลิก',
                    background: AppColors.postPurpleWell,
                    foreground: AppColors.postPurple,
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _DialogPill(
                    label: 'บันทึกร่าง',
                    background: AppColors.postPurple,
                    foreground: Colors.white,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "เพิ่มสถานที่ก่อนไหม?" — asked when photos go to the assistant with no
/// place yet. Pops `true` for เพิ่มสถานที่ (open the picker), `false` for
/// ข้ามไปก่อน (go on without one); tapping outside pops nothing and the
/// traveller stays on the page.
class AddLocationDialog extends StatelessWidget {
  const AddLocationDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.screen,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: AppColors.postPurpleWell,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.location_on,
                  color: AppColors.postPurple, size: 28),
            ),
            const SizedBox(height: 14),
            const Text(
              'เพิ่มสถานที่ก่อนไหม?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.foreground,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'บอกเราว่ารูปเหล่านี้ถ่ายที่ไหน\nAI จะเขียนโพสได้ตรงขึ้น และคนอื่นตามไปเที่ยวได้',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _DialogPill(
                    label: 'ข้ามไปก่อน',
                    background: AppColors.postPurpleWell,
                    foreground: AppColors.postPurple,
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _DialogPill(
                    label: 'เพิ่มสถานที่',
                    background: AppColors.postPurple,
                    foreground: Colors.white,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogPill extends StatelessWidget {
  const _DialogPill({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final Color background, foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 50,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
