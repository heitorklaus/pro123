import 'package:flutter/material.dart';

import '../../domain/models/monitoring_models.dart';

/// Logo pequena da marca (assets/images/brands/`marca`.png).
/// Sem arquivo, mostra a inicial num círculo com a cor da marca.
class BrandLogo extends StatelessWidget {
  final InverterBrand brand;
  final double size;
  const BrandLogo(this.brand, {super.key, this.size = 18});

  /// Marcas que já têm arquivo de logo no app.
  static const _withAsset = <InverterBrand>{...InverterBrand.values};

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: brand.color, shape: BoxShape.circle),
      child: Text(
        brand.label.substring(0, 1),
        style: TextStyle(fontSize: size * 0.55, fontWeight: FontWeight.w800, color: Colors.white, height: 1),
      ),
    );
    if (!_withAsset.contains(brand)) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/images/brands/${brand.name}.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}
