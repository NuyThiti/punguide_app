import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../create_post/presentation/widgets/composer_sheet.dart';
import '../share_trip.dart';

/// The แชร์ sheet: one "แชร์ไปแอปอื่น" row of copy link, LINE, Instagram, X
/// and อื่น ๆ. [url] is the server-made share link; [title] rides along where
/// the target app takes text.
///
/// Every button closes the sheet first, so its snackbar lands on the screen
/// rather than behind the sheet's barrier.
Future<void> showShareSheet(
  BuildContext context,
  WidgetRef ref, {
  required String url,
  required String title,
  Rect? anchor,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final name = title.trim();
  // Title above the link: the URL still unfurls into a preview in LINE.
  final message = name.isEmpty ? url : '$name\n$url';

  void snack(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));

  Future<void> copy() async {
    await Clipboard.setData(ClipboardData(text: url));
    snack('คัดลอกลิงก์แล้ว');
  }

  Future<void> open(Uri uri, String app) async {
    bool opened;
    try {
      opened = await ref.read(externalUrlLauncherProvider)(uri);
    } catch (_) {
      opened = false;
    }
    if (!opened) snack('เปิด $app ไม่สำเร็จ');
  }

  Future<void> line() => open(
        Uri.parse('https://line.me/R/share')
            .replace(queryParameters: {'text': message}),
        'LINE',
      );

  // Instagram has no share-a-link URL: the link goes on the clipboard and the
  // app opens, ready to paste into a story or a DM.
  Future<void> instagram() async {
    await Clipboard.setData(ClipboardData(text: url));
    bool opened;
    try {
      final launch = ref.read(externalUrlLauncherProvider);
      opened = await launch(Uri.parse('instagram://app')) ||
          await launch(Uri.parse('https://www.instagram.com/'));
    } catch (_) {
      opened = false;
    }
    snack(opened
        ? 'คัดลอกลิงก์แล้ว วางใน Instagram ได้เลย'
        : 'คัดลอกลิงก์แล้ว แต่เปิด Instagram ไม่สำเร็จ');
  }

  Future<void> x() => open(
        Uri.parse('https://x.com/intent/post').replace(queryParameters: {
          if (name.isNotEmpty) 'text': name,
          'url': url,
        }),
        'X',
      );

  Future<void> more() async {
    try {
      await ref.read(shareSheetProvider)(
        ShareParams(
          // Text rather than `uri`: share_plus takes one or the other, and a
          // URL inside the text still unfurls while keeping the name above.
          text: message,
          subject: name.isEmpty ? null : name,
          sharePositionOrigin: anchor,
        ),
      );
    } catch (_) {
      snack('เปิดหน้าแชร์ไม่สำเร็จ');
    }
  }

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (sheetContext) {
      VoidCallback then(Future<void> Function() action) => () {
            Navigator.of(sheetContext).pop();
            action();
          };

      return ComposerSheet(
        title: 'แชร์',
        onClose: () => Navigator.of(sheetContext).pop(),
        child: ShareTargetsRow(
          onCopy: then(copy),
          onLine: then(line),
          onInstagram: then(instagram),
          onX: then(x),
          onMore: then(more),
        ),
      );
    },
  );
}

/// "แชร์ไปแอปอื่น" and its five round targets, evenly spread.
class ShareTargetsRow extends StatelessWidget {
  const ShareTargetsRow({
    super.key,
    required this.onCopy,
    required this.onLine,
    required this.onInstagram,
    required this.onX,
    required this.onMore,
  });

  final VoidCallback onCopy;
  final VoidCallback onLine;
  final VoidCallback onInstagram;
  final VoidCallback onX;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'แชร์ไปแอปอื่น',
          style: TextStyle(
            color: AppColors.cardFacts,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ShareTarget(
              label: 'คัดลอกลิงก์',
              onTap: onCopy,
              icon: _well(SvgPicture.asset(
                'assets/icons/share_copy_link.svg',
                width: 18,
                height: 21,
              )),
            ),
            _ShareTarget(
              label: 'LINE',
              onTap: onLine,
              icon: SvgPicture.asset('assets/icons/share_line.svg',
                  width: 48, height: 48),
            ),
            _ShareTarget(
              label: 'Instagram',
              onTap: onInstagram,
              icon: ClipOval(
                child: Image.asset('assets/images/share_instagram.png',
                    width: 48, height: 48, fit: BoxFit.cover),
              ),
            ),
            _ShareTarget(
              label: 'X',
              onTap: onX,
              icon: SvgPicture.asset('assets/icons/share_x.svg',
                  width: 48, height: 48),
            ),
            _ShareTarget(
              label: 'อื่น ๆ',
              onTap: onMore,
              icon: _well(const Icon(Icons.more_vert,
                  size: 24, color: AppColors.postHeader)),
            ),
          ],
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  static Widget _well(Widget child) => Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.optionIconBg,
          shape: BoxShape.circle,
        ),
        child: child,
      );
}

class _ShareTarget extends StatelessWidget {
  const _ShareTarget({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.cardFacts,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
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
