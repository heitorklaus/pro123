import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Dados lidos do arquivo da foto do drone (EXIF + XMP da DJI).
class DronePhotoMetadata {
  /// Altura do voo em relação ao ponto de decolagem (m).
  final double? relativeAltitude;

  /// Inclinação da câmera: -90 = olhando reto para baixo.
  final double? gimbalPitch;

  /// Para onde aponta o alto da foto (graus, 0 = norte).
  final double? gimbalYaw;

  /// Lente equivalente em 35 mm.
  final double? focal35mm;
  final String camera;

  const DronePhotoMetadata({
    this.relativeAltitude,
    this.gimbalPitch,
    this.gimbalYaw,
    this.focal35mm,
    this.camera = '',
  });

  bool get isNadir => gimbalPitch == null || gimbalPitch! <= -80;

  bool get canComputeScale =>
      relativeAltitude != null && relativeAltitude! > 2 && focal35mm != null && focal35mm! > 0;
}

/// Foto pronta para usar: reduzida (lado maior 1600 px) e com a escala.
class PreparedDronePhoto {
  final Uint8List jpeg;
  final int width;
  final int height;

  /// Lado maior da foto ORIGINAL em pixels (para a conta da escala).
  final int originalLongSide;
  final DronePhotoMetadata meta;

  const PreparedDronePhoto({
    required this.jpeg,
    required this.width,
    required this.height,
    required this.originalLongSide,
    required this.meta,
  });

  /// Metros por pixel da foto reduzida, ao nível do telhado.
  ///
  /// GSD = H × L / (f35 × N), onde H = altura da câmera acima do telhado,
  /// L = lado maior equivalente do quadro 35 mm (diagonal 43,27 mm repartida
  /// na proporção da foto), f35 = lente equivalente e N = pixels do lado maior.
  double? metersPerPixel({double roofHeight = 4}) {
    final m = meta;
    if (!m.canComputeScale) return null;
    final h = m.relativeAltitude! - roofHeight;
    if (h <= 1) return null;
    final w = width.toDouble(), hh = height.toDouble();
    final longSideMm = 43.27 * math.max(w, hh) / math.sqrt(w * w + hh * hh);
    final mppOriginal = h * longSideMm / (m.focal35mm! * originalLongSide);
    return mppOriginal * originalLongSide / math.max(width, height);
  }
}

class DronePhotoService {
  static const int maxSide = 1600;

  static DronePhotoMetadata readMetadata(Uint8List bytes) {
    double? f35;
    String camera = '';
    try {
      final exif = img.decodeJpgExif(bytes);
      if (exif != null) {
        final f = exif.exifIfd[0xA405];
        f35 = f?.toInt().toDouble();
        final make = exif.imageIfd[0x010F]?.toString() ?? '';
        final model = exif.imageIfd[0x0110]?.toString() ?? '';
        camera = '$make $model'.trim();
      }
    } catch (_) {}

    // XMP da DJI fica em texto dentro do JPEG.
    final head = bytes.length > 262144 ? bytes.sublist(0, 262144) : bytes;
    final text = latin1.decode(head, allowInvalid: true);
    double? xmp(String key) {
      final m = RegExp('drone-dji:$key\\s*=\\s*"([+-]?[0-9.]+)"').firstMatch(text) ??
          RegExp('<drone-dji:$key>([+-]?[0-9.]+)</drone-dji:$key>').firstMatch(text);
      return m == null ? null : double.tryParse(m.group(1)!);
    }

    return DronePhotoMetadata(
      relativeAltitude: xmp('RelativeAltitude'),
      gimbalPitch: xmp('GimbalPitchDegree'),
      gimbalYaw: xmp('GimbalYawDegree') ?? xmp('FlightYawDegree'),
      focal35mm: f35,
      camera: camera,
    );
  }

  /// Lê os dados, reduz a foto e devolve o JPEG pronto para salvar e mandar à IA.
  static Future<PreparedDronePhoto> prepare(Uint8List bytes) async {
    final meta = readMetadata(bytes);
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final ow = descriptor.width, oh = descriptor.height;
    final longSide = math.max(ow, oh);
    final scale = longSide > maxSide ? maxSide / longSide : 1.0;
    final tw = (ow * scale).round(), th = (oh * scale).round();
    final codec = await descriptor.instantiateCodec(targetWidth: tw, targetHeight: th);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = image.width, h = image.height;
    image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    if (rgba == null) throw Exception('Não foi possível ler a imagem.');

    final jpeg = await compute(_encodeJpeg, (rgba.buffer.asUint8List(), w, h));
    return PreparedDronePhoto(
      jpeg: jpeg,
      width: w,
      height: h,
      originalLongSide: longSide,
      meta: meta,
    );
  }

  static Uint8List _encodeJpeg((Uint8List, int, int) args) {
    final (data, w, h) = args;
    final image = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: data.buffer,
      numChannels: 4,
    );
    return img.encodeJpg(image, quality: 75);
  }
}
