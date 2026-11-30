import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

final Set<String> _registeredPromoViews = {};

Widget buildWebVideoEmbed({
  required String url,
  required bool isYouTube,
  required String aspect,
  Color accentColor = const Color(0xFFEF4444),
}) {
  final viewType =
      'promo-media-${isYouTube ? 'yt' : 'mp4'}-${url.hashCode.abs()}';

  if (!_registeredPromoViews.contains(viewType)) {
    _registeredPromoViews.add(viewType);
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
      if (isYouTube) {
        final videoId = extractYoutubeVideoId(url);
        final embedUrl = videoId != null
            ? 'https://www.youtube.com/embed/$videoId?autoplay=1&rel=0&playsinline=1'
            : url;
        final iframe = web.HTMLIFrameElement()
          ..src = embedUrl
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..allow =
              'accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture'
          ..allowFullscreen = true;
        return iframe;
      } else {
        final video = web.HTMLVideoElement()
          ..src = url
          ..controls = true
          ..autoplay = true
          ..loop = true
          ..setAttribute('playsinline', 'true')
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.objectFit = 'contain'
          ..style.backgroundColor = '#0F172A';
        return video;
      }
    });
  }

  return ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: Container(
      color: const Color(0xFF0F172A),
      child: HtmlElementView(viewType: viewType),
    ),
  );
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
