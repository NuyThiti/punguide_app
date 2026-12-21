import 'package:flutter/material.dart';

import '../../../../shared/widgets/cover_image.dart';
import '../../../../core/api/pluno_api.dart';

class DestinationCard extends StatelessWidget {
  const DestinationCard({
    super.key,
    required this.destination,
    required this.onTap,
  });

  final PopularDestination destination;
  final VoidCallback onTap;

  /// A wide, shallow plate — the rail reads as a row of places, not a row of
  /// thumbnails, and two of them plus the edge of a third fill the frame.
  static const double width = 154;
  static const double height = 62;

  /// The gap between two plates, and the rail's own margin.
  static const double gap = 8;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // `large` rather than the thumbnail the API suggests: this
              // plate is 154pt wide, which is 462px on a 3x phone, and a
              // thumbnail blurs at that size.
              if (destination.coverImage?.urls.large case final image?
                  when image.isNotEmpty)
                CoverImage(source: image, fit: BoxFit.cover)
              else
                const ColoredBox(color: Color(0xFFE6E2DC)),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.35, 1],
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.62),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    destination.destination,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      // Down from the 20 this was drawn at: halved, then
                      // taken back up 30% because 10 read too small.
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
