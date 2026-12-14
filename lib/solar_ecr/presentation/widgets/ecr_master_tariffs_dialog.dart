import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../auth/domain/models/user_model.dart';
import '../../data/ecr_distributors_seed.dart';
import '../../data/repositories/ecr_repository.dart';
import '../../domain/models/ecr_models.dart';

/// Tela simples exclusiva para `heitorklaus@hotmail.com` editar o fator nacional,
/// tarifas das 103 distribuidoras e reimportar a tabela CSV / API ANEEL.
class EcrMasterTariffsDialog extends StatefulWidget {
  final String? userEmail;

  const EcrMasterTariffsDialog({super.key, required this.userEmail});

  static Future<void> show(BuildContext context, {required String? userEmail}) {
    return showDialog<void>(
      context: context,
      builder: (_) => EcrMasterTariffsDialog(userEmail: userEmail),
    );
  }

  @override
  State<EcrMasterTariffsDialog> createState() => _EcrMasterTariffsDialogState();
}

class _EcrMasterTariffsDialogState extends State<EcrMasterTariffsDialog> {
  final _factorCtrl = TextEditingController();
  final _post2028Ctrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  EcrNationalConfig _national = const EcrNationalConfig();
  List<EcrDistributorTariff> _distributors = [];
  String _status = 'estimado';
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final nat = await EcrRepository.loadNationalConfig(forceRefresh: true);
    final dists = await EcrRepository.loadDistributors(forceRefresh: true);
    if (!mounted) return;
    setState(() {
      _national = nat;
      _status = nat.status;
      _factorCtrl.text = (nat.factor * 100).toStringAsFixed(1).replaceAll('.', ',');
      _post2028Ctrl.text =
          (nat.post2028FioBPercent * 100).toStringAsFixed(0);
      _distributors = dists;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _factorCtrl.dispose();
    _post2028Ctrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveNational() async {
    final f = double.tryParse(_factorCtrl.text.trim().replaceAll(',', '.'));
    final p29 = double.tryParse(_post2028Ctrl.text.trim().replaceAll(',', '.'));
    if (f == null || f < 0 || f > 100 || p29 == null || p29 < 0 || p29 > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe percentuais válidos entre 0% e 100%.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await EcrRepository.saveNationalConfig(
        _national.copyWith(
          factor: f / 100.0,
          status: _status,
          post2028FioBPercent: p29 / 100.0,
        ),
        userEmail: widget.userEmail,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Fator nacional atualizado para todas as empresas no automático!'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro: $e'), backgroundColor: const Color(0xFFEF4444)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reimportSeed() async {
    setState(() => _busy = true);
    try {
      final count = await EcrRepository.importDistributorsBatch(
        EcrDistributorsSeed.defaultTariffs,
        userEmail: widget.userEmail,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$count distribuidoras importadas para a tabela padrão!'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro: $e'), backgroundColor: const Color(0xFFEF4444)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importAneelApi() async {
    setState(() => _busy = true);
    try {
      final list = await EcrRepository.fetchFromAneelApi();
      final count = await EcrRepository.importDistributorsBatch(
        list,
        userEmail: widget.userEmail,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$count distribuidoras atualizadas via API da ANEEL!'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Falha ao consultar API ANEEL: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!UserModel.isMasterEmail(widget.userEmail)) {
      return const AlertDialog(
        content: Text('Acesso restrito ao administrador master.'),
      );
    }

    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = _distributors.where((d) {
      if (query.isEmpty) return true;
      return d.sigla.toLowerCase().contains(query) || d.cnpj.contains(query);
    }).toList();

    return AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      title: Text(
        'Tabela Nacional ECR & Fator (Master)',
        style: GoogleFonts.outfit(
            color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: SizedBox(
        width: 720,
        height: 520,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _factorCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Fator Nacional (%)',
                            labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _status,
                          dropdownColor: const Color(0xFF1E293B),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Status do Fator',
                            labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'estimado', child: Text('Estimado')),
                            DropdownMenuItem(value: 'oficial', child: Text('Oficial')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _status = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _post2028Ctrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Fio B 2029+ Estimado (%)',
                            labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _busy ? null : _saveNational,
                        child: const Text('Salvar Fator'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            hintText: 'Filtrar distribuidora por sigla ou CNPJ...',
                            hintStyle: TextStyle(color: Color(0xFF64748B)),
                            prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94A3B8)),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _reimportSeed,
                        icon: const Icon(Icons.upload_file_rounded, size: 16),
                        label: const Text('Reimportar 103 (CSV)'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _importAneelApi,
                        icon: const Icon(Icons.cloud_download_rounded, size: 16),
                        label: const Text('API ANEEL'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) =>
                          const Divider(color: Color(0xFF1E293B), height: 1),
                      itemBuilder: (ctx, i) {
                        final d = filtered[i];
                        return ListTile(
                          dense: true,
                          title: Text(
                            '${d.sigla} • CNPJ ${d.cnpj}',
                            style: const TextStyle(
                                color: Colors.white, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Ref SCEE: ${d.refScee.toStringAsFixed(4)} | Fio B: ${d.fioB.toStringAsFixed(4)} | ECR 2027 (52,4%): ${d.ecrGd22027.toStringAsFixed(4)} | Vigência: ${d.formattedVigenciaBr} | <700GWh: ${d.menor700Gwh ? "Sim" : "Não"}',
                            style: const TextStyle(
                                color: Color(0xFF94A3B8), fontSize: 11),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
