import 'dart:typed_data';

/// Fora da web não há download direto pelo navegador.
bool downloadBytes(Uint8List bytes, String fileName, String mimeType) => false;
