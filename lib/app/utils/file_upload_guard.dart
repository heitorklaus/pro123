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

  static String extractExtension(String fileName, [String? explicitExt]) {
    final cleanExplicit = (explicitExt ?? '').replaceAll('.', '').trim().toLowerCase();
    if (cleanExplicit.isNotEmpty) return cleanExplicit;
    final parts = fileName.trim().toLowerCase().split('.');
    return parts.length > 1 ? parts.last.trim() : '';
  }

  static bool isAllowedExtension(String ext, {bool imagesOnly = false}) {
    final clean = ext.replaceAll('.', '').trim().toLowerCase();
    final list = imagesOnly ? allowedImageExtensions : allowedPdfAndImageExtensions;
    return list.contains(clean);
  }

  static bool validateFile(
    BuildContext context, {
    required String fileName,
    required Uint8List bytes,
    String? extension,
    bool imagesOnly = false,
  }) {
    final ext = extractExtension(fileName, extension);
    if (!isAllowedExtension(ext, imagesOnly: imagesOnly)) {
      _showError(
        context,
        imagesOnly
            ? 'Formato não permitido ($fileName). Envie apenas Imagens (PNG, JPG, WEBP).'
            : 'Formato não permitido ($fileName). Envie apenas PDF ou Imagem (PNG, JPG, WEBP).',
      );
      return false;
    }

    if (bytes.isEmpty) {
      _showError(context, 'O arquivo selecionado ($fileName) está vazio.');
      return false;
    }

    if (bytes.lengthInBytes > maxFileBytes) {
      final sizeMb = (bytes.lengthInBytes / (1024 * 1024)).toStringAsFixed(2);
      _showError(
        context,
        'Arquivo "$fileName" excede o limite de 5 MB ($sizeMb MB). Reduza o arquivo e tente novamente.',
      );
      return false;
    }

    return true;
  }

  static Future<List<({String name, String extension, Uint8List bytes})>> pickValidatedFiles(
    BuildContext context, {
    bool allowMultiple = false,
    bool imagesOnly = false,
  }) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: imagesOnly ? allowedImageExtensions : allowedPdfAndImageExtensions,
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
