import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/api/pluno_api.dart';

/// Builds the PDF for a trip. A provider so tests can skip the font download
/// and the image fetches.
final tripPdfBuilderProvider =
    Provider<Future<Uint8List> Function(ApiTrip trip, String link)>(
  (ref) => buildTripPdf,
);

/// The file name a trip's PDF is shared as — the title, minus characters a
/// file system or a chat app would choke on.
String tripPdfFileName(String title) {
  final safe = title.trim().replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]+'), ' ');
  return '${safe.isEmpty ? 'PunGuide' : safe}.pdf';
}

/// One A4 document: the cover photo, the title and place, then each section
/// of a post (or each day's stops of a plan), with [link] at the foot of
/// every page so a printed copy still leads back to the trip.
///
/// Noto Sans Thai is fetched from Google Fonts (and cached by `printing`) —
/// the built-in PDF fonts carry no Thai at all. A photo that will not load is
/// left out rather than failing the whole file.
Future<Uint8List> buildTripPdf(ApiTrip trip, String link) async {
  final regular = await PdfGoogleFonts.notoSansThaiRegular();
  final bold = await PdfGoogleFonts.notoSansThaiBold();
  // Latin-only glyphs (an English place name, the URL) still read in Thai's
  // own font, but anything it lacks falls back here.
  final latin = await PdfGoogleFonts.notoSansRegular();

  Future<pw.ImageProvider?> image(String? url) async {
    if (url == null || url.isEmpty) return null;
    try {
      return await networkImage(url);
    } catch (_) {
      return null;
    }
  }

  final cover = await image(trip.coverImage?.urls.large ??
      trip.contents
          .expand((c) => c.images)
          .map((i) => i.urls?.large)
          .firstWhere((u) => u != null, orElse: () => null));

  final sectionImages = <String, pw.ImageProvider?>{};
  for (final content in trip.contents) {
    final url = content.images
        .where((i) => !i.unavailable)
        .map((i) => i.urls?.large)
        .firstWhere((u) => u != null, orElse: () => null);
    if (url != null && url != trip.coverImage?.urls.large) {
      sectionImages[url] = await image(url);
    }
  }

  const ink = PdfColor.fromInt(0xFF1F1D1A);
  const muted = PdfColor.fromInt(0xFF7A766F);
  const brand = PdfColor.fromInt(0xFF6C2BD9);

  final place = trip.destinationPlace?.name ?? trip.destination;
  final doc = pw.Document(title: trip.title, author: 'PunGuide');

  pw.Widget heading(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
        child: pw.Text(text,
            style: pw.TextStyle(
                font: bold, fontSize: 15, color: ink)),
      );

  pw.Widget body(String text) => pw.Text(text,
      style: const pw.TextStyle(fontSize: 11, color: ink, lineSpacing: 3));

  pw.Widget note(String text) => pw.Text(text,
      style: const pw.TextStyle(fontSize: 10, color: muted));

  final sections = <pw.Widget>[];
  for (final content in trip.contents) {
    final title = content.title.trim();
    if (title.isNotEmpty) sections.add(heading(title));
    final where = content.location?.name?.trim();
    if (where != null && where.isNotEmpty) {
      sections.add(note('สถานที่: $where'));
    }
    final url = content.images
        .where((i) => !i.unavailable)
        .map((i) => i.urls?.large)
        .firstWhere((u) => u != null, orElse: () => null);
    final picture = url == null ? null : sectionImages[url];
    if (picture != null) {
      sections.add(pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 8),
        child: pw.ClipRRect(
          horizontalRadius: 8,
          verticalRadius: 8,
          child: pw.Image(picture, height: 180, fit: pw.BoxFit.cover),
        ),
      ));
    }
    final text = content.content.trim();
    if (text.isNotEmpty) sections.add(body(text));
    final hack = content.tripHack?.trim();
    if (hack != null && hack.isNotEmpty) {
      sections.add(pw.Padding(
        padding: const pw.EdgeInsets.only(top: 6),
        child: note('ทริปแฮก: $hack'),
      ));
    }
  }

  for (final day in trip.days) {
    if (day.activities.isEmpty) continue;
    sections.add(heading('วันที่ ${day.dayNumber}'));
    for (final stop in day.activities) {
      final time = stop.time == null ? '' : '${stop.time}  ';
      sections.add(pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: body('$time${stop.title}'),
      ));
      final notes = stop.notes?.trim();
      if (notes != null && notes.isNotEmpty) {
        sections.add(pw.Padding(
          padding: const pw.EdgeInsets.only(left: 12, bottom: 4),
          child: note(notes),
        ));
      }
    }
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 30),
      theme: pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        fontFallback: [latin],
      ),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.UrlLink(
            destination: link,
            child: pw.Text(link,
                style: const pw.TextStyle(fontSize: 9, color: brand)),
          ),
          pw.Text('${context.pageNumber}/${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 9, color: muted)),
        ],
      ),
      build: (context) => [
        if (cover != null)
          pw.ClipRRect(
            horizontalRadius: 12,
            verticalRadius: 12,
            child: pw.Image(cover,
                height: 240, width: double.infinity, fit: pw.BoxFit.cover),
          ),
        pw.SizedBox(height: 16),
        pw.Text(trip.title,
            style: pw.TextStyle(font: bold, fontSize: 22, color: ink)),
        if (place.trim().isNotEmpty) ...[
          pw.SizedBox(height: 4),
          note(place),
        ],
        if (trip.description?.trim().isNotEmpty ?? false) ...[
          pw.SizedBox(height: 10),
          body(trip.description!.trim()),
        ],
        ...sections,
        pw.SizedBox(height: 24),
        pw.UrlLink(
          destination: link,
          child: pw.Text('ดูทริปนี้บน PunGuide',
              style: pw.TextStyle(font: bold, fontSize: 12, color: brand)),
        ),
      ],
    ),
  );
  return doc.save();
}
