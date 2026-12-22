import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../data/nfse_repository.dart';

/// Mapa de cidades da NF em memória (um único listener para a tela toda).
class NfseCityRegistry extends ChangeNotifier {
  NfseCityRegistry._();
  static final NfseCityRegistry instance = NfseCityRegistry._();

  StreamSubscription? _sub;
  List<NfseCity> _cities = [];
  final Map<String, Map<String, dynamic>?> _companies = {};
  final Set<String> _loading = {};

  void ensureListening() {
    _sub ??= NfseRepository().cities().listen((c) {
      _cities = c;
      notifyListeners();
    }, onError: (_) {});
  }

  /// A cidade/estado da empresa está fora da emissão direta? Devolve a regra (ou null).
  NfseCity? ruleFor({String? ibge, String? city, String? uf}) {
    final u = (uf ?? '').trim().toUpperCase();
    final n = normCity(city ?? '');
    for (final c in _cities) {
      if (!c.notDirect || c.isState) continue;
      if ((ibge ?? '').isNotEmpty && c.ibge == ibge) return c;
      if (n.isNotEmpty && normCity(c.city) == n && c.uf.toUpperCase() == u) return c;
    }
    for (final c in _cities) {
      if (c.notDirect && c.isState && c.uf.toUpperCase() == u && u.isNotEmpty) return c;
    }
    return null;
  }

  Map<String, dynamic>? company(String id) {
    if (_companies.containsKey(id)) return _companies[id];
    if (_loading.add(id)) {
      FirebaseFirestore.instance.collection('companies').doc(id).get().then((s) {
        _companies[id] = s.data();
        notifyListeners();
      }).catchError((_) {
        _companies[id] = null;
      });
    }
    return null;
  }

  NfseCity? ruleForCompany(String companyId) {
    final c = company(companyId);
    if (c == null) return null;
    final f = (c['nfse'] as Map?) ?? {};
    return ruleFor(
      ibge: f['codMunIbge'] as String?,
      city: (c['city'] ?? c['cidade']) as String?,
      uf: (c['state'] ?? c['uf']) as String?,
    );
  }
}

/// "Atenção" no cadastro de usuários: a empresa é de uma cidade onde a NF não
/// sai direto com o Governo. Só aparece para o superAdmin.
class NfseCityWarning extends StatelessWidget {
  final String companyId;
  final bool visible;
  const NfseCityWarning({super.key, required this.companyId, required this.visible});

  /// Ligado pela tela de Usuários quando quem está vendo é o superAdmin.
  static bool superAdminViewing = false;

  @override
  Widget build(BuildContext context) {
    if (!visible || companyId.isEmpty) return const SizedBox.shrink();
    final reg = NfseCityRegistry.instance..ensureListening();
    return AnimatedBuilder(
      animation: reg,
      builder: (context, _) {
        final rule = reg.ruleForCompany(companyId);
        if (rule == null) return const SizedBox.shrink();
        final why = rule.provider == 'api' ? 'NF por serviço de API' : 'NF não sai direto com o Governo';
        return Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Tooltip(
            message: '${rule.label}: $why.${rule.note.isNotEmpty ? '\n${rule.note}' : ''}',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.warning_amber_rounded, size: 12, color: AppColors.warning),
                const SizedBox(width: 3),
                Flexible(
                  child: Text('Atenção: $why (${rule.isState ? rule.uf : rule.city})',
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.font(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.warning)),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}
