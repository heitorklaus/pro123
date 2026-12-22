import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Validador central de uploads para todo o TAOS CRM:
/// - Aceita exclusivamente PDF ou Imagens (JPG, JPEG, PNG, WEBP)
/// - Limite máximo de 5 MB por arquivo
class FileUploadGuard {
  const FileUploadGuard._();

  static const int maxFileBytes = 5 * 1024 * 1024; // 5 MB
  static const double maxFileMb = 5.0;
  static const int maxVideoBytes = 80 * 1024 * 1024; // 80 MB
  static const double maxVideoMb = 80.0;

  static const List<String> allowedPdfAndImageExtensions = [
    'pdf',
    'png',
    'jpg',
    'jpeg',
    'webp',
  ];

  static const List<String> allowedImageExtensions = [
    'png',
    'jpg',
    'jpeg',
    'webp',
  ];

  static const List<String> allowedVisitExtensions = [
    'pdf',
    'png',
    'jpg',
    'jpeg',
    'webp',
    'zip',
  ];

  static const List<String> allowedVideoExtensions = [
    'mp4',
    'mov',
    'avi',
    'mkv',
    'webm',
  ];

  static String extractExtension(String fileName, [String? explicitExt]) {
    final cleanExplicit = (explicitExt ?? '').replaceAll('.', '').trim().toLowerCase();
    if (cleanExplicit.isNotEmpty) return cleanExplicit;
    final parts = fileName.trim().toLowerCase().split('.');
    return parts.length > 1 ? parts.last.trim() : '';
  }

  static bool isAllowedExtension(
    String ext, {
    bool imagesOnly = false,
    bool allowZip = false,
    bool allowVideo = false,
  }) {
    final clean = ext.replaceAll('.', '').trim().toLowerCase();
    if (imagesOnly) return allowedImageExtensions.contains(clean);
    if (allowVideo && allowedVideoExtensions.contains(clean)) return true;
    final list = allowZip ? allowedVisitExtensions : allowedPdfAndImageExtensions;
    return list.contains(clean);
  }

  static bool validateFile(
    BuildContext context, {
    required String fileName,
    required Uint8List bytes,
    String? extension,
    bool imagesOnly = false,
    bool allowZip = false,
    bool allowVideo = false,
  }) {
    final ext = extractExtension(fileName, extension);
    if (!isAllowedExtension(ext, imagesOnly: imagesOnly, allowZip: allowZip, allowVideo: allowVideo)) {
      _showError(
        context,
        imagesOnly
            ? 'Formato não permitido ($fileName). Envie apenas Imagens (PNG, JPG, WEBP).'
            : allowZip
                ? 'Formato não permitido ($fileName). Envie apenas PDF, Imagem, ZIP${allowVideo ? ' ou Vídeo (MP4/MOV)' : ''}.'
                : 'Formato não permitido ($fileName). Envie apenas PDF ou Imagem (PNG, JPG, WEBP).',
      );
      return false;
    }

    if (bytes.isEmpty) {
      _showError(context, 'O arquivo selecionado ($fileName) está vazio.');
      return false;
    }

    final isVideoFile = allowVideo && allowedVideoExtensions.contains(ext);
    final limitBytes = isVideoFile ? maxVideoBytes : maxFileBytes;
    final limitLabel = isVideoFile ? '80 MB' : '5 MB';

    if (bytes.lengthInBytes > limitBytes) {
      final sizeMb = (bytes.lengthInBytes / (1024 * 1024)).toStringAsFixed(2);
      _showError(
        context,
        'Arquivo "$fileName" excede o limite de $limitLabel ($sizeMb MB). Reduza o arquivo e tente novamente.',
      );
      return false;
    }

    return true;
  }

  static Future<List<({String name, String extension, Uint8List bytes})>> pickValidatedFiles(
    BuildContext context, {
    bool allowMultiple = false,
    bool imagesOnly = false,
    bool allowZip = false,
    bool allowVideo = false,
  }) async {
    final allowedExts = imagesOnly
        ? allowedImageExtensions
        : [
            ...(allowZip ? allowedVisitExtensions : allowedPdfAndImageExtensions),
            if (allowVideo) ...allowedVideoExtensions,
          ];
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExts,
      allowMultiple: allowMultiple,
    );
    if (files.isEmpty) return const [];

    final List<({String name, String extension, Uint8List bytes})> valid = [];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      if (!context.mounted) return const [];
      if (validateFile(
        context,
        fileName: file.name,
        bytes: bytes,
        extension: file.extension,
        imagesOnly: imagesOnly,
        allowZip: allowZip,
        allowVideo: allowVideo,
      )) {
        valid.add((
          name: file.name,
          extension: extractExtension(file.name, file.extension),
          bytes: bytes,
        ));
      }
    }
    return valid;
  }

  static void _showError(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFEF4444),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
