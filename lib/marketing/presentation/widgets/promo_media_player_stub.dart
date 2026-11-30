import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

Widget buildWebVideoEmbed({
  required String url,
  required bool isYouTube,
  required String aspect,
  Color accentColor = const Color(0xFFEF4444),
}) {
  final thumbUrl = isYouTube ? _youtubeThumb(url) : null;
  return Container(
    decoration: BoxDecoration(
      color: const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: accentColor.withValues(alpha: 0.4)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (thumbUrl != null)
          Image.network(
            thumbUrl,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        Container(color: Colors.black.withValues(alpha: 0.45)),
        ElevatedButton.icon(
          onPressed: () async {
            final uri = Uri.tryParse(url);
            if (uri != null) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: accentColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          icon: const Icon(Icons.play_arrow_rounded, size: 24),
          label: Text(
            isYouTube ? 'ASSISTIR VÍDEO NO YOUTUBE' : 'ASSISTIR VÍDEO',
            style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}

String? _youtubeThumb(String url) {
  final id = extractYoutubeVideoId(url);
  if (id == null) return null;
  return 'https://img.youtube.com/vi/$id/hqdefault.jpg';
}

String? extractYoutubeVideoId(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
    return uri.pathSegments.first;
  }
  if (uri.queryParameters.containsKey('v')) {
    return uri.queryParameters['v'];
  }
  if (uri.pathSegments.contains('shorts')) {
    final idx = uri.pathSegments.indexOf('shorts');
    if (idx + 1 < uri.pathSegments.length) return uri.pathSegments[idx + 1];
  }
  if (uri.pathSegments.contains('embed')) {
    final idx = uri.pathSegments.indexOf('embed');
    if (idx + 1 < uri.pathSegments.length) return uri.pathSegments[idx + 1];
  }
  return null;
}
