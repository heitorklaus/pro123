import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';

/// Mapa de satélite (Esri World Imagery) para marcar o ponto da instalação.
/// Arraste para mover, use a roda do mouse ou os botões para zoom e clique para marcar.
class SatellitePinMap extends StatefulWidget {
  final double? latitude;
  final double? longitude;
  final void Function(double lat, double lng)? onPick;
  final double height;

  const SatellitePinMap({super.key, this.latitude, this.longitude, this.onPick, this.height = 460});

  @override
  State<SatellitePinMap> createState() => _SatellitePinMapState();
}

class _SatellitePinMapState extends State<SatellitePinMap> {
  static const _tile = 256.0;
  static const _minZoom = 3;
  static const _maxZoom = 19;

  late int _zoom;
  late Offset _center; // em pixels do mundo, no zoom atual

  @override
  void initState() {
    super.initState();
    if (widget.latitude != null && widget.longitude != null) {
      _zoom = 19;
      _center = _toWorld(widget.latitude!, widget.longitude!, _zoom);
    } else {
      _zoom = 5; // Brasil central
      _center = _toWorld(-14.5, -54.0, _zoom);
    }
  }

  @override
  void didUpdateWidget(covariant SatellitePinMap old) {
    super.didUpdateWidget(old);
    final lat = widget.latitude, lng = widget.longitude;
    if (lat == null || lng == null) return;
    if (lat == old.latitude && lng == old.longitude) return;
    // Se o ponto veio de fora (busca por CEP / digitado) e está longe da tela, centraliza nele.
    final p = _toWorld(lat, lng, _zoom);
    final far = (p - _center).distance > 200;
    if (far || _zoom < 16) {
      setState(() {
        _zoom = math.max(_zoom, 18);
        _center = _toWorld(lat, lng, _zoom);
      });
    }
  }

  static double _scale(int z) => _tile * math.pow(2, z);

  static Offset _toWorld(double lat, double lng, int z) {
    final s = _scale(z);
    final latR = lat.clamp(-85.0, 85.0) * math.pi / 180;
    final x = (lng + 180) / 360 * s;
    final y = (1 - math.log(math.tan(latR) + 1 / math.cos(latR)) / math.pi) / 2 * s;
    return Offset(x, y);
  }

  static (double, double) _toLatLng(Offset w, int z) {
    final s = _scale(z);
    final lng = w.dx / s * 360 - 180;
    final n = math.pi * (1 - 2 * w.dy / s);
    final lat = math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
    return (lat, lng);
  }

  void _setZoom(int z, {Offset? focus, Size? size}) {
    z = z.clamp(_minZoom, _maxZoom);
    if (z == _zoom) return;
    setState(() {
      // mantém o ponto sob o cursor (ou o centro) parado
      final s = (focus != null && size != null) ? focus - Offset(size.width / 2, size.height / 2) : Offset.zero;
      final f = _center + s; // ponto do mundo sob o cursor
      final factor = math.pow(2, z - _zoom).toDouble();
      _center = f * factor - s;
      _zoom = z;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: widget.height,
        child: LayoutBuilder(builder: (context, c) {
          final size = Size(c.maxWidth, c.maxHeight);
          final origin = _center - Offset(size.width / 2, size.height / 2);
          final n = math.pow(2, _zoom).toInt();
          final x0 = (origin.dx / _tile).floor(), x1 = ((origin.dx + size.width) / _tile).floor();
          final y0 = math.max(0, (origin.dy / _tile).floor()), y1 = math.min(n - 1, ((origin.dy + size.height) / _tile).floor());
          final tiles = <Widget>[];
          for (var tx = x0; tx <= x1; tx++) {
            final wx = ((tx % n) + n) % n;
            for (var ty = y0; ty <= y1; ty++) {
              final left = tx * _tile - origin.dx, top = ty * _tile - origin.dy;
              for (final layer in const [
                'World_Imagery',
                'Reference/World_Transportation',
                'Reference/World_Boundaries_and_Places',
              ]) {
                tiles.add(Positioned(
                  key: ValueKey('$layer/$_zoom/$tx/$ty'),
                  left: left,
                  top: top,
                  width: _tile,
                  height: _tile,
                  child: Image.network(
                    'https://server.arcgisonline.com/ArcGIS/rest/services/$layer/MapServer/tile/$_zoom/$ty/$wx',
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => const SizedBox(),
                  ),
                ));
              }
            }
          }
          Offset? pin;
          if (widget.latitude != null && widget.longitude != null) {
            pin = _toWorld(widget.latitude!, widget.longitude!, _zoom) - origin;
          }
          return Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                // segura a roda do mouse só para o mapa (a página não rola junto)
                GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
                  final se = ev as PointerScrollEvent;
                  _setZoom(_zoom + (se.scrollDelta.dy < 0 ? 1 : -1), focus: se.localPosition, size: size);
                });
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => setState(() => _center -= d.delta),
              onTapUp: widget.onPick == null
                  ? null
                  : (d) {
                      final (lat, lng) = _toLatLng(origin + d.localPosition, _zoom);
                      widget.onPick!(double.parse(lat.toStringAsFixed(6)), double.parse(lng.toStringAsFixed(6)));
                    },
              child: Stack(clipBehavior: Clip.hardEdge, children: [
                const Positioned.fill(child: ColoredBox(color: Color(0xFF0B1220))),
                ...tiles,
                if (pin != null)
                  Positioned(
                    left: pin.dx - 18,
                    top: pin.dy - 36,
                    child: const IgnorePointer(
                      child: Icon(Icons.location_on_rounded, size: 36, color: Colors.redAccent, shadows: [
                        Shadow(color: Colors.black54, blurRadius: 6),
                      ]),
                    ),
                  ),
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      pin == null ? 'Clique no telhado para marcar' : 'Clique de novo para ajustar o ponto',
                      style: AppTheme.font(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: Column(children: [
                    _btn(Icons.add_rounded, () => _setZoom(_zoom + 1)),
                    const SizedBox(height: 6),
                    _btn(Icons.remove_rounded, () => _setZoom(_zoom - 1)),
                    if (pin != null) ...[
                      const SizedBox(height: 6),
                      _btn(Icons.my_location_rounded, () => setState(() {
                            _zoom = math.max(_zoom, 18);
                            _center = _toWorld(widget.latitude!, widget.longitude!, _zoom);
                          })),
                    ],
                  ]),
                ),
                Positioned(
                  right: 6,
                  bottom: 4,
                  child: Text('Esri World Imagery', style: AppTheme.font(fontSize: 9, color: Colors.white70)),
                ),
              ]),
            ),
          );
        }),
      ),
    );
  }

  Widget _btn(IconData i, VoidCallback onTap) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(6), child: Icon(i, size: 20, color: AppColors.primary)),
        ),
      );
}
