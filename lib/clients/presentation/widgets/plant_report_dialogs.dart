import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../auth/domain/models/user_model.dart';
import '../../../suppliers/presentation/widgets/company_whatsapp_connect_dialog.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Relatório diário das usinas pelo WhatsApp.
// O envio fica no mavis-bot; aqui o admin escolhe por qual número sai e cada
// usuário conecta o próprio WhatsApp. Pedidos ao bot: plant_report_requests.
// ─────────────────────────────────────────────────────────────────────────────

const _bg = Color(0xFF0F172A);
const _card = Color(0xFF1E293B);
const _border = Color(0xFF334155);
const _muted = Color(0xFF94A3B8);
const _green = Color(0xFF10B981);
const _amber = Color(0xFFF59E0B);
const _red = Color(0xFFEF4444);

const senderLabels = {
  'seller': 'Vendedor que fechou a venda',
  'admin': 'Meu número (admin da conta)',
  'company': 'Número da empresa',
  'report': 'Número novo só para os relatórios',
};

const _reportNumberTitle = 'Número dos relatórios das usinas';
const _reportNumberSubtitle = 'Um número só para enviar os relatórios aos clientes';
const _reportNumberConnected =
    'Número dos relatórios conectado. O bot só envia os relatórios e só reage às palavras SEMANAL, MENSAL, RELATÓRIO e PARAR: outras conversas não são respondidas.';
const _reportNumberDisconnected =
    'Use um chip/número novo, só para os relatórios. Escaneie o QR Code com o WhatsApp desse número (Aparelhos conectados › Conectar aparelho).';

void showReportNumberConnect(BuildContext context, String companyId) => CompanyWhatsappConnectDialog.show(
      context,
      companyId: companyId,
      reportNumber: true,
      title: _reportNumberTitle,
      subtitle: _reportNumberSubtitle,
      connectedText: _reportNumberConnected,
      disconnectedText: _reportNumberDisconnected,
    );

TextStyle _t(double size, {Color color = Colors.white, FontWeight weight = FontWeight.w500}) =>
    GoogleFonts.inter(fontSize: size, color: color, fontWeight: weight);

Widget _waChip(String? status) {
  final open = status == 'open';
  final c = open ? _green : (status == 'qrcode' ? _amber : _muted);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
    child: Text(open ? 'Conectado' : (status == 'qrcode' ? 'Aguardando QR' : 'Não conectado'),
        style: _t(11, color: c, weight: FontWeight.w700)),
  );
}

/// Pede uma ação ao bot e devolve a resposta (ou null se demorar demais).
Future<Map<String, dynamic>?> requestPlantReportAction({
  required String companyId,
  required String clientId,
  required String action,
  required String requestedBy,
}) async {
  final ref = await FirebaseFirestore.instance.collection('plant_report_requests').add({
    'companyId': companyId,
    'clientId': clientId,
    'action': action,
    'requestedBy': requestedBy,
    'status': 'pending',
    'createdAt': FieldValue.serverTimestamp(),
  });
  try {
    final snap = await ref
        .snapshots()
        .firstWhere((s) => ['done', 'error'].contains(s.data()?['status']))
        .timeout(const Duration(seconds: 90));
    return snap.data();
  } on TimeoutException {
    return null;
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Configuração (botão "RELATÓRIO DIÁRIO" em Clientes)
// ═════════════════════════════════════════════════════════════════════════════
class PlantReportSettingsDialog extends StatefulWidget {
  final UserModel user;
  const PlantReportSettingsDialog({super.key, required this.user});

  static Future<void> show(BuildContext context, UserModel user) =>
      showDialog(context: context, builder: (_) => PlantReportSettingsDialog(user: user));

  @override
  State<PlantReportSettingsDialog> createState() => _PlantReportSettingsDialogState();
}

class _PlantReportSettingsDialogState extends State<PlantReportSettingsDialog> {
  String get _cid => widget.user.effectiveCompanyId;
  DocumentReference<Map<String, dynamic>> get _companyRef =>
      FirebaseFirestore.instance.collection('companies').doc(_cid);

  Future<void> _save(Map<String, dynamic> patch) async {
    await _companyRef.set({
      'plantReport': {...patch, 'adminUserId': widget.user.uid, 'updatedAt': FieldValue.serverTimestamp()},
    }, SetOptions(merge: true));
  }

  void _connectMine() => CompanyWhatsappConnectDialog.show(
        context,
        companyId: _cid,
        userId: widget.user.uid,
        title: 'Meu WhatsApp (relatório das usinas)',
        subtitle: 'O seu número envia o relatório dos seus clientes',
        connectedText:
            'Seu WhatsApp está conectado. O bot só envia os relatórios e só reage às palavras SEMANAL, MENSAL, RELATÓRIO e PARAR: suas outras conversas não são respondidas.',
        disconnectedText:
            'Escaneie o QR Code com o seu WhatsApp (Aparelhos conectados › Conectar aparelho). O bot só envia os relatórios e só reage às palavras SEMANAL, MENSAL, RELATÓRIO e PARAR.',
      );

  void _connectCompany() => CompanyWhatsappConnectDialog.show(context, companyId: _cid);

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.user.isAdmin;
    return Dialog(
      backgroundColor: _bg,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: _border)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(color: _amber.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.summarize_rounded, color: _amber),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Relatório da usina (semanal ou mensal)', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                  Text('Geração, desempenho e clima no WhatsApp do cliente, com a logo da sua empresa',
                      style: _t(12, color: _muted)),
                ]),
              ),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: _muted)),
            ]),
            const SizedBox(height: 18),

            // ── Meu WhatsApp ─────────────────────────────────────────────
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance.collection('users').doc(widget.user.uid).snapshots(),
              builder: (context, snap) {
                final st = snap.data?.data()?['whatsappStatus'] as String?;
                return _box(Row(children: [
                  const Icon(Icons.smartphone_rounded, color: _green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Text('Meu WhatsApp', style: _t(14, weight: FontWeight.w700)), const SizedBox(width: 8), _waChip(st)]),
                      const SizedBox(height: 2),
                      Text('Necessário para os relatórios saírem pelo seu número.', style: _t(12, color: _muted)),
                    ]),
                  ),
                  OutlinedButton(onPressed: _connectMine, child: Text(st == 'open' ? 'GERENCIAR' : 'CONECTAR')),
                ]));
              },
            ),

            if (isAdmin) ...[
              const SizedBox(height: 14),
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _companyRef.snapshots(),
                builder: (context, snap) {
                  final data = snap.data?.data() ?? {};
                  final cfg = Map<String, dynamic>.from(data['plantReport'] as Map? ?? {});
                  final enabled = cfg['enabled'] != false;
                  final sender = (cfg['sender'] as String?) ?? 'seller';
                  final hour = (cfg['hour'] as num?)?.toInt() ?? 18;
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('Envio automático ligado', style: _t(14, weight: FontWeight.w700))),
                        Switch(value: enabled, activeThumbColor: _green, onChanged: (v) => _save({'enabled': v})),
                      ]),
                      Text('Desligado, nenhum cliente recebe o relatório automático (o cliente ainda pode pedir com RELATÓRIO).',
                          style: _t(12, color: _muted)),
                      const SizedBox(height: 14),
                      Row(children: [
                        Text('Horário do envio (no fuso do estado de cada cliente):', style: _t(13)),
                        const SizedBox(width: 10),
                        DropdownButton<int>(
                          value: hour,
                          dropdownColor: _card,
                          style: _t(13, weight: FontWeight.w700),
                          items: [for (var h = 15; h <= 21; h++) DropdownMenuItem(value: h, child: Text('${h}h'))],
                          onChanged: (v) => v == null ? null : _save({'hour': v}),
                        ),
                      ]),
                    ])),
                    const SizedBox(height: 14),
                    _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Por qual número o relatório sai', style: _t(14, weight: FontWeight.w700)),
                      Text('Vale para todos os clientes. Na ficha de cada cliente dá para trocar só para ele. '
                          'Se o número escolhido não estiver conectado, sai pelo seu e, depois, pelo da empresa.',
                          style: _t(12, color: _muted)),
                      const SizedBox(height: 8),
                      for (final e in senderLabels.entries)
                        RadioListTile<String>(
                          value: e.key,
                          groupValue: sender,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          activeColor: _amber,
                          title: Text(e.value, style: _t(13)),
                          subtitle: e.key == 'company'
                              ? Row(children: [
                                  _waChip(data['whatsappStatus'] as String?),
                                  TextButton(onPressed: _connectCompany, child: const Text('Conectar número da empresa')),
                                ])
                              : e.key == 'report'
                                  ? StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                                      stream: FirebaseFirestore.instance.collection('report_whatsapp').doc(_cid).snapshots(),
                                      builder: (context, rs) => Row(children: [
                                        _waChip(rs.data?.data()?['whatsappStatus'] as String?),
                                        TextButton(
                                            onPressed: () => showReportNumberConnect(context, _cid),
                                            child: const Text('Escanear QR Code do número novo')),
                                      ]),
                                    )
                                  : null,
                          onChanged: (v) => _save({'sender': v}),
                        ),
                    ])),
                  ]);
                },
              ),
              const SizedBox(height: 14),
              _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('WhatsApp da equipe', style: _t(14, weight: FontWeight.w700)),
                Text('Cada vendedor conecta o próprio número em Clientes › Relatório da usina.', style: _t(12, color: _muted)),
                const SizedBox(height: 8),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance.collection('users').where('companyId', isEqualTo: _cid).snapshots(),
                  builder: (context, snap) {
                    final users = (snap.data?.docs ?? []).where((d) => d.data()['isActive'] != false).toList()
                      ..sort((a, b) => '${a.data()['name']}'.compareTo('${b.data()['name']}'));
                    if (users.isEmpty) return Text('Nenhum usuário encontrado.', style: _t(12, color: _muted));
                    return Column(children: [
                      for (final u in users)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            const Icon(Icons.person_rounded, size: 18, color: _muted),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${u.data()['name'] ?? u.data()['email'] ?? '—'}', style: _t(13))),
                            _waChip(u.data()['whatsappStatus'] as String?),
                          ]),
                        ),
                    ]);
                  },
                ),
              ])),
            ],
            const SizedBox(height: 14),
            _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Como o cliente controla', style: _t(14, weight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('• No convite, responde SEMANAL ou MENSAL: ativa e já recebe o primeiro.\n'
                  '• A contagem começa no dia do aceite (semanal a cada 7 dias; mensal todo mês no mesmo dia).\n'
                  '• RELATÓRIO: recebe o parcial na hora. PARAR: deixa de receber.\n'
                  '• Se 3 relatórios seguidos não forem lidos, ou não forem entregues, o envio pausa sozinho.\n'
                  '• Ative cliente por cliente no ícone ☀ da lista de clientes.',
                  style: _t(12.5, color: const Color(0xFFCBD5E1))),
            ])),
          ]),
        ),
      ),
    );
  }

  Widget _box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _border)),
        child: child,
      );
}

// ═════════════════════════════════════════════════════════════════════════════
// Relatório de um cliente (ícone ☀ na lista)
// ═════════════════════════════════════════════════════════════════════════════
class ClientPlantReportDialog extends StatefulWidget {
  final String clientId;
  final UserModel user;
  const ClientPlantReportDialog({super.key, required this.clientId, required this.user});

  static Future<void> show(BuildContext context, {required String clientId, required UserModel user}) =>
      showDialog(context: context, builder: (_) => ClientPlantReportDialog(clientId: clientId, user: user));

  @override
  State<ClientPlantReportDialog> createState() => _ClientPlantReportDialogState();
}

class _ClientPlantReportDialogState extends State<ClientPlantReportDialog> {
  String? _busy;
  static final _fmt = DateFormat('dd/MM HH:mm');

  DocumentReference<Map<String, dynamic>> get _ref =>
      FirebaseFirestore.instance.collection('clients').doc(widget.clientId);

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? _red : _green));
  }

  Future<void> _ask(String action, String companyId) async {
    setState(() => _busy = action);
    try {
      final r = await requestPlantReportAction(
          companyId: companyId, clientId: widget.clientId, action: action, requestedBy: widget.user.uid);
      if (!mounted) return;
      if (r == null) {
        _toast('O bot não respondeu. Verifique se o mavis-bot está online.', error: true);
      } else {
        _toast((r['message'] ?? 'Feito.').toString(), error: r['status'] == 'error');
      }
    } catch (e) {
      if (mounted) _toast('Erro: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _setStatus(String status, String phone, {String? frequency}) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    await _ref.set({
      'plantReport': {
        'status': status,
        if (frequency != null) 'frequency': frequency,
        // Ativado pelo admin: o bot agenda a partir de hoje.
        if (status == 'active') 'nextDueDay': null,
        if (status == 'active') 'anchorDay': null,
        if (status == 'active') 'pausedReason': null,
        if (status == 'active') 'unreadStreak': 0,
        if (digits.length >= 8) 'phone8': digits.substring(digits.length - 8),
        if (status == 'active') 'activatedAt': FieldValue.serverTimestamp(),
        if (status == 'active') 'activatedVia': 'admin:${widget.user.name}',
        if (status == 'stopped') 'stoppedAt': FieldValue.serverTimestamp(),
        if (status == 'stopped') 'stoppedVia': 'admin:${widget.user.name}',
      },
    }, SetOptions(merge: true));
  }

  Future<void> _setFrequency(String v) =>
      _ref.set({'plantReport': {'frequency': v, 'nextDueDay': null, 'anchorDay': null}}, SetOptions(merge: true));

  String get _cid => widget.user.effectiveCompanyId;

  Future<void> _setOverride(String? v) async {
    await _ref.set({'plantReport': {'senderOverride': v}}, SetOptions(merge: true));
    if (!mounted || (v != 'company' && v != 'admin' && v != 'report')) return;
    // Escolheu um número que precisa estar conectado: se não estiver, já abre o QR Code.
    final doc = await _senderRef(v!).get();
    if (!mounted) return;
    if (doc.data()?['whatsappStatus'] != 'open') _connect(v);
  }

  DocumentReference<Map<String, dynamic>> _senderRef(String sender) {
    final fs = FirebaseFirestore.instance;
    if (sender == 'company') return fs.collection('companies').doc(_cid);
    if (sender == 'report') return fs.collection('report_whatsapp').doc(_cid);
    return fs.collection('users').doc(widget.user.uid);
  }

  void _connect(String sender) {
    if (sender == 'report') {
      showReportNumberConnect(context, _cid);
    } else if (sender == 'company') {
      CompanyWhatsappConnectDialog.show(context, companyId: _cid);
    } else {
      CompanyWhatsappConnectDialog.show(
        context,
        companyId: _cid,
        userId: widget.user.uid,
        title: 'Meu WhatsApp (relatório das usinas)',
        subtitle: 'O seu número envia o relatório dos seus clientes',
        connectedText:
            'Seu WhatsApp está conectado. O bot só envia os relatórios e só reage às palavras SEMANAL, MENSAL, RELATÓRIO e PARAR: suas outras conversas não são respondidas.',
        disconnectedText:
            'Escaneie o QR Code com o seu WhatsApp (Aparelhos conectados › Conectar aparelho). O bot só envia os relatórios e só reage às palavras SEMANAL, MENSAL, RELATÓRIO e PARAR.',
      );
    }
  }

  Widget _senderStatus(String sender) {
    final ref = _senderRef(sender);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ref.snapshots(),
      builder: (context, snap) {
        final st = snap.data?.data()?['whatsappStatus'] as String?;
        return Row(children: [
          _waChip(st),
          const SizedBox(width: 6),
          TextButton.icon(
            onPressed: () => _connect(sender),
            icon: const Icon(Icons.qr_code_2_rounded, size: 16),
            label: Text(st == 'open' ? 'Ver conexão' : 'Escanear QR Code'),
          ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _bg,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: _border)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _ref.snapshots(),
          builder: (context, snap) {
            final c = snap.data?.data() ?? {};
            final pr = Map<String, dynamic>.from(c['plantReport'] as Map? ?? {});
            final status = (pr['status'] as String?) ?? 'off';
            final phone = (c['phone'] ?? '').toString();
            final companyId = (c['companyId'] ?? widget.user.effectiveCompanyId).toString();
            final name = (c['name'] ?? 'Cliente').toString();
            final freq = (pr['frequency'] as String?) ?? 'weekly';
            final freqLabel = freq == 'monthly' ? 'Mensal' : 'Semanal';
            final nextDue = pr['nextDueDay'] as String?;
            String dm(String d) => '${d.substring(8, 10)}/${d.substring(5, 7)}';
            final (label, color) = switch (status) {
              'active' => ('Ativo: $freqLabel${nextDue != null ? ' • próximo envio ${dm(nextDue)}' : ' • primeiro envio hoje'}', _green),
              'invited' => ('Convite enviado: aguardando o cliente responder SEMANAL ou MENSAL', _amber),
              'paused' => (
                  pr['pausedReason'] == 'undelivered'
                      ? 'Pausado: os relatórios não estão sendo entregues (número sem WhatsApp ou bloqueado)'
                      : 'Pausado: o cliente não está lendo os relatórios (3 seguidos sem leitura)',
                  _amber
                ),
              'stopped' => ('Parou: o cliente pediu para não receber', _red),
              _ => ('Desativado', _muted),
            };
            DateTime? ts(String k) => pr[k] is Timestamp ? (pr[k] as Timestamp).toDate() : null;
            final busy = _busy != null;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  const Icon(Icons.wb_sunny_rounded, color: _amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Relatório da usina', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                      Text(name, style: _t(13, color: _muted)),
                    ]),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: _muted)),
                ]),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: _t(13.5, color: color, weight: FontWeight.w700)),
                    if (ts('lastSentAt') != null)
                      Text('Último envio: ${_fmt.format(ts('lastSentAt')!)}'
                          '${pr['lastSenderName'] != null ? ' por ${pr['lastSenderName']}' : ''}',
                          style: _t(12, color: const Color(0xFFCBD5E1))),
                    if (pr['lastError'] != null)
                      Text(
                          pr['lastError'] == 'no_sender'
                              ? '⚠ Não enviou: nenhum WhatsApp conectado (vendedor, admin ou empresa).'
                              : '⚠ ${pr['lastError']}',
                          style: _t(12, color: _red)),
                  ]),
                ),
                const SizedBox(height: 12),
                if (phone.replaceAll(RegExp(r'\D'), '').length < 10)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text('⚠ Cadastre o telefone (WhatsApp) do cliente para enviar o relatório.', style: _t(12.5, color: _amber)),
                  )
                else
                  Text('WhatsApp do cliente: $phone', style: _t(12.5, color: _muted)),
                const SizedBox(height: 8),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('monitoring_plants')
                      .where('companyId', isEqualTo: companyId)
                      .where('clientId', isEqualTo: widget.clientId)
                      .snapshots(),
                  builder: (context, ps) {
                    final plants = ps.data?.docs ?? [];
                    return Text(
                      plants.isEmpty
                          ? '⚠ Nenhuma usina vinculada. Vincule em Monitoramento › "+ vincular cliente".'
                          : 'Usinas: ${plants.map((p) => p.data()['name']).join(', ')}',
                      style: _t(12.5, color: plants.isEmpty ? _amber : const Color(0xFFCBD5E1)),
                    );
                  },
                ),
                const SizedBox(height: 16),
                if (widget.user.isAdmin) ...[
                  Text('Frequência', style: _t(12.5, color: _muted)),
                  DropdownButton<String>(
                    value: freq,
                    isExpanded: true,
                    dropdownColor: _card,
                    style: _t(13),
                    items: const [
                      DropdownMenuItem(value: 'weekly', child: Text('Semanal (a cada 7 dias)')),
                      DropdownMenuItem(value: 'monthly', child: Text('Mensal (todo mês no mesmo dia)')),
                    ],
                    onChanged: (v) => v == null ? null : _setFrequency(v),
                  ),
                  const SizedBox(height: 10),
                  Text('Enviar por', style: _t(12.5, color: _muted)),
                  DropdownButton<String?>(
                    value: pr['senderOverride'] as String?,
                    isExpanded: true,
                    dropdownColor: _card,
                    style: _t(13),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Padrão da empresa')),
                      for (final e in senderLabels.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: _setOverride,
                  ),
                  if (['company', 'admin', 'report'].contains(pr['senderOverride']))
                    _senderStatus(pr['senderOverride'] as String),
                  const SizedBox(height: 14),
                ],
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (status == 'paused')
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _green),
                      onPressed: busy ? null : () => _setStatus('active', phone),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: const Text('REATIVAR'),
                    ),
                  if (status != 'active' && status != 'paused')
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _green),
                      onPressed: busy ? null : () => _ask('invite', companyId),
                      icon: _busy == 'invite' ? _spin() : const Icon(Icons.send_rounded, size: 16),
                      label: Text(status == 'invited' ? 'REENVIAR CONVITE' : 'ENVIAR CONVITE'),
                    ),
                  if (status != 'active' && status != 'paused')
                    OutlinedButton(
                      onPressed: busy ? null : () => _setStatus('active', phone, frequency: freq),
                      child: Text('CLIENTE JÁ AUTORIZOU (${freqLabel.toUpperCase()})'),
                    ),
                  if (status == 'active')
                    FilledButton.icon(
                      onPressed: busy ? null : () => _ask('send_now', companyId),
                      icon: _busy == 'send_now' ? _spin() : const Icon(Icons.bolt_rounded, size: 16),
                      label: const Text('ENVIAR PARCIAL AGORA'),
                    ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => _ask('preview', companyId),
                    icon: _busy == 'preview' ? _spin() : const Icon(Icons.visibility_rounded, size: 16),
                    label: const Text('PRÉVIA NO MEU WHATSAPP'),
                  ),
                  if (status == 'active' || status == 'invited' || status == 'paused')
                    TextButton(
                      onPressed: busy ? null : () => _setStatus('stopped', phone),
                      child: const Text('DESATIVAR', style: TextStyle(color: _red)),
                    ),
                ]),
                const SizedBox(height: 14),
                Text(
                    'O convite pede para o cliente responder SEMANAL ou MENSAL (e salvar o contato). A qualquer momento ele '
                    'pode mandar SEMANAL/MENSAL para trocar, RELATÓRIO para receber o parcial ou PARAR para deixar de receber.',
                    style: _t(11.5, color: _muted)),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _spin() => const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white));
}
