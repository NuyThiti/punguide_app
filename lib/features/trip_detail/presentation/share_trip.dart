import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_providers.dart';
import '../../../core/api/pluno_api.dart';
import 'widgets/share_sheet.dart';

/// Hands a message to the platform share sheet. A provider so tests can see
/// what would have been shared without a real sheet opening.
final shareSheetProvider = Provider<Future<void> Function(ShareParams)>(
  (ref) => (params) async {
    await SharePlus.instance.share(params);
  },
);

/// The web app, where links for people without the app land. Override with
/// `--dart-define=PUNGUIDE_WEB_BASE_URL=https://…`.
const webBaseUrl = String.fromEnvironment(
  'PUNGUIDE_WEB_BASE_URL',
  defaultValue: 'https://paigun-punguide.vercel.app',
);

/// The web's public, read-only page for any trip (`/view/trip/:id`, no login).
/// What a visitor shares: `POST /trips/:id/share` is owner-only.
String publicTripUrl(String tripId) =>
    '$webBaseUrl/view/trip/${Uri.encodeComponent(tripId)}';

/// Opens a URL in another app (LINE, X, Instagram). Resolves false when no
/// app or browser took it. A provider so tests can see the URL instead.
final externalUrlLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Opens (or reuses) the trip's share link, then offers it on the in-app
/// แชร์ sheet: copy, LINE, Instagram, X, or อื่น ๆ for the platform sheet.
///
/// Owner-only: `POST /trips/:id/share` checks ownership, and is idempotent
/// while a link is live, so sharing twice hands out the same URL. The link is
/// used exactly as the server built it — its base is server configuration.
/// The link is made before the sheet opens, so a failure is one snackbar
/// rather than a sheet whose every button fails.
///
/// [owned] false (a visitor) skips the API and shares [publicTripUrl].
///
/// [origin] anchors the platform sheet's popover on iPad; pass the tapped
/// widget's context when there is one.
Future<void> shareTripLink(
  BuildContext context,
  WidgetRef ref, {
  required String tripId,
  required String title,
  BuildContext? origin,
  bool owned = true,
}) async {
  final box = (origin ?? context).findRenderObject() as RenderBox?;
  final anchor = box != null && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;

  // A visitor can't mint a link, so they share the public page instead.
  if (!owned) {
    await showShareSheet(
      context,
      ref,
      url: publicTripUrl(tripId),
      title: title,
      anchor: anchor,
    );
    return;
  }

  final messenger = ScaffoldMessenger.of(context);

  final TripShare share;
  try {
    final api = await ref.read(plunoApiProvider.future);
    share = await api.share.create(tripId);
  } on ApiException catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          error.statusCode == 401
              ? 'เข้าสู่ระบบก่อน จึงจะแชร์ได้'
              : 'สร้างลิงก์แชร์ไม่สำเร็จ ลองอีกครั้ง',
        ),
      ),
    );
    return;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('สร้างลิงก์แชร์ไม่สำเร็จ ลองอีกครั้ง')),
    );
    return;
  }
  if (!context.mounted) return;

  await showShareSheet(
    context,
    ref,
    url: share.shareUrl,
    title: title,
    anchor: anchor,
  );
}
