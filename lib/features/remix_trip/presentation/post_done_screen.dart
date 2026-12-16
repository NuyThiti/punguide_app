import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_providers.dart';
import '../../../core/api/pluno_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../trip_detail/presentation/share_trip.dart';
import '../../trip_detail/presentation/trip_pdf.dart';
import '../../trip_detail/presentation/widgets/share_sheet.dart';
import '../../trips/presentation/providers/trip_providers.dart';

/// Why this page is showing — each reads the same layout with its own
/// subtitle.
enum PostDoneReason {
  /// Straight out of the composer, this post's own first publish.
  published('บันทึกโพสต์เรียบร้อยแล้ว'),

  /// A remix just copied someone else's plan into one of the traveller's own.
  remix('Remix ลงทริปของคุณสำเร็จแล้ว');

  const PostDoneReason(this.subtitle);

  final String subtitle;
}

/// "PunGuide Done!" — the page a post or a remix lands on right after it
/// succeeds, before handing the traveller off to what it just created.
/// Figma 2616-46598.
class PostDoneScreen extends ConsumerStatefulWidget {
  const PostDoneScreen({
    super.key,
    required this.tripId,
    this.reason = PostDoneReason.published,
  });

  /// The trip the post or remix just created — "ดูทริปของฉัน" opens it for
  /// editing.
  final String tripId;

  final PostDoneReason reason;

  @override
  ConsumerState<PostDoneScreen> createState() => _PostDoneScreenState();
}

/// The share row's four targets.
enum _ShareTarget { copy, line, pdf, more }

class _PostDoneScreenState extends ConsumerState<PostDoneScreen> {
  /// The trip's share link, minted once (`POST /trips/:id/share` is
  /// idempotent anyway) and reused by every button. Cleared on failure so
  /// the next tap tries again.
  Future<String>? _link;

  /// The button whose work is still running — it shows a spinner, and every
  /// button ignores taps until it is done.
  _ShareTarget? _busy;

  Future<String> _shareLink() => _link ??= () async {
        final api = await ref.read(plunoApiProvider.future);
        return (await api.share.create(widget.tripId)).shareUrl;
      }();

  Rect? _anchor(BuildContext origin) {
    final box = origin.findRenderObject() as RenderBox?;
    return box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  Future<void> _share(_ShareTarget target, BuildContext origin) async {
    if (_busy != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final anchor = _anchor(origin);
    setState(() => _busy = target);
    try {
      final String url;
      try {
        url = await _shareLink();
      } catch (error) {
        _link = null;
        messenger.showSnackBar(SnackBar(
          content: Text(error is ApiException && error.statusCode == 401
              ? 'เข้าสู่ระบบก่อน จึงจะแชร์ได้'
              : 'สร้างลิงก์แชร์ไม่สำเร็จ ลองอีกครั้ง'),
        ));
        return;
      }
      // The title rides along above the link, but a trip that will not load
      // still shares — the link alone is enough.
      ApiTrip? trip;
      try {
        trip = await ref.read(apiTripProvider(widget.tripId).future);
      } catch (_) {}
      if (!mounted) return;
      final actions = ShareActions(
        ref: ref,
        messenger: messenger,
        url: url,
        title: trip?.title ?? '',
        anchor: anchor,
      );
      switch (target) {
        case _ShareTarget.copy:
          await actions.copy();
        case _ShareTarget.line:
          await actions.line();
        case _ShareTarget.more:
          await actions.more();
        case _ShareTarget.pdf:
          await _sharePdf(trip, url, messenger, anchor);
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Builds the trip into a PDF and hands the file to the platform sheet —
  /// save to Files, print, or send it on.
  Future<void> _sharePdf(
    ApiTrip? trip,
    String url,
    ScaffoldMessengerState messenger,
    Rect? anchor,
  ) async {
    void failed() => messenger.showSnackBar(
        const SnackBar(content: Text('สร้าง PDF ไม่สำเร็จ ลองอีกครั้ง')));
    if (trip == null) return failed();
    try {
      final bytes = await ref.read(tripPdfBuilderProvider)(trip, url);
      final name = tripPdfFileName(trip.title);
      await ref.read(shareSheetProvider)(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/pdf', name: name)
          ],
          fileNameOverrides: [name],
          subject: trip.title,
          sharePositionOrigin: anchor,
        ),
      );
    } catch (_) {
      failed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reason = widget.reason;
    return Scaffold(
      backgroundColor: AppColors.screen,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
          child: Column(
            children: [
              const Spacer(flex: 3),
              const _DoneHero(),
              const SizedBox(height: 28),
              const Text(
                'PunGuide Done!',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: AppColors.foreground,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                reason.subtitle,
                style: const TextStyle(fontSize: 14, color: AppColors.muted),
              ),
              const Spacer(flex: 4),
              _ShareRow(busy: _busy, onShare: _share),
              const Spacer(flex: 3),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.postDraftBg,
                          foregroundColor: AppColors.foreground,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26)),
                        ),
                        child: const Text(
                          'ปิด',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: () => context.goNamed(
                          AppRoute.tripDetail.name,
                          params: {'tripId': widget.tripId},
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.postShare,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26)),
                        ),
                        child: const Text(
                          'ดูทริปของฉัน',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The traveller illustration — pins, a dashed route and a hot air balloon
/// behind the pair reading their map.
class _DoneHero extends StatelessWidget {
  const _DoneHero();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/post_done_hero.png',
      width: 280,
    );
  }
}

/// คัดลอกลิงก์ / LINE / PDF / อื่น ๆ — one row, four equal slots.
class _ShareRow extends StatelessWidget {
  const _ShareRow({required this.busy, required this.onShare});

  final _ShareTarget? busy;
  final void Function(_ShareTarget target, BuildContext origin) onShare;

  @override
  Widget build(BuildContext context) {
    _ShareAction action(
      _ShareTarget target, {
      required String label,
      Color? background,
      Color spinner = AppColors.foreground,
      required Widget icon,
    }) =>
        _ShareAction(
          label: label,
          background: background,
          busy: busy == target,
          spinner: spinner,
          icon: icon,
          onTap: (origin) => onShare(target, origin),
        );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        action(
          _ShareTarget.copy,
          label: 'คัดลอกลิงก์',
          background: AppColors.postDraftBg,
          icon: SvgPicture.asset(
            'assets/icons/share_copy_link.svg',
            width: 19,
            height: 22,
          ),
        ),
        action(
          _ShareTarget.line,
          label: 'LINE',
          // The mark already carries its own green circle — no background
          // of our own behind it.
          icon: Image.asset(
            'assets/images/share_line.png',
            width: 56,
            height: 56,
          ),
        ),
        action(
          _ShareTarget.pdf,
          label: 'PDF',
          background: const Color(0xFFE2402F),
          spinner: Colors.white,
          // Stand-in until the real PDF mark is dropped in — see the share
          // icons tracked for this screen.
          icon: const Icon(Icons.picture_as_pdf, size: 20, color: Colors.white),
        ),
        action(
          _ShareTarget.more,
          label: 'อื่น ๆ',
          background: AppColors.postDraftBg,
          icon: const Icon(Icons.more_horiz,
              size: 22, color: AppColors.foreground),
        ),
      ],
    );
  }
}

class _ShareAction extends StatelessWidget {
  const _ShareAction({
    required this.label,
    this.background,
    required this.busy,
    required this.spinner,
    required this.icon,
    required this.onTap,
  });

  final String label;

  /// Null when [icon] is already a full badge of its own (the LINE mark
  /// carries its own circle) — a second circle behind it would double up.
  final Color? background;
  final bool busy;
  final Color spinner;
  final Widget icon;

  /// Gets the tapped circle's context, so the iPad share popover points at it.
  final void Function(BuildContext origin) onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: background ?? Colors.transparent,
          shape: const CircleBorder(),
          child: Builder(
            builder: (origin) => InkWell(
              onTap: () => onTap(origin),
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 56,
                height: 56,
                child: Center(
                  child: busy
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: spinner),
                        )
                      : icon,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(color: AppColors.foreground, fontSize: 12),
        ),
      ],
    );
  }
}
