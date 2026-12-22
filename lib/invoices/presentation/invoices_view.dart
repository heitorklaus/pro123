import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../auth/domain/models/user_model.dart';
import '../../clients/data/repositories/client_repository.dart';
import '../../clients/domain/models/client_model.dart';
import '../../monitoring/presentation/widgets/monitoring_ui.dart' show MonPalette;
import '../data/nfse_repository.dart';
import 'widgets/file_download.dart';
import 'widgets/nfse_city_warning.dart';
import 'widgets/nfse_help_tab.dart';

final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
final _dt = DateFormat('dd/MM/yyyy HH:mm');
String _digits(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');

/// Busca o código IBGE do município (API pública do IBGE).
Future<String?> fetchIbgeCode(String city, String uf) async {
  if (city.trim().isEmpty || uf.trim().length != 2) return null;
  try {
    final r = await http
        .get(Uri.parse('https://servicodados.ibge.gov.br/api/v1/localidades/estados/${uf.trim().toUpperCase()}/municipios'))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) return null;
    final n = normCity(city);
    for (final m in jsonDecode(r.body) as List) {
      if (normCity('${m['nome']}') == n) return '${m['id']}';
    }
  } catch (_) {}
  return null;
}

(String, Color, IconData) _statusInfo(String s) {
  switch (s) {
    case 'authorized':
      return ('Emitida', AppColors.success, Icons.verified_rounded);
    case 'cancelled':
      return ('Cancelada', AppColors.textMuted, Icons.block_rounded);
    case 'rejected':
      return ('Recusada', AppColors.error, Icons.error_outline_rounded);
    case 'unknown':
      return ('Sem resposta', AppColors.warning, Icons.help_outline_rounded);
    default:
      return ('Enviando…', AppColors.info, Icons.sync_rounded);
  }
}

Widget _chip(String text, Color color, {IconData? icon}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 4)],
        Text(text, style: AppTheme.font(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      ]),
    );

void _toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? AppColors.error : AppColors.success,
    duration: Duration(seconds: error ? 8 : 4),
  ));
}

/// Módulo "Notas Fiscais" (NFS-e de serviço, direto com o Governo).
class InvoicesView extends StatefulWidget {
  final UserModel? currentUser;
  const InvoicesView({super.key, required this.currentUser});

  @override
  State<InvoicesView> createState() => _InvoicesViewState();
}

class _InvoicesViewState extends State<InvoicesView> {
  final _repo = NfseRepository();

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final user = widget.currentUser;
    if (user == null || !user.isAdmin) {
      return Center(
        child: Text('As notas fiscais são exclusivas do ADMIN da conta.', style: AppTheme.font(color: p.textSec)),
      );
    }
    final superAdmin = user.isSuperAdmin;
    final cid = user.effectiveCompanyId;
    NfseCityRegistry.instance.ensureListening();
    return DefaultTabController(
      length: superAdmin ? 4 : 3,
      child: LayoutBuilder(builder: (context, c) {
        final isMobile = c.maxWidth < 768;
        return Padding(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.receipt_long_rounded, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Notas Fiscais', style: AppTheme.font(fontSize: 22, fontWeight: FontWeight.w800, color: p.text)),
                  Text('NFS-e de serviço (energia solar) emitida direto com o Governo, no padrão nacional',
                      style: AppTheme.font(fontSize: 12.5, color: p.textSec)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.primary,
              unselectedLabelColor: p.textSec,
              indicatorColor: AppColors.primary,
              tabs: [
                const Tab(text: 'Notas'),
                const Tab(text: 'Configurações'),
                const Tab(text: 'Ajuda'),
                if (superAdmin) const Tab(text: 'Cidades e provedores (superAdmin)'),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: TabBarView(children: [
                _NotesTab(repo: _repo, companyId: cid, user: user),
                _SettingsTab(repo: _repo, companyId: cid, user: user),
                const NfseHelpTab(),
                if (superAdmin) _CitiesTab(repo: _repo),
              ]),
            ),
          ]),
        );
      }),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Aba Notas
// ═════════════════════════════════════════════════════════════════════════════
class _NotesTab extends StatelessWidget {
  final NfseRepository repo;
  final String companyId;
  final UserModel user;
  const _NotesTab({required this.repo, required this.companyId, required this.user});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: repo.companyRef(companyId).snapshots(),
      builder: (context, cs) {
        final company = cs.data?.data() ?? {};
        final f = Map<String, dynamic>.from(company['nfse'] as Map? ?? {});
        final prod = f['environment'] == 'producao';
        final hasCert = f['cert'] is Map;
        return AnimatedBuilder(
          animation: NfseCityRegistry.instance,
          builder: (context, _) {
            final rule = NfseCityRegistry.instance.ruleFor(
              ibge: f['codMunIbge'] as String?,
              city: company['city'] as String?,
              uf: company['state'] as String?,
            );
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (rule != null)
                _banner(context, AppColors.warning, Icons.warning_amber_rounded,
                    'Atenção: em ${rule.label} a nota ${rule.provider == 'api' ? 'vai sair por um serviço de API, que ainda não foi ativado' : 'ainda não sai direto com o Governo'}. Fale com o suporte do TAOS.'),
              if (!hasCert)
                _banner(context, AppColors.info, Icons.info_outline_rounded,
                    'Para emitir, vá em Configurações: preencha os dados fiscais e envie o certificado digital A1 da empresa.'),
              Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                _chip(prod ? 'PRODUÇÃO (vale como nota fiscal)' : 'AMBIENTE DE TESTE (sem valor fiscal)',
                    prod ? AppColors.success : AppColors.warning,
                    icon: prod ? Icons.verified_user_rounded : Icons.science_rounded),
                FilledButton.icon(
                  onPressed: !hasCert || rule != null
                      ? null
                      : () => showDialog(
                            context: context,
                            builder: (_) => _EmitDialog(repo: repo, companyId: companyId, user: user, settings: f),
                          ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('EMITIR NOTA'),
                ),
              ]),
              const SizedBox(height: 14),
              Expanded(
                child: StreamBuilder<List<NfseInvoice>>(
                  stream: repo.invoices(companyId),
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Center(child: Text('Erro: ${snap.error}', style: AppTheme.font(color: AppColors.error)));
                    }
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    final list = snap.data!;
                    if (list.isEmpty) {
                      return Center(child: Text('Nenhuma nota emitida ainda.', style: AppTheme.font(color: p.muted)));
                    }
                    return ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _InvoiceCard(repo: repo, inv: list[i], companyId: companyId, user: user),
                    );
                  },
                ),
              ),
            ]);
          },
        );
      },
    );
  }
}

Widget _banner(BuildContext context, Color color, IconData icon, String text) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w600, color: color))),
      ]),
    );

class _InvoiceCard extends StatefulWidget {
  final NfseRepository repo;
  final NfseInvoice inv;
  final String companyId;
  final UserModel user;
  const _InvoiceCard({required this.repo, required this.inv, required this.companyId, required this.user});

  @override
  State<_InvoiceCard> createState() => _InvoiceCardState();
}

class _InvoiceCardState extends State<_InvoiceCard> {
  String? _busy;

  Future<Map<String, dynamic>?> _ask(String action, [Map<String, dynamic> payload = const {}]) async {
    setState(() => _busy = action);
    try {
      final r = await widget.repo.request(
        action: action,
        companyId: widget.companyId,
        userId: widget.user.uid,
        payload: {'invoiceId': widget.inv.id, ...payload},
      );
      if (!mounted) return null;
      if (r == null) {
        _toast(context, 'O servidor não respondeu. Tente de novo.', error: true);
      } else if (r['status'] == 'error') {
        _toast(context, '${r['message']}', error: true);
      } else {
        return r;
      }
    } catch (e) {
      if (mounted) _toast(context, 'Erro: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    return null;
  }

  String get _fileBase => 'NFSe_${widget.inv.numero.isNotEmpty ? widget.inv.numero : widget.inv.idDps}';

  Future<void> _pdf() async {
    final r = await _ask('pdf');
    final b64 = r?['pdfBase64'] as String?;
    if (b64 == null || !mounted) return;
    final bytes = base64Decode(b64);
    if (!downloadBytes(bytes, '$_fileBase.pdf', 'application/pdf')) {
      await Printing.sharePdf(bytes: bytes, filename: '$_fileBase.pdf');
    }
  }

  void _xml() {
    final bytes = Uint8List.fromList(utf8.encode(widget.inv.nfseXml));
    if (!downloadBytes(bytes, '$_fileBase.xml', 'application/xml')) {
      Clipboard.setData(ClipboardData(text: widget.inv.nfseXml));
      _toast(context, 'XML copiado.');
    }
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    int motivo = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Cancelar nota'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              DropdownButtonFormField<int>(
                initialValue: motivo,
                decoration: const InputDecoration(labelText: 'Motivo'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Erro na emissão')),
                  DropdownMenuItem(value: 2, child: Text('Serviço não prestado')),
                  DropdownMenuItem(value: 9, child: Text('Outros')),
                ],
                onChanged: (v) => setD(() => motivo = v ?? 1),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reason,
                maxLines: 3,
                maxLength: 255,
                decoration: const InputDecoration(labelText: 'Explique o motivo (mínimo 15 letras)'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('CANCELAR NOTA'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final r = await _ask('cancel', {'cMotivo': motivo, 'motivo': reason.text.trim()});
    if (r != null && mounted) _toast(context, '${r['message']}');
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final inv = widget.inv;
    final (label, color, icon) = _statusInfo(inv.status);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(inv.numero.isNotEmpty ? 'NFS-e nº ${inv.numero}' : 'DPS ${inv.idDps.isNotEmpty ? int.tryParse(inv.idDps.substring(inv.idDps.length - 15)) ?? '' : ''}',
                  style: AppTheme.font(fontSize: 15, fontWeight: FontWeight.w800, color: p.text)),
              _chip(label, color, icon: icon),
              if (inv.isTest) _chip('TESTE', AppColors.warning),
            ]),
          ),
          Text(_brl.format(inv.valor), style: AppTheme.font(fontSize: 15, fontWeight: FontWeight.w800, color: p.text)),
        ]),
        const SizedBox(height: 4),
        Text('${inv.clientName}${inv.tomadorDoc.isNotEmpty ? ' • ${inv.tomadorDoc}' : ''}',
            style: AppTheme.font(fontSize: 13, color: p.textSec)),
        if (inv.createdAt != null)
          Text(_dt.format(inv.createdAt!), style: AppTheme.font(fontSize: 11.5, color: p.muted)),
        if (inv.error != null && inv.error!.isNotEmpty && inv.status != 'authorized') ...[
          const SizedBox(height: 6),
          SelectableText(inv.error!, style: AppTheme.font(fontSize: 12, color: AppColors.error)),
        ],
        const SizedBox(height: 8),
        if (_busy != null)
          const LinearProgressIndicator(minHeight: 2)
        else
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (inv.chaveAcesso.isNotEmpty)
              OutlinedButton.icon(onPressed: _pdf, icon: const Icon(Icons.picture_as_pdf_rounded, size: 16), label: const Text('PDF')),
            if (inv.nfseXml.isNotEmpty)
              OutlinedButton.icon(onPressed: _xml, icon: const Icon(Icons.code_rounded, size: 16), label: const Text('XML')),
            if (inv.status == 'unknown' || inv.status == 'processing')
              OutlinedButton.icon(
                onPressed: () async {
                  final r = await _ask('consult');
                  if (r != null && context.mounted) _toast(context, '${r['message']}');
                },
                icon: const Icon(Icons.travel_explore_rounded, size: 16),
                label: const Text('Consultar'),
              ),
            if (inv.isAuthorized)
              TextButton.icon(
                onPressed: _cancel,
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                icon: const Icon(Icons.block_rounded, size: 16),
                label: const Text('Cancelar'),
              ),
          ]),
      ]),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Emitir nota
// ═════════════════════════════════════════════════════════════════════════════
const _defaultDesc = 'Serviço de instalação de sistema de energia solar fotovoltaica';

class _EmitDialog extends StatefulWidget {
  final NfseRepository repo;
  final String companyId;
  final UserModel user;
  final Map<String, dynamic> settings;
  const _EmitDialog({required this.repo, required this.companyId, required this.user, required this.settings});

  @override
  State<_EmitDialog> createState() => _EmitDialogState();
}

class _EmitDialogState extends State<_EmitDialog> {
  ClientModel? _client;
  final _valor = TextEditingController();
  final _kwp = TextEditingController();
  final _contrato = TextEditingController();
  final _local = TextEditingController();
  late final _desc = TextEditingController(text: (widget.settings['descTemplate'] as String?) ?? _defaultDesc);
  final _info = TextEditingController();
  late bool _retido = widget.settings['issRetidoPadrao'] == true;
  DateTime _compet = DateTime.now();
  bool _sending = false;

  String _fullDesc() {
    final parts = <String>[_desc.text.trim()];
    if (_kwp.text.trim().isNotEmpty) parts.add('Potência do sistema: ${_kwp.text.trim()} kWp');
    if (_local.text.trim().isNotEmpty) parts.add('Local da instalação: ${_local.text.trim()}');
    if (_contrato.text.trim().isNotEmpty) parts.add('Contrato nº ${_contrato.text.trim()}');
    return parts.where((s) => s.isNotEmpty).join('. ');
  }

  Future<void> _send() async {
    final c = _client;
    if (c == null) return _toast(context, 'Escolha o cliente.', error: true);
    final doc = _digits(c.document);
    if (doc.length != 11 && doc.length != 14) {
      return _toast(context, 'Este cliente não tem CPF/CNPJ válido no cadastro.', error: true);
    }
    final valor = double.tryParse(_valor.text.replaceAll('.', '').replaceAll(',', '.').trim());
    if (valor == null || valor <= 0) return _toast(context, 'Informe o valor do serviço.', error: true);
    setState(() => _sending = true);
    final r = await widget.repo.request(
      action: 'emit',
      companyId: widget.companyId,
      userId: widget.user.uid,
      payload: {
        'clientId': c.id,
        'tomadorNome': c.company?.isNotEmpty == true && doc.length == 14 ? c.company : c.name,
        'valor': valor,
        'descricao': _fullDesc(),
        'infoCompl': _info.text.trim(),
        'dCompet': DateFormat('yyyy-MM-dd').format(_compet),
        'issRetido': _retido,
      },
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (r == null) return _toast(context, 'O servidor não respondeu. Veja a lista: use "Consultar" na nota.', error: true);
    if (r['status'] == 'error') return _toast(context, '${r['message']}', error: true);
    Navigator.pop(context);
    _toast(context, '${r['message']}');
  }

  @override
  Widget build(BuildContext context) {
    final prod = widget.settings['environment'] == 'producao';
    return AlertDialog(
      title: Row(children: [
        const Icon(Icons.receipt_long_rounded, color: AppColors.primary),
        const SizedBox(width: 8),
        const Expanded(child: Text('Emitir nota de serviço')),
        _chip(prod ? 'PRODUÇÃO' : 'TESTE', prod ? AppColors.success : AppColors.warning),
      ]),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            StreamBuilder<List<ClientModel>>(
              stream: ClientRepository().getClientsStream(companyId: widget.companyId),
              builder: (context, snap) {
                final clients = (snap.data ?? [])..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                return Autocomplete<ClientModel>(
                  displayStringForOption: (c) => c.name,
                  optionsBuilder: (v) {
                    final q = normCity(v.text);
                    if (q.isEmpty) return clients.take(30);
                    return clients.where((c) => normCity('${c.name} ${c.company ?? ''} ${c.document ?? ''}').contains(q)).take(30);
                  },
                  onSelected: (c) => setState(() => _client = c),
                  fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextField(
                    controller: ctrl,
                    focusNode: focus,
                    decoration: InputDecoration(
                      labelText: 'Cliente (tomador do serviço)',
                      prefixIcon: const Icon(Icons.person_search_rounded),
                      helperText: _client == null
                          ? 'Digite para procurar'
                          : '${_client!.document ?? 'SEM CPF/CNPJ'} • ${_client!.city ?? ''}${_client!.state != null ? '/${_client!.state}' : ''}',
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _valor,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor do serviço (R\$)', hintText: '12.500,00'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _compet,
                      firstDate: DateTime.now().subtract(const Duration(days: 365)),
                      lastDate: DateTime.now(),
                    );
                    if (d != null) setState(() => _compet = d);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Competência (data do serviço)'),
                    child: Text(DateFormat('dd/MM/yyyy').format(_compet)),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            TextField(controller: _desc, maxLines: 2, decoration: const InputDecoration(labelText: 'Descrição do serviço')),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: _kwp, decoration: const InputDecoration(labelText: 'Potência (kWp)', hintText: '8,8'))),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: _contrato, decoration: const InputDecoration(labelText: 'Nº do contrato'))),
            ]),
            const SizedBox(height: 8),
            TextField(controller: _local, decoration: const InputDecoration(labelText: 'Endereço da instalação (opcional)')),
            const SizedBox(height: 8),
            TextField(controller: _info, maxLines: 2, decoration: const InputDecoration(labelText: 'Informações complementares (opcional)')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _retido,
              onChanged: (v) => setState(() => _retido = v),
              title: const Text('ISS retido pelo cliente'),
              subtitle: const Text('Marque só se o cliente vai reter o ISS (confirme com seu contador).'),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _sending ? null : () => Navigator.pop(context), child: const Text('Fechar')),
        FilledButton.icon(
          onPressed: _sending ? null : _send,
          icon: _sending
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.send_rounded),
          label: Text(_sending ? 'ENVIANDO AO GOVERNO…' : 'EMITIR'),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Aba Configurações (dados fiscais da empresa + certificado)
// ═════════════════════════════════════════════════════════════════════════════
class _SettingsTab extends StatefulWidget {
  final NfseRepository repo;
  final String companyId;
  final UserModel user;
  const _SettingsTab({required this.repo, required this.companyId, required this.user});

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  final _cnpj = TextEditingController();
  final _im = TextEditingController();
  final _ibge = TextEditingController();
  final _cTribNac = TextEditingController();
  final _cTribMun = TextEditingController();
  final _cNBS = TextEditingController();
  final _pAliq = TextEditingController();
  final _pTotTribSN = TextEditingController();
  final _serie = TextEditingController();
  final _desc = TextEditingController();
  final _certPass = TextEditingController();
  int _opSimpNac = 3;
  int _regApTribSN = 1;
  int _regEspTrib = 0;
  String _env = 'homologacao';
  bool _sendIM = false;
  bool _sendAliq = false;
  bool _retidoPadrao = false;
  bool _loaded = false;
  String? _busy;
  Uint8List? _pfx;
  String? _pfxName;
  Map<String, dynamic> _company = {};

  @override
  void initState() {
    super.initState();
    widget.repo.companyRef(widget.companyId).get().then((s) {
      if (!mounted) return;
      final c = s.data() ?? {};
      final f = Map<String, dynamic>.from(c['nfse'] as Map? ?? {});
      setState(() {
        _company = c;
        _cnpj.text = (f['cnpj'] as String?) ?? _digits('${c['document'] ?? ''}');
        _im.text = (f['im'] as String?) ?? '';
        _ibge.text = (f['codMunIbge'] as String?) ?? '';
        _cTribNac.text = (f['cTribNac'] as String?) ?? '140601';
        _cTribMun.text = (f['cTribMun'] as String?) ?? '';
        _cNBS.text = (f['cNBS'] as String?) ?? '';
        _pAliq.text = '${f['pAliq'] ?? ''}';
        _pTotTribSN.text = '${f['pTotTribSN'] ?? '6'}';
        _serie.text = (f['serie'] as String?) ?? '1';
        _desc.text = (f['descTemplate'] as String?) ?? _defaultDesc;
        _opSimpNac = (f['opSimpNac'] as num?)?.toInt() ?? 3;
        _regApTribSN = (f['regApTribSN'] as num?)?.toInt() ?? 1;
        _regEspTrib = (f['regEspTrib'] as num?)?.toInt() ?? 0;
        _env = (f['environment'] as String?) ?? 'homologacao';
        _sendIM = f['sendIM'] == true;
        _sendAliq = f['sendAliq'] == true;
        _retidoPadrao = f['issRetidoPadrao'] == true;
        _loaded = true;
      });
      if (_ibge.text.isEmpty) _findIbge(silent: true);
    });
  }

  Future<void> _findIbge({bool silent = false}) async {
    final code = await fetchIbgeCode('${_company['city'] ?? ''}', '${_company['state'] ?? ''}');
    if (!mounted) return;
    if (code != null) {
      setState(() => _ibge.text = code);
    } else if (!silent) {
      _toast(context, 'Não achei a cidade da empresa (${_company['city'] ?? '?'}/${_company['state'] ?? '?'}). Digite o código IBGE.', error: true);
    }
  }

  Future<void> _save() async {
    final cnpj = _digits(_cnpj.text);
    if (cnpj.length != 14) return _toast(context, 'CNPJ inválido.', error: true);
    if (_digits(_ibge.text).length != 7) return _toast(context, 'O código IBGE da cidade tem 7 números.', error: true);
    if (_digits(_cTribNac.text).length != 6) return _toast(context, 'O código de tributação nacional tem 6 números.', error: true);
    if (_env == 'producao' && _company['nfse']?['environment'] != 'producao') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ligar PRODUÇÃO?'),
          content: const Text('Em produção as notas têm valor fiscal e geram imposto. Faça antes uma nota no ambiente de teste.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('LIGAR PRODUÇÃO')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = 'save');
    try {
      await widget.repo.saveSettings(widget.companyId, {
        'cnpj': cnpj,
        'im': _digits(_im.text),
        'sendIM': _sendIM,
        'codMunIbge': _digits(_ibge.text),
        'opSimpNac': _opSimpNac,
        'regApTribSN': _regApTribSN,
        'regEspTrib': _regEspTrib,
        'cTribNac': _digits(_cTribNac.text),
        'cTribMun': _digits(_cTribMun.text),
        'cNBS': _digits(_cNBS.text),
        'pAliq': _pAliq.text.trim().replaceAll(',', '.'),
        'sendAliq': _sendAliq,
        'pTotTribSN': _pTotTribSN.text.trim().replaceAll(',', '.'),
        'issRetidoPadrao': _retidoPadrao,
        'serie': _digits(_serie.text).isEmpty ? '1' : _digits(_serie.text),
        'descTemplate': _desc.text.trim(),
        'environment': _env,
      });
      _company['nfse'] = {...?(_company['nfse'] as Map?), 'environment': _env};
      if (mounted) _toast(context, 'Configurações salvas.');
    } catch (e) {
      if (mounted) _toast(context, 'Erro ao salvar: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _pickCert() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pfx', 'p12']);
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    setState(() {
      _pfx = bytes;
      _pfxName = files.first.name;
    });
  }

  Future<void> _sendCert() async {
    if (_pfx == null) return _toast(context, 'Escolha o arquivo do certificado (.pfx).', error: true);
    if (_certPass.text.isEmpty) return _toast(context, 'Digite a senha do certificado.', error: true);
    setState(() => _busy = 'cert');
    final r = await widget.repo.uploadCertificate(
      companyId: widget.companyId,
      userId: widget.user.uid,
      pfx: _pfx!,
      password: _certPass.text,
    );
    if (!mounted) return;
    setState(() {
      _busy = null;
      _certPass.clear();
      if (r?['status'] == 'done') {
        _pfx = null;
        _pfxName = null;
      }
    });
    if (r == null) return _toast(context, 'O servidor não respondeu. Tente de novo.', error: true);
    _toast(context, '${r['message']}', error: r['status'] == 'error');
  }

  Future<void> _checkCity() async {
    setState(() => _busy = 'city');
    final r = await widget.repo.request(action: 'check_city', companyId: widget.companyId, userId: widget.user.uid);
    if (!mounted) return;
    setState(() => _busy = null);
    if (r == null) return _toast(context, 'O servidor não respondeu.', error: true);
    _toast(context, '${r['message']}', error: r['status'] == 'error');
  }

  Widget _section(MonPalette p, String title, String sub, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: AppTheme.font(fontSize: 15, fontWeight: FontWeight.w800, color: p.text)),
          if (sub.isNotEmpty) Text(sub, style: AppTheme.font(fontSize: 12, color: p.textSec)),
          const SizedBox(height: 12),
          ...children,
        ]),
      );

  Widget _row(List<Widget> items) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: LayoutBuilder(
          builder: (context, c) => c.maxWidth < 560
              ? Column(children: [for (final w in items) Padding(padding: const EdgeInsets.only(bottom: 10), child: w)])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: items[i]),
                  ],
                ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _section(p, 'Ambiente', 'Comece no TESTE: as notas de teste não têm valor fiscal.', [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'homologacao', label: Text('Teste (homologação)'), icon: Icon(Icons.science_rounded)),
              ButtonSegment(value: 'producao', label: Text('Produção (valendo)'), icon: Icon(Icons.verified_user_rounded)),
            ],
            selected: {_env},
            onSelectionChanged: (s) => setState(() => _env = s.first),
          ),
        ]),
        _section(p, 'Dados fiscais da empresa', 'Confira com o seu contador antes de emitir em produção.', [
          _row([
            TextField(controller: _cnpj, decoration: const InputDecoration(labelText: 'CNPJ do prestador')),
            TextField(controller: _im, decoration: const InputDecoration(labelText: 'Inscrição municipal')),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _sendIM,
            onChanged: (v) => setState(() => _sendIM = v),
            title: const Text('Enviar a inscrição municipal na nota'),
            subtitle: const Text('Algumas prefeituras exigem, outras recusam. Se der erro E0116, ligue; se der E0120, desligue.'),
          ),
          _row([
            TextField(
              controller: _ibge,
              decoration: InputDecoration(
                labelText: 'Código IBGE da cidade (7 números)',
                helperText: '${_company['city'] ?? ''}${_company['state'] != null ? '/${_company['state']}' : ''}',
                suffixIcon: IconButton(tooltip: 'Buscar pelo nome da cidade', onPressed: _findIbge, icon: const Icon(Icons.search_rounded)),
              ),
            ),
            DropdownButtonFormField<int>(
              initialValue: _opSimpNac,
              decoration: const InputDecoration(labelText: 'Regime'),
              items: const [
                DropdownMenuItem(value: 3, child: Text('Simples Nacional (ME/EPP)')),
                DropdownMenuItem(value: 2, child: Text('MEI')),
                DropdownMenuItem(value: 1, child: Text('Não optante (Lucro Presumido/Real)')),
              ],
              onChanged: (v) => setState(() => _opSimpNac = v ?? 3),
            ),
          ]),
          if (_opSimpNac == 3)
            _row([
              DropdownButtonFormField<int>(
                initialValue: _regApTribSN,
                decoration: const InputDecoration(labelText: 'Apuração no Simples'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Tudo pelo Simples (normal)')),
                  DropdownMenuItem(value: 2, child: Text('Federais pelo SN, ISS fora (sublimite)')),
                  DropdownMenuItem(value: 3, child: Text('Federais e ISS fora do SN')),
                ],
                onChanged: (v) => setState(() => _regApTribSN = v ?? 1),
              ),
              TextField(
                controller: _pTotTribSN,
                decoration: const InputDecoration(labelText: '% aproximado de tributos do Simples', hintText: '6,00'),
              ),
            ]),
          DropdownButtonFormField<int>(
            initialValue: _regEspTrib,
            decoration: const InputDecoration(labelText: 'Regime especial'),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Nenhum')),
              DropdownMenuItem(value: 3, child: Text('Microempresa municipal')),
              DropdownMenuItem(value: 2, child: Text('Estimativa')),
              DropdownMenuItem(value: 6, child: Text('Sociedade de profissionais')),
              DropdownMenuItem(value: 9, child: Text('Outros')),
            ],
            onChanged: (v) => setState(() => _regEspTrib = v ?? 0),
          ),
        ]),
        _section(p, 'Serviço (energia solar)', 'Códigos que vão em todas as notas. O padrão é instalação e montagem (14.06.01).', [
          _row([
            TextField(
              controller: _cTribNac,
              decoration: const InputDecoration(
                labelText: 'Código de tributação nacional (6 números)',
                helperText: '140601 = instalação e montagem • 070201 = execução de obra',
              ),
            ),
            TextField(controller: _cTribMun, decoration: const InputDecoration(labelText: 'Código municipal (se a prefeitura pedir)')),
          ]),
          _row([
            TextField(controller: _cNBS, decoration: const InputDecoration(labelText: 'Código NBS (9 números, opcional)')),
            TextField(controller: _serie, decoration: const InputDecoration(labelText: 'Série da DPS', helperText: 'Normalmente 1')),
          ]),
          _row([
            TextField(controller: _pAliq, decoration: const InputDecoration(labelText: 'Alíquota do ISS (%)', hintText: '5,00')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _sendAliq,
              onChanged: (v) => setState(() => _sendAliq = v),
              title: const Text('Informar a alíquota sempre'),
              subtitle: const Text('Desligado: só vai quando o ISS é retido.'),
            ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _retidoPadrao,
            onChanged: (v) => setState(() => _retidoPadrao = v),
            title: const Text('Marcar "ISS retido" por padrão ao emitir'),
          ),
          TextField(controller: _desc, maxLines: 2, decoration: const InputDecoration(labelText: 'Descrição padrão do serviço')),
        ]),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _busy != null ? null : _save,
            icon: const Icon(Icons.save_rounded),
            label: Text(_busy == 'save' ? 'SALVANDO…' : 'SALVAR CONFIGURAÇÕES'),
          ),
        ),
        const SizedBox(height: 18),
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: widget.repo.companyRef(widget.companyId).snapshots(),
          builder: (context, s) {
            final cert = (s.data?.data()?['nfse'] as Map?)?['cert'] as Map?;
            final validTo = DateTime.tryParse('${cert?['validTo'] ?? ''}');
            final expired = validTo != null && validTo.isBefore(DateTime.now());
            return _section(p, 'Certificado digital A1', 'Arquivo .pfx (ou .p12) da empresa e a senha dele. Fica guardado criptografado no servidor.', [
              if (cert != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Icon(expired ? Icons.error_rounded : Icons.verified_rounded, color: expired ? AppColors.error : AppColors.success),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${cert['cn'] ?? 'Certificado'}\n${expired ? 'VENCIDO em' : 'Válido até'} ${validTo != null ? DateFormat('dd/MM/yyyy').format(validTo) : '?'}',
                        style: AppTheme.font(fontSize: 13, color: p.text, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('Nenhum certificado enviado.', style: AppTheme.font(color: p.muted)),
                ),
              Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                OutlinedButton.icon(
                  onPressed: _busy != null ? null : _pickCert,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(_pfxName ?? (cert != null ? 'Trocar certificado' : 'Escolher arquivo .pfx')),
                ),
                SizedBox(
                  width: 240,
                  child: TextField(
                    controller: _certPass,
                    obscureText: true,
                    autofillHints: const [],
                    decoration: const InputDecoration(labelText: 'Senha do certificado', isDense: true),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _busy != null || _pfx == null ? null : _sendCert,
                  icon: const Icon(Icons.lock_rounded),
                  label: Text(_busy == 'cert' ? 'ENVIANDO…' : 'ENVIAR CERTIFICADO'),
                ),
              ]),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy != null || cert == null ? null : _checkCity,
                  icon: const Icon(Icons.location_city_rounded),
                  label: Text(_busy == 'city' ? 'CONSULTANDO…' : 'Consultar se a minha cidade emite pelo sistema nacional'),
                ),
              ),
            ]);
          },
        ),
      ]),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Aba Cidades e provedores (somente superAdmin)
// ═════════════════════════════════════════════════════════════════════════════
class _CitiesTab extends StatelessWidget {
  final NfseRepository repo;
  const _CitiesTab({required this.repo});

  Future<void> _edit(BuildContext context, [NfseCity? c]) =>
      showDialog(context: context, builder: (_) => _CityDialog(repo: repo, city: c));

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _GlobalSettingsCard(repo: repo),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: Text(
            'Cidades e estados onde a nota NÃO sai direto com o Governo. Para cada uma você escolhe por onde sai: Governo ou um serviço de API (quando for contratado).',
            style: AppTheme.font(fontSize: 12.5, color: p.textSec),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton.icon(onPressed: () => _edit(context), icon: const Icon(Icons.add_rounded), label: const Text('ADICIONAR')),
      ]),
      const SizedBox(height: 12),
      Expanded(
        child: StreamBuilder<List<NfseCity>>(
          stream: repo.cities(),
          builder: (context, snap) {
            if (snap.hasError) return Text('Erro: ${snap.error}', style: AppTheme.font(color: AppColors.error));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final list = snap.data!;
            if (list.isEmpty) return Center(child: Text('Nenhuma cidade na lista.', style: AppTheme.font(color: p.muted)));
            return ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: p.border),
              itemBuilder: (_, i) {
                final c = list[i];
                final blocked = c.effectiveStatus == 'blocked';
                return ListTile(
                  leading: Icon(c.isState ? Icons.map_rounded : Icons.location_city_rounded,
                      color: c.notDirect ? AppColors.warning : AppColors.success),
                  title: Text('${c.label}${c.ibge.isNotEmpty && !c.isState ? '  •  IBGE ${c.ibge}' : ''}',
                      style: AppTheme.font(fontWeight: FontWeight.w700, color: p.text)),
                  subtitle: Text(
                    [
                      blocked ? 'Fora do sistema nacional' : 'Emite pelo sistema nacional',
                      c.manualStatus != null ? '(marcado por você)' : (c.autoStatus != null ? '(consulta automática)' : ''),
                      if (c.note.isNotEmpty) c.note,
                    ].where((s) => s.isNotEmpty).join(' • '),
                    style: AppTheme.font(fontSize: 12, color: p.textSec),
                  ),
                  trailing: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    _chip(c.provider == 'api' ? 'Serviço de API' : 'Governo', c.provider == 'api' ? AppColors.info : AppColors.primary),
                    IconButton(tooltip: 'Editar', onPressed: () => _edit(context, c), icon: const Icon(Icons.edit_rounded, size: 18)),
                    IconButton(
                      tooltip: 'Remover da lista',
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Remover da lista?'),
                            content: Text('${c.label} volta a emitir direto com o Governo.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('REMOVER')),
                            ],
                          ),
                        );
                        if (ok == true) await repo.deleteCity(c.id);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                    ),
                  ]),
                );
              },
            );
          },
        ),
      ),
    ]);
  }
}

class _GlobalSettingsCard extends StatelessWidget {
  final NfseRepository repo;
  const _GlobalSettingsCard({required this.repo});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: repo.globalSettingsRef.snapshots(),
      builder: (context, s) {
        final v = Map<String, dynamic>.from((s.data?.data()?['versions'] as Map?) ?? {});
        final prod = (v['1'] as String?) ?? '1.01';
        final test = (v['2'] as String?) ?? '1.02';
        Future<void> set(String amb, String ver) =>
            repo.globalSettingsRef.set({'versions': {amb: ver}, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
        Widget pick(String label, String amb, String value) => Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: AppTheme.font(fontSize: 13, color: p.text)),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: value,
                items: const [
                  DropdownMenuItem(value: '1.01', child: Text('1.01')),
                  DropdownMenuItem(value: '1.02', child: Text('1.02')),
                ],
                onChanged: (x) => x == null ? null : set(amb, x),
              ),
            ]);
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Versão do leiaute do Governo', style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w800, color: p.text)),
            Text('Hoje: produção 1.01 e teste 1.02. Quando o Governo virar a produção para 1.02, troque aqui (vale para todas as contas).',
                style: AppTheme.font(fontSize: 12, color: p.textSec)),
            const SizedBox(height: 6),
            Wrap(spacing: 24, children: [pick('Produção:', '1', prod), pick('Teste:', '2', test)]),
          ]),
        );
      },
    );
  }
}

class _CityDialog extends StatefulWidget {
  final NfseRepository repo;
  final NfseCity? city;
  const _CityDialog({required this.repo, this.city});

  @override
  State<_CityDialog> createState() => _CityDialogState();
}

class _CityDialogState extends State<_CityDialog> {
  late final _city = TextEditingController(text: widget.city?.city ?? '');
  late final _uf = TextEditingController(text: widget.city?.uf ?? '');
  late final _ibge = TextEditingController(text: widget.city?.ibge ?? '');
  late final _note = TextEditingController(text: widget.city?.note ?? '');
  late bool _wholeState = widget.city?.isState ?? false;
  late String _status = widget.city?.manualStatus ?? 'blocked';
  late String _provider = widget.city?.provider ?? 'gov';
  bool _saving = false;

  Future<void> _save() async {
    final uf = _uf.text.trim().toUpperCase();
    if (uf.length != 2) return _toast(context, 'UF com 2 letras.', error: true);
    String ibge = _digits(_ibge.text);
    if (!_wholeState) {
      if (_city.text.trim().isEmpty) return _toast(context, 'Digite a cidade.', error: true);
      if (ibge.length != 7) ibge = await fetchIbgeCode(_city.text, uf) ?? '';
      if (!mounted) return;
      if (ibge.length != 7) return _toast(context, 'Não achei o código IBGE. Digite os 7 números.', error: true);
    }
    setState(() => _saving = true);
    final newId = _wholeState ? 'UF-$uf' : ibge;
    try {
      if (widget.city != null && widget.city!.id != newId) await widget.repo.deleteCity(widget.city!.id);
      await widget.repo.saveCity(
        id: newId,
        ibge: _wholeState ? '' : ibge,
        city: _wholeState ? '' : _city.text.trim(),
        uf: uf,
        manualStatus: _status == 'auto' ? null : _status,
        provider: _provider,
        note: _note.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _toast(context, 'Erro: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.city == null ? 'Adicionar cidade/estado' : 'Editar ${widget.city!.label}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _wholeState,
              onChanged: (v) => setState(() => _wholeState = v),
              title: const Text('Vale para o estado inteiro'),
            ),
            Row(children: [
              if (!_wholeState) ...[
                Expanded(flex: 3, child: TextField(controller: _city, decoration: const InputDecoration(labelText: 'Cidade'))),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: _uf,
                  maxLength: 2,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'UF', counterText: ''),
                ),
              ),
            ]),
            if (!_wholeState)
              TextField(
                controller: _ibge,
                decoration: const InputDecoration(labelText: 'Código IBGE (em branco = busco pelo nome)'),
              ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Situação'),
              items: const [
                DropdownMenuItem(value: 'blocked', child: Text('NÃO emite direto com o Governo')),
                DropdownMenuItem(value: 'ok', child: Text('Emite direto com o Governo')),
                DropdownMenuItem(value: 'auto', child: Text('Seguir a consulta automática')),
              ],
              onChanged: (v) => setState(() => _status = v ?? 'blocked'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _provider,
              decoration: const InputDecoration(labelText: 'Por onde a nota sai nesta cidade'),
              items: const [
                DropdownMenuItem(value: 'gov', child: Text('Governo (direto)')),
                DropdownMenuItem(value: 'api', child: Text('Serviço de API (em breve)')),
              ],
              onChanged: (v) => setState(() => _provider = v ?? 'gov'),
            ),
            if (_provider == 'api')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Nenhum serviço de API está ligado ainda: as notas desta cidade ficam bloqueadas com um aviso.',
                    style: AppTheme.font(fontSize: 12, color: AppColors.warning)),
              ),
            const SizedBox(height: 10),
            TextField(controller: _note, maxLines: 2, decoration: const InputDecoration(labelText: 'Observação')),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Fechar')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'SALVANDO…' : 'SALVAR')),
      ],
    );
  }
}
