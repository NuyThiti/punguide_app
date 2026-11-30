import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/router/app_router.dart';
import 'create_post_screen.dart';
import 'providers/photo_library_providers.dart';
import 'widgets/photo_library_picker_screen.dart';
import 'widgets/post_photo_review_screen.dart';

/// Our own picker, then the "New PunGuide" review screen — the photo-first
/// way into a PunGuide. Null when the traveller backs out of either.
typedef PunGuidePhotoFlow = Future<PostReviewChoice?> Function(
    BuildContext context, WidgetRef ref);

/// The picker-then-review flow, shared by the create sheet's "PunGuide" row
/// and the composer's own "เพิ่มจุดถัดไป". A provider so composer tests can
/// hand back a choice without driving two whole screens.
final punGuidePhotoFlowProvider =
    Provider<PunGuidePhotoFlow>((ref) => pickAndReviewPunGuidePhotos);

Future<PostReviewChoice?> pickAndReviewPunGuidePhotos(
    BuildContext context, WidgetRef ref) async {
  final files = await showPhotoLibraryPicker(
    context,
    source: ref.read(photoLibrarySourceProvider),
  );
  if (files == null || files.isEmpty || !context.mounted) return null;

  return showPostPhotoReviewScreen(
    context,
    picker: ImagePicker(),
    initialPhotos: files,
  );
}

/// The create sheet's "PunGuide" row: photo-first now, rather than a blank
/// composer. Our own picker (header, live preview, grid, "ต่อไป") opens
/// immediately: nothing picked (backed out, or access refused) leaves the
/// traveller exactly where they were. Picking anything moves on to the
/// review screen, whose own choice — AI or by hand — is already known
/// before the composer even opens.
Future<void> startPunGuidePost(BuildContext context, WidgetRef ref) async {
  final choice = await ref.read(punGuidePhotoFlowProvider)(context, ref);
  if (choice == null || !context.mounted) return;

  context.goNamed(
    AppRoute.createPost.name,
    extra: choice.useAi
        ? CreatePostRouteArgs(aiImport: choice.selection)
        : CreatePostRouteArgs(manualImport: choice.selection),
  );
}
