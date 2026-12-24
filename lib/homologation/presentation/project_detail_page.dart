import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/utils/file_upload_guard.dart';
import '../../auth/domain/models/user_model.dart';
import '../data/homologation_pdf_service.dart';
import '../data/homologation_repository.dart';
import '../domain/homologation_calc.dart';
import '../domain/homologation_models.dart';
import 'project_wizard_page.dart';
import 'widgets/homolog_ui.dart';

/// Detalhe do projeto. Engenheiro: gera arquivos, muda status e libera. Solicitante: acompanha.
class ProjectDetailPage extends StatefulWidget {
  final UserModel user;
  final String projectId;
  final bool asEngineer;
  const ProjectDetailPage({super.key, required this.user, required this.projectId, required this.asEngineer});

  static Future<void> open(BuildContext context, UserModel user, String id, {required bool asEngineer}) =>
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ProjectDetailPage(user: user, projectId: id, asEngineer: asEngineer)));

  @override
  State<ProjectDetailPage> createState() => _ProjectDetailPageState();
}

class _ProjectDetailPageState extends State<ProjectDetailPage> {
  final _repo = HomologationRepository.instance;
  final _dt = DateFormat('dd/MM/yyyy HH:mm');
  final Set<String> _busy = {};

  Future<void> _run(String key, Future<void> Function() fn) async {
    setState(() => _busy.add(key));
    try {
      await fn();
    } catch (e) {
      if (mounted) snack(context, '$e'.replaceAll('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<EngineerProfile> _engineerOrWarn(HomologationProject p) async {
    final e = await _repo.getEngineer(p.companyId);
    if (!e.isComplete && mounted) {
      snack(context, 'Complete os dados do responsável técnico (aba "Responsável técnico") para o carimbo.', error: true);
    }
    return e;
  }

  Future<void> _generate(HomologationProject p, GeneratedDoc d) => _run('doc-${d.id}', () async {
        final e = await _engineerOrWarn(p);
        final bytes = await HomologationPdfService.build(d.id, p, e);
        if (mounted) await saveOrShareBytes(context, bytes, d.fileName, 'application/pdf');
      });

  Future<void> _zip(HomologationProject p) => _run('zip', () async {
        final e = await _engineerOrWarn(p);
        final bytes = await HomologationPdfService.buildZip(p, e);
        if (mounted) await saveOrShareBytes(context, bytes, HomologationPdfService.zipName(p), 'application/zip');
        if (p.status == HomologationStatus.enviado) {
          await _repo.updateStatus(p.id, HomologationStatus.emElaboracao);
        }
      });

  Future<void> _release(HomologationProject p) => _run('release', () async {
        final e = await _engineerOrWarn(p);
        final bytes = await HomologationPdfService.buildZip(p, e);
        await _repo.releaseFiles(
          companyId: p.companyId,
          projectId: p.id,
          zipBytes: bytes,
          zipName: HomologationPdfService.zipName(p),
        );
        if (mounted) snack(context, 'Arquivos liberados para o solicitante.');
      });

  Future<void> _changeStatus(HomologationProject p) async {
    var status = p.status;
    final note = TextEditingController(text: p.statusNote);
    final protocol = TextEditingController(text: p.energisaProtocol ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Atualizar status'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<HomologationStatus>(
                initialValue: status,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
                items: HomologationStatus.values
                    .where((s) => s != HomologationStatus.rascunho)
                    .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                    .toList(),
                onChanged: (v) => setD(() => status = v ?? status),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: protocol,
                decoration: const InputDecoration(labelText: 'Nº do projeto na Energisa (AWGPE)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'Recado / pendência (o solicitante vê)', border: OutlineInputBorder()),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _run('status', () => _repo.updateStatus(p.id, status, note: note.text.trim(), protocol: protocol.text.trim()));
    }
  }

  Future<void> _attachEnergisa(HomologationProject p) async {
    final kind = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Qual documento?'),
        children: [
          for (final k in HomologationFile.engineerKinds)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, k), child: Text(HomologationFile.kindLabels[k]!)),
        ],
      ),
    );
    if (kind == null || !mounted) return;
    final files = await FileUploadGuard.pickValidatedFiles(context);
    if (files.isEmpty) return;
    await _run('attach', () async {
      final f = files.first;
      await _repo.uploadFile(
        companyId: p.companyId,
        projectId: p.id,
        kind: kind,
        fileName: f.name,
        bytes: f.bytes,
        uploadedBy: widget.user.uid,
      );
      // Cada retorno da Energisa avança o status sozinho
      final next = const {
        'protocolo': HomologationStatus.protocolado,
        'carta': HomologationStatus.deferido,
        'orcamento': HomologationStatus.orcamento,
        'relacionamento': HomologationStatus.orcamento,
        'vistoria': HomologationStatus.ligado,
      }[kind];
      if (next != null && next.index > p.status.index) await _repo.updateStatus(p.id, next);
    });
  }

  Widget _kv(String k, String v) {
    final p = MonPalette(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 170, child: Text(k, style: AppTheme.font(fontSize: 12, color: p.textSec))),
        Expanded(child: Text(v.isEmpty ? '—' : v, style: AppTheme.font(fontSize: 13, color: p.text))),
      ]),
    );
  }

  Widget _summary(HomologationProject p) => HomologCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Resumo do projeto', icon: Icons.summarize_rounded),
          _kv('Titular', '${p.holderName} • ${p.holderDocument}'),
          _kv('UC', p.newConnection ? 'Ligação nova' : p.ucNumber),
          _kv('Endereço', p.fullAddress),
          _kv('Padrão', '${p.connectionType} ${p.voltage} V • disjuntor ${p.breakerA} A • cabo ${HomologationCalc.fmtMm2(p.cableMm2)} mm²'),
          _kv('Módulos', '${p.moduleQty} x ${p.moduleBrand} ${p.moduleModel} ${p.modulePowerW.toStringAsFixed(0)} W = ${p.moduleKwp.toStringAsFixed(2)} kWp'),
          _kv('Inversor', '${p.inverterQty} x ${p.inverterBrand} ${p.inverterModel} ${p.inverterPowerKw} kW'),
          _kv('Solicitante', p.requesterName),
          if (p.submittedAt != null) _kv('Enviado em', _dt.format(p.submittedAt!)),
          if (p.energisaProtocol?.isNotEmpty == true) _kv('Nº Energisa', p.energisaProtocol!),
          if (p.notes.isNotEmpty) _kv('Observações', p.notes),
        ]),
      );

  Widget _timeline(HomologationProject p) {
    final pal = MonPalette(context);
    final steps = HomologationStatus.values
        .where((s) => s != HomologationStatus.rascunho && s != HomologationStatus.cancelado && s != HomologationStatus.pendencia)
        .toList();
    return HomologCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: SectionTitle('Andamento', icon: Icons.timeline_rounded)),
          statusChip(p.status),
        ]),
        if (p.statusNote.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (p.status == HomologationStatus.pendencia ? AppColors.warning : AppColors.info).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('Recado do engenheiro: ${p.statusNote}', style: AppTheme.font(fontSize: 13, color: pal.text)),
          ),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in steps)
            Chip(
              avatar: Icon(
                s.index <= p.status.index && p.status != HomologationStatus.cancelado
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 16,
                color: s.index <= p.status.index ? AppColors.success : pal.muted,
              ),
              label: Text(s.label, style: AppTheme.font(fontSize: 12, color: pal.text)),
            ),
        ]),
      ]),
    );
  }

  Widget _filesCard(HomologationProject p, {required bool engineerFiles}) {
    final list = p.files.where((f) => HomologationFile.engineerKinds.contains(f.kind) == engineerFiles).toList();
    return HomologCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: SectionTitle(engineerFiles ? 'Retornos da Energisa' : 'Arquivos do solicitante',
                icon: engineerFiles ? Icons.mark_email_read_rounded : Icons.folder_open_rounded,
                subtitle: engineerFiles ? 'Protocolo, carta, orçamento, relacionamento, ${'TRT/ART'}' : null),
          ),
          if (engineerFiles && widget.asEngineer)
            FilledButton.tonalIcon(
              onPressed: _busy.contains('attach') ? null : () => _attachEnergisa(p),
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Anexar'),
            ),
        ]),
        if (list.isEmpty) Text('Nenhum arquivo ainda.', style: AppTheme.font(fontSize: 12, color: MonPalette(context).muted)),
        for (final f in list)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(f.label),
            subtitle: Text('${f.name} • ${_dt.format(f.uploadedAt)}', maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openUrl(f.url),
          ),
      ]),
    );
  }

  Widget _generatedCard(HomologationProject p) {
    final checks = HomologationCalc.checks(p);
    final pal = MonPalette(context);
    return HomologCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
            child: SectionTitle('Arquivos para a Energisa', icon: Icons.picture_as_pdf_rounded, subtitle: 'Gerados a partir dos dados do projeto'),
          ),
          FilledButton.icon(
            onPressed: _busy.contains('zip') ? null : () => _zip(p),
            icon: _busy.contains('zip')
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.folder_zip_rounded, size: 18),
            label: const Text('Baixar ZIP'),
          ),
        ]),
        for (final c in checks)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(c.isError ? Icons.error_rounded : Icons.warning_amber_rounded,
                  size: 16, color: c.isError ? AppColors.error : AppColors.warning),
              const SizedBox(width: 6),
              Expanded(child: Text(c.message, style: AppTheme.font(fontSize: 12, color: pal.text))),
            ]),
          ),
        const SizedBox(height: 6),
        for (final d in HomologationPdfService.docsFor(p))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined, color: AppColors.primary),
            title: Text(d.title),
            subtitle: Text(d.description),
            trailing: _busy.contains('doc-${d.id}')
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : IconButton(icon: const Icon(Icons.download_rounded), onPressed: () => _generate(p, d)),
          ),
        const Divider(height: 24),
        Row(children: [
          Icon(p.filesReleased ? Icons.lock_open_rounded : Icons.lock_rounded,
              color: p.filesReleased ? AppColors.success : pal.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              p.filesReleased ? 'O solicitante pode baixar estes arquivos.' : 'O solicitante não vê estes arquivos.',
              style: AppTheme.font(fontSize: 13, color: pal.text),
            ),
          ),
          if (_busy.contains('release'))
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else if (p.filesReleased)
            TextButton(onPressed: () => _run('release', () => _repo.revokeRelease(p.id)), child: const Text('Tirar acesso'))
          else
            OutlinedButton.icon(
              onPressed: () => _release(p),
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('Liberar para o solicitante'),
            ),
        ]),
      ]),
    );
  }

  Widget _releasedForRequester(HomologationProject p) {
    if (!p.filesReleased) return const SizedBox.shrink();
    return StreamBuilder<Map<String, dynamic>?>(
      stream: _repo.releaseStream(p.id),
      builder: (context, s) {
        final url = s.data?['zipUrl'] as String?;
        if (url == null) return const SizedBox.shrink();
        return HomologCard(
          child: Row(children: [
            const Icon(Icons.folder_zip_rounded, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text('O engenheiro liberou os arquivos do projeto.',
                  style: AppTheme.font(fontSize: 13, color: MonPalette(context).text)),
            ),
            FilledButton(onPressed: () => openUrl(url), child: const Text('Baixar')),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = MonPalette(context);
    return StreamBuilder<HomologationProject?>(
      stream: _repo.projectStream(widget.projectId),
      builder: (context, snap) {
        final p = snap.data;
        return Scaffold(
          backgroundColor: pal.bg,
          appBar: AppBar(
            backgroundColor: pal.card,
            foregroundColor: pal.text,
            title: Text(p?.holderName.isNotEmpty == true ? p!.holderName : 'Projeto',
                style: AppTheme.font(fontSize: 16, fontWeight: FontWeight.w700, color: pal.text)),
            actions: [
              if (p != null)
                TextButton.icon(
                  onPressed: () => ProjectWizardPage.open(context, widget.user, project: p),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(widget.asEngineer || p.status == HomologationStatus.pendencia ? 'Editar dados' : 'Ver dados'),
                ),
              if (p != null && widget.asEngineer)
                TextButton.icon(
                  onPressed: () => _changeStatus(p),
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('Status'),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: p == null
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(builder: (context, c) {
                  final wide = c.maxWidth > 980;
                  final left = [
                    _timeline(p),
                    const SizedBox(height: 14),
                    _summary(p),
                    const SizedBox(height: 14),
                    _filesCard(p, engineerFiles: false),
                  ];
                  final right = [
                    if (widget.asEngineer) ...[_generatedCard(p), const SizedBox(height: 14)],
                    if (!widget.asEngineer) ...[_releasedForRequester(p), const SizedBox(height: 14)],
                    if (widget.asEngineer || p.filesReleased) _filesCard(p, engineerFiles: true),
                  ];
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: wide
                        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(child: Column(children: left)),
                            const SizedBox(width: 14),
                            Expanded(child: Column(children: right)),
                          ])
                        : Column(children: [...left, const SizedBox(height: 14), ...right]),
                  );
                }),
        );
      },
    );
  }
}
