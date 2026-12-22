import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/utils/file_upload_guard.dart';
import '../../auth/domain/models/user_model.dart';
import '../../clients/data/repositories/client_repository.dart';
import '../../clients/domain/models/client_model.dart';
import '../data/repositories/technical_visit_repository.dart';
import '../domain/models/technical_visit_model.dart';

class TechnicalVisitsView extends StatefulWidget {
  final UserModel? currentUser;
  final ValueChanged<TechnicalVisitModel>? onCreateProposalFromVisit;

  const TechnicalVisitsView({
    super.key,
    this.currentUser,
    this.onCreateProposalFromVisit,
  });

  @override
  State<TechnicalVisitsView> createState() => _TechnicalVisitsViewState();
}

class _TechnicalVisitsViewState extends State<TechnicalVisitsView> {
  final TechnicalVisitRepository _repo = TechnicalVisitRepository();
  final ClientRepository _clientRepo = ClientRepository();
  final TextEditingController _searchCtrl = TextEditingController();
  TechnicalVisitStatus? _statusFilter;
  String _searchQuery = '';

  String get _companyId => widget.currentUser?.effectiveCompanyId ?? '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 760;
        return SizedBox(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          child: Container(
            color: const Color(0xFF0F172A),
            padding: EdgeInsets.all(isMobile ? 14 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(isMobile),
                const SizedBox(height: 16),
                _buildFilterBar(isMobile),
                const SizedBox(height: 16),
                Expanded(child: _buildList(isMobile)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(bool isMobile) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0EA5E9).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
            ),
          ),
          child: const Icon(
            Icons.engineering_rounded,
            color: Color(0xFF38BDF8),
            size: 24,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Visitas Técnicas',
                style: GoogleFonts.outfit(
                  color: Colors.white,
                  fontSize: isMobile ? 20 : 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Registros de vistoria em campo, fotos, PDFs, pacotes ZIP e observações por cliente',
                style: GoogleFonts.inter(
                  color: const Color(0xFF94A3B8),
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
        ElevatedButton.icon(
          onPressed: () => _openVisitFormDialog(),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(
            isMobile ? 'NOVA VISITA' : 'NOVA VISITA TÉCNICA',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF6366F1),
            foregroundColor: Colors.white,
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 12 : 18,
              vertical: 12,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterBar(bool isMobile) {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: isMobile ? double.infinity : 340,
          child: TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Buscar por cliente, título, UC ou observação...',
              hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
              prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94A3B8), size: 18),
              filled: true,
              fillColor: const Color(0xFF1E293B),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
              ),
            ),
          ),
        ),
        DropdownButtonHideUnderline(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: DropdownButton<TechnicalVisitStatus?>(
              value: _statusFilter,
              dropdownColor: const Color(0xFF1E293B),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              hint: const Text('Todos os Status', style: TextStyle(color: Color(0xFF94A3B8))),
              items: [
                const DropdownMenuItem<TechnicalVisitStatus?>(
                  value: null,
                  child: Text('Todos os Status'),
                ),
                ...TechnicalVisitStatus.values.map(
                  (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                ),
              ],
              onChanged: (v) => setState(() => _statusFilter = v),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildList(bool isMobile) {
    if (_companyId.isEmpty) {
      return const Center(
        child: Text(
          'Empresa não identificada.',
          style: TextStyle(color: Color(0xFF94A3B8)),
        ),
      );
    }

    return StreamBuilder<List<TechnicalVisitModel>>(
      stream: _repo.watchVisits(companyId: _companyId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final all = snapshot.data ?? const [];
        final filtered = all.where((v) {
          if (_statusFilter != null && v.status != _statusFilter) return false;
          if (_searchQuery.isNotEmpty) {
            final hay =
                '${v.clientName} ${v.title} ${v.notes} ${v.clientUc ?? ''} ${v.clientAddress ?? ''}'
                    .toLowerCase();
            if (!hay.contains(_searchQuery)) return false;
          }
          return true;
        }).toList();

        if (filtered.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.engineering_outlined,
                    size: 54, color: Colors.white.withValues(alpha: 0.25)),
                const SizedBox(height: 12),
                Text(
                  all.isEmpty
                      ? 'Nenhuma visita técnica registrada ainda.'
                      : 'Nenhuma visita encontrada para esse filtro.',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF94A3B8),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          itemCount: filtered.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) => _buildVisitCard(filtered[index], isMobile),
        );
      },
    );
  }

  Color _statusColor(TechnicalVisitStatus s) {
    switch (s) {
      case TechnicalVisitStatus.scheduled:
        return const Color(0xFFF59E0B);
      case TechnicalVisitStatus.completed:
        return const Color(0xFF38BDF8);
      case TechnicalVisitStatus.quoted:
        return const Color(0xFF10B981);
    }
  }

  Widget _buildVisitCard(TechnicalVisitModel visit, bool isMobile) {
    final statusColor = _statusColor(visit.status);
    final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(visit.createdAt);
    final imgCount = visit.attachments.where((a) => a.isImage).length;
    final pdfCount = visit.attachments.where((a) => a.isPdf).length;
    final zipCount = visit.attachments.where((a) => a.isZip).length;
    final videoCount = visit.attachments.where((a) => a.isVideo).length;

    return InkWell(
      onTap: () => _openVisitDetailsDialog(visit),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visit.title,
                        style: GoogleFonts.outfit(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Cliente: ${visit.clientName}${visit.clientPhone != null && visit.clientPhone!.isNotEmpty ? ' • ${visit.clientPhone}' : ''}',
                        style: GoogleFonts.inter(
                          color: const Color(0xFFCBD5E1),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    visit.status.label,
                    style: GoogleFonts.inter(
                      color: statusColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (visit.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                visit.notes,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  color: const Color(0xFF94A3B8),
                  fontSize: 12.5,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _metaChip(Icons.schedule_rounded, dateStr),
                _metaChip(
                  visit.source == 'whatsapp' ? Icons.chat_rounded : Icons.computer_rounded,
                  visit.source == 'whatsapp' ? 'WhatsApp' : 'Painel',
                ),
                if (imgCount > 0) _metaChip(Icons.photo_library_outlined, '$imgCount foto(s)'),
                if (videoCount > 0) _metaChip(Icons.videocam_outlined, '$videoCount vídeo(s)'),
                if (pdfCount > 0) _metaChip(Icons.picture_as_pdf_outlined, '$pdfCount PDF(s)'),
                if (zipCount > 0) _metaChip(Icons.folder_zip_outlined, '$zipCount ZIP(s)'),
                if (visit.createdByUserName != null && visit.createdByUserName!.isNotEmpty)
                  _metaChip(Icons.person_outline_rounded, visit.createdByUserName!),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF94A3B8)),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Future<void> _openVisitDetailsDialog(TechnicalVisitModel visit) async {
    TechnicalVisitStatus currentStatus = visit.status;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  const Icon(Icons.engineering_rounded, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      visit.title,
                      style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
                    tooltip: 'Excluir visita',
                    onPressed: () async {
                      await _repo.deleteVisit(visit.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              content: SizedBox(
                width: 680,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _infoRow('Cliente', visit.clientName),
                      if (visit.clientPhone != null && visit.clientPhone!.isNotEmpty)
                        _infoRow('Telefone', visit.clientPhone!),
                      if (visit.clientEmail != null && visit.clientEmail!.isNotEmpty)
                        _infoRow('E-mail', visit.clientEmail!),
                      if (visit.clientAddress != null && visit.clientAddress!.isNotEmpty)
                        _infoRow('Endereço', visit.clientAddress!),
                      if (visit.clientUc != null && visit.clientUc!.isNotEmpty)
                        _infoRow('UC', visit.clientUc!),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Text('Status: ', style: TextStyle(color: Color(0xFF94A3B8))),
                          const SizedBox(width: 8),
                          DropdownButton<TechnicalVisitStatus>(
                            value: currentStatus,
                            dropdownColor: const Color(0xFF0F172A),
                            style: const TextStyle(color: Colors.white),
                            items: TechnicalVisitStatus.values
                                .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                                .toList(),
                            onChanged: (v) async {
                              if (v == null) return;
                              setDlgState(() => currentStatus = v);
                              await _repo.updateStatus(visit.id, v);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Observações da Vistoria',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          visit.notes.isNotEmpty ? visit.notes : 'Sem observações registradas.',
                          style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Anexos (${visit.attachments.length})',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (visit.attachments.isEmpty)
                        const Text(
                          'Nenhum arquivo anexado.',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                        )
                      else
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: visit.attachments.map((att) {
                            if (att.isImage) {
                              return InkWell(
                                onTap: () => launchUrl(Uri.parse(att.url), mode: LaunchMode.externalApplication),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(
                                    att.url,
                                    width: 140,
                                    height: 110,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => _fileChip(att),
                                  ),
                                ),
                              );
                            }
                            return _fileChip(att);
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openVisitFormDialog(existing: visit);
                  },
                  child: const Text('EDITAR', style: TextStyle(color: Color(0xFF94A3B8))),
                ),
                if (widget.onCreateProposalFromVisit != null)
                  ElevatedButton.icon(
                    onPressed: () async {
                      await _repo.updateStatus(visit.id, TechnicalVisitStatus.quoted);
                      if (ctx.mounted) Navigator.pop(ctx);
                      widget.onCreateProposalFromVisit!(visit);
                    },
                    icon: const Icon(Icons.description_outlined, size: 17),
                    label: const Text('GERAR PROPOSTA'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('FECHAR'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _fileChip(TechnicalVisitAttachment att) {
    final sizeMb = att.sizeBytes > 0
        ? ' (${(att.sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB)'
        : '';
    return ActionChip(
      avatar: Icon(
        att.isVideo
            ? Icons.play_circle_outline_rounded
            : att.isZip
                ? Icons.folder_zip_outlined
                : (att.isImage ? Icons.image_outlined : Icons.picture_as_pdf_outlined),
        color: const Color(0xFF38BDF8),
        size: 16,
      ),
      label: Text(
        '${att.name}$sizeMb',
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      backgroundColor: const Color(0xFF0F172A),
      onPressed: () => launchUrl(Uri.parse(att.url), mode: LaunchMode.externalApplication),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openVisitFormDialog({TechnicalVisitModel? existing}) async {
    final clients = await _clientRepo.getClientsStream(companyId: _companyId).first;
    if (!mounted) return;

    ClientModel? selectedClient = existing?.clientId != null
        ? clients.where((c) => c.id == existing!.clientId).firstOrNull
        : null;

    final titleCtrl = TextEditingController(text: existing?.title ?? 'Visita Técnica Solar');
    final clientNameCtrl = TextEditingController(text: existing?.clientName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.clientPhone ?? '');
    final emailCtrl = TextEditingController(text: existing?.clientEmail ?? '');
    final addressCtrl = TextEditingController(text: existing?.clientAddress ?? '');
    final ucCtrl = TextEditingController(text: existing?.clientUc ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    TechnicalVisitStatus status = existing?.status ?? TechnicalVisitStatus.completed;

    final List<({String name, String extension, Uint8List bytes})> pendingUploads = [];
    final List<TechnicalVisitAttachment> keptAttachments =
        List<TechnicalVisitAttachment>.from(existing?.attachments ?? const []);
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(
                existing == null ? 'Nova Visita Técnica' : 'Editar Visita Técnica',
                style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 620,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<ClientModel?>(
                        initialValue: selectedClient,
                        dropdownColor: const Color(0xFF0F172A),
                        style: const TextStyle(color: Colors.white, fontSize: 13.5),
                        decoration: _inputDeco('Vincular a Cliente Cadastrado (opcional)'),
                        items: [
                          const DropdownMenuItem<ClientModel?>(
                            value: null,
                            child: Text('Cadastrar novo cliente automaticamente'),
                          ),
                          ...clients.map(
                            (c) => DropdownMenuItem<ClientModel?>(
                              value: c,
                              child: Text('${c.name}${(c.phone ?? '').isNotEmpty ? ' (${c.phone})' : ''}'),
                            ),
                          ),
                        ],
                        onChanged: (c) {
                          setDlgState(() {
                            selectedClient = c;
                            if (c != null) {
                              clientNameCtrl.text = c.name;
                              phoneCtrl.text = c.phone ?? '';
                              emailCtrl.text = c.email;
                              addressCtrl.text = c.street ?? '';
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: clientNameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: _inputDeco('Nome do Cliente *'),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: phoneCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: _inputDeco('Telefone / WhatsApp'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: emailCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: _inputDeco('E-mail'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: addressCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: _inputDeco('Endereço'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: ucCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: _inputDeco('UC'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: titleCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: _inputDeco('Título da Visita'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<TechnicalVisitStatus>(
                              initialValue: status,
                              dropdownColor: const Color(0xFF0F172A),
                              style: const TextStyle(color: Colors.white),
                              decoration: _inputDeco('Status'),
                              items: TechnicalVisitStatus.values
                                  .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setDlgState(() => status = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: notesCtrl,
                        maxLines: 4,
                        style: const TextStyle(color: Colors.white),
                        decoration: _inputDeco('Texto descritivo da vistoria (telhado, padrão, sombreamento...)'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final files = await FileUploadGuard.pickValidatedFiles(
                            ctx,
                            allowMultiple: true,
                            allowZip: true,
                            allowVideo: true,
                          );
                          if (files.isNotEmpty) {
                            setDlgState(() => pendingUploads.addAll(files));
                          }
                        },
                        icon: const Icon(Icons.attach_file_rounded, color: Color(0xFF38BDF8)),
                        label: const Text(
                          'ANEXAR FOTOS, PDF, ZIP (5 MB) OU VÍDEO (80 MB)',
                          style: TextStyle(color: Color(0xFF38BDF8), fontSize: 12),
                        ),
                      ),
                      if (keptAttachments.isNotEmpty || pendingUploads.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ...keptAttachments.asMap().entries.map(
                                  (e) => Chip(
                                    label: Text(e.value.name, style: const TextStyle(fontSize: 11.5)),
                                    onDeleted: () => setDlgState(() => keptAttachments.removeAt(e.key)),
                                  ),
                                ),
                            ...pendingUploads.asMap().entries.map(
                                  (e) => Chip(
                                    label: Text('${e.value.name} (novo)', style: const TextStyle(fontSize: 11.5)),
                                    onDeleted: () => setDlgState(() => pendingUploads.removeAt(e.key)),
                                  ),
                                ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  child: const Text('CANCELAR'),
                ),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final name = clientNameCtrl.text.trim();
                          if (name.isEmpty) return;
                          setDlgState(() => saving = true);

                          String? clientId = selectedClient?.id;
                          if (clientId == null) {
                            final createdClient = await _clientRepo.createClient(
                              name: name,
                              email: emailCtrl.text.trim(),
                              phone: phoneCtrl.text.trim(),
                              street: addressCtrl.text.trim(),
                              companyId: _companyId,
                              createdByUserId: widget.currentUser?.uid,
                              createdByUserName: widget.currentUser?.name,
                            );
                            clientId = createdClient.id;
                          }

                          final visitIdTemp = existing?.id ?? 'new_${DateTime.now().millisecondsSinceEpoch}';
                          final allAtts = List<TechnicalVisitAttachment>.from(keptAttachments);
                          for (final f in pendingUploads) {
                            final att = await _repo.uploadAttachment(
                              companyId: _companyId,
                              visitId: visitIdTemp,
                              fileName: f.name,
                              extension: f.extension,
                              bytes: f.bytes,
                              userId: widget.currentUser?.uid,
                              userName: widget.currentUser?.name,
                            );
                            allAtts.add(att);
                          }

                          final model = TechnicalVisitModel(
                            id: existing?.id ?? '',
                            companyId: _companyId,
                            clientId: clientId,
                            clientName: name,
                            clientPhone: phoneCtrl.text.trim(),
                            clientEmail: emailCtrl.text.trim(),
                            clientAddress: addressCtrl.text.trim(),
                            clientUc: ucCtrl.text.trim(),
                            title: titleCtrl.text.trim().isEmpty
                                ? 'Visita Técnica Solar'
                                : titleCtrl.text.trim(),
                            notes: notesCtrl.text.trim(),
                            status: status,
                            source: existing?.source ?? 'panel',
                            createdByUserId: existing?.createdByUserId ?? widget.currentUser?.uid,
                            createdByUserName: existing?.createdByUserName ?? widget.currentUser?.name,
                            attachments: allAtts,
                            createdAt: existing?.createdAt ?? DateTime.now(),
                            updatedAt: DateTime.now(),
                          );

                          if (existing == null) {
                            await _repo.createVisit(model);
                          } else {
                            await _repo.updateVisit(model);
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
                  child: Text(saving ? 'SALVANDO...' : 'SALVAR VISITA'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  InputDecoration _inputDeco(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      filled: true,
      fillColor: const Color(0xFF0F172A),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
    );
  }
}
