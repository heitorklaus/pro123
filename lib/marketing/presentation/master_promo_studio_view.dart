import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../app/theme/app_colors.dart';
import '../../auth/domain/models/user_model.dart';
import '../../subscription/data/services/pagarme_checkout_service.dart';
import '../data/repositories/promo_campaign_repository.dart';
import '../domain/models/promo_campaign_model.dart';
import 'widgets/promo_campaign_display_dialog.dart';

/// Estúdio Master de Marketing, Editor de Promoções e Disparo de Push Notifications
/// exclusivo para o SuperAdmin (`heitorklaus@hotmail.com`).
class MasterPromoStudioView extends StatefulWidget {
  final UserModel? currentUser;

  const MasterPromoStudioView({super.key, this.currentUser});

  @override
  State<MasterPromoStudioView> createState() => _MasterPromoStudioViewState();
}

class _MasterPromoStudioViewState extends State<MasterPromoStudioView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _repo = PromoCampaignRepository();

  final _pushTitleCtrl = TextEditingController(
    text: '🔥 Oferta Relâmpago TAOS CRM!',
  );
  final _pushBodyCtrl = TextEditingController(
    text: 'Clique para ver sua condição exclusiva liberada hoje.',
  );
  final _badgeCtrl = TextEditingController(text: 'OFERTA RELÂMPAGO');
  final _headlineCtrl = TextEditingController(
    text: 'GARANTA SEU PLANO PRO COM CONDIÇÃO ESPECIAL HOJE!',
  );
  final _bodyCtrl = TextEditingController(
    text:
        'Acelere suas propostas solares, automatize contratos com IA e feche muito mais vendas todos os dias.',
  );
  final _mediaUrlCtrl = TextEditingController();
  final _ctaLabelCtrl = TextEditingController(text: 'ASSINE AGORA');
  final _ctaUrlCtrl = TextEditingController();

  PromoThemeColor _themeColor = PromoThemeColor.red;
  PromoAudience _audience = PromoAudience.all;
  PromoMediaType _mediaType = PromoMediaType.none;
  PromoCtaAction _ctaAction = PromoCtaAction.openPlans;
  String _mediaAspect = '9:16';
  bool _isMediaRequired = false;
  int _timerSeconds = 10;
  final Set<String> _selectedUserIds = {};

  bool _isUploadingMedia = false;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _pushTitleCtrl.dispose();
    _pushBodyCtrl.dispose();
    _badgeCtrl.dispose();
    _headlineCtrl.dispose();
    _bodyCtrl.dispose();
    _mediaUrlCtrl.dispose();
    _ctaLabelCtrl.dispose();
    _ctaUrlCtrl.dispose();
    super.dispose();
  }

  void _applyPreset({
    required PromoThemeColor color,
    required String badge,
    required String pushTitle,
    required String pushBody,
    required String headline,
    required String body,
    required String cta,
  }) {
    setState(() {
      _themeColor = color;
      _badgeCtrl.text = badge;
      _pushTitleCtrl.text = pushTitle;
      _pushBodyCtrl.text = pushBody;
      _headlineCtrl.text = headline;
      _bodyCtrl.text = body;
      _ctaLabelCtrl.text = cta;
    });
  }

  PromoCampaignModel _buildDraftCampaign() {
    return PromoCampaignModel(
      id: 'preview',
      pushTitle: _pushTitleCtrl.text.trim(),
      pushBody: _pushBodyCtrl.text.trim(),
      badgeText: _badgeCtrl.text.trim(),
      headline: _headlineCtrl.text.trim(),
      bodyText: _bodyCtrl.text.trim(),
      themeColor: _themeColor,
      audience: _audience,
      targetUserIds: _selectedUserIds.toList(),
      mediaType: _mediaType,
      mediaUrl: _mediaUrlCtrl.text.trim(),
      isMediaRequired: _isMediaRequired,
      mediaAspect: _mediaAspect,
      mandatoryTimerSeconds: _timerSeconds,
      ctaLabel: _ctaLabelCtrl.text.trim(),
      ctaAction: _ctaAction,
      ctaUrl: _ctaUrlCtrl.text.trim(),
      isActive: true,
      createdBy: widget.currentUser?.email ?? 'heitorklaus@hotmail.com',
      createdAt: DateTime.now(),
    );
  }

  Future<void> _pickAndUploadMedia({required bool isVideo}) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: isVideo
            ? const ['mp4', 'webm', 'mov']
            : const ['jpg', 'jpeg', 'png', 'webp'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();

      setState(() => _isUploadingMedia = true);
      final url = await _repo.uploadMediaBytes(
        bytes,
        file.name,
        isVideo: isVideo,
      );
      if (!mounted) return;
      setState(() {
        _isUploadingMedia = false;
        _mediaUrlCtrl.text = url;
        _mediaType =
            isVideo ? PromoMediaType.videoUpload : PromoMediaType.imageUpload;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVideo
                ? 'Vídeo enviado com sucesso!'
                : 'Imagem enviada com sucesso!',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingMedia = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao enviar mídia: $e'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  Future<void> _openUserPicker() async {
    final snap = await FirebaseFirestore.instance.collection('users').get();
    final users = snap.docs
        .map((d) => UserModel.fromMap(d.data(), d.id))
        .where((u) => u.email.toLowerCase() != 'heitorklaus@hotmail.com')
        .toList();

    if (!mounted) return;
    final searchCtrl = TextEditingController();
    final tempSelected = Set<String>.from(_selectedUserIds);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = users.where((u) {
            if (q.isEmpty) return true;
            return u.name.toLowerCase().contains(q) ||
                u.email.toLowerCase().contains(q);
          }).toList();

          return AlertDialog(
            title: Text(
              'Selecionar Usuários (${tempSelected.length})',
              style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
            ),
            content: SizedBox(
              width: 460,
              height: 420,
              child: Column(
                children: [
                  TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Buscar por nome ou e-mail...',
                      prefixIcon: Icon(Icons.search_rounded),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final u = filtered[i];
                        final checked = tempSelected.contains(u.uid);
                        return CheckboxListTile(
                          value: checked,
                          dense: true,
                          title: Text(
                            u.name.isNotEmpty ? u.name : u.email,
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            '${u.email} • ${u.aiPlanTier.toUpperCase()}',
                            style: GoogleFonts.inter(fontSize: 11.5),
                          ),
                          onChanged: (v) {
                            setModalState(() {
                              if (v == true) {
                                tempSelected.add(u.uid);
                              } else {
                                tempSelected.remove(u.uid);
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _selectedUserIds
                      ..clear()
                      ..addAll(tempSelected);
                  });
                  Navigator.of(ctx).pop();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Confirmar'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _sendCampaign() async {
    if (_pushTitleCtrl.text.trim().isEmpty ||
        _headlineCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Preencha o título da notificação e a frase principal.'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    if (_audience == PromoAudience.specific && _selectedUserIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecione pelo menos 1 usuário específico.'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    if (_isMediaRequired && _mediaUrlCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Você marcou mídia obrigatória, mas ainda não informou o link ou enviou o arquivo.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    setState(() => _isSending = true);
    try {
      final draft = _buildDraftCampaign();
      final id = await _repo.createAndSendCampaign(draft);

      // Dispara também via FCM HTTP v1 (para barra de notificações Android/iOS mesmo com app fechado)
      int fcmSent = 0;
      int fcmFailed = 0;
      int fcmRemoved = 0;
      String? fcmError;
      try {
        final baseUrl = await PagarmeCheckoutService.getMicroserviceBaseUrl();
        if (baseUrl.isNotEmpty) {
          final fcmResp = await http
              .post(
                Uri.parse('$baseUrl/fcm/send-campaign'),
                headers: const {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'campaignId': id,
                  'pushTitle': draft.pushTitle,
                  'pushBody': draft.pushBody,
                  'audience': draft.audience.code,
                  'targetUserIds': draft.targetUserIds,
                }),
              )
              .timeout(const Duration(seconds: 120));
          if (fcmResp.statusCode >= 200 && fcmResp.statusCode < 300) {
            final parsed = jsonDecode(fcmResp.body) as Map<String, dynamic>;
            fcmSent = (parsed['sentCount'] as num?)?.toInt() ?? 0;
            fcmFailed = (parsed['failedCount'] as num?)?.toInt() ?? 0;
            fcmRemoved = (parsed['removedDeadTokens'] as num?)?.toInt() ?? 0;
          } else {
            fcmError = 'servidor respondeu ${fcmResp.statusCode}';
          }
        }
      } catch (e) {
        fcmError = e is TimeoutException ? 'o servidor demorou; o envio continua por lá' : '$e';
      }

      if (!mounted) return;
      setState(() => _isSending = false);
      _tabController.animateTo(1);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '🚀 Campanha disparada para ${_audience.label}! Push entregues: $fcmSent${fcmFailed > 0 ? ' • falhas: $fcmFailed' : ''}${fcmRemoved > 0 ? ' • aparelhos antigos removidos: $fcmRemoved' : ''}${fcmError != null ? ' • push: $fcmError' : ''}',
          ),
          backgroundColor: const Color(0xFF10B981),
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao disparar campanha: $e'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  Future<void> _saveAsTemplate() async {
    try {
      await _repo.saveTemplate(_buildDraftCampaign());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Modelo salvo na sua biblioteca de templates!'),
          backgroundColor: Color(0xFF6366F1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao salvar modelo: $e'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 760;
        final pad = isMobile ? 14.0 : 24.0;
        return SizedBox(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          child: Column(
            children: [
              // Header
              Container(
                padding: EdgeInsets.fromLTRB(pad, isMobile ? 14 : 20, pad, 0),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFEF4444), Color(0xFFF97316)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.campaign_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Campanhas, Push & Editor de Promoções',
                                style: GoogleFonts.outfit(
                                  fontSize: isMobile ? 17 : 20,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                'Envie avisos em tempo real (PC e Celular) com vídeo, imagem, timer obrigatório e CTA.',
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TabBar(
                      controller: _tabController,
                      labelColor: const Color(0xFFF97316),
                      unselectedLabelColor: const Color(0xFF64748B),
                      indicatorColor: const Color(0xFFF97316),
                      tabs: const [
                        Tab(
                          icon: Icon(Icons.design_services_rounded, size: 18),
                          text: 'Editor & Disparo',
                        ),
                        Tab(
                          icon: Icon(Icons.history_rounded, size: 18),
                          text: 'Campanhas Enviadas',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildEditorTab(isDark, isMobile),
                    _buildHistoryTab(isDark, isMobile),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEditorTab(bool isDark, bool isMobile) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 14 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Templates Prontos + Modelos Salvos
          _sectionCard(
            isDark: isDark,
            title: '1. Escolha um Template ou Crie seu Modelo',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _PresetChip(
                      label: '🔥 Oferta Relâmpago (Vermelho)',
                      color: const Color(0xFFEF4444),
                      onTap: () => _applyPreset(
                        color: PromoThemeColor.red,
                        badge: 'ÚLTIMAS HORAS',
                        pushTitle: '🔥 Condição Relâmpago Liberada!',
                        pushBody:
                            'Clique agora para ver o desconto exclusivo no TAOS CRM.',
                        headline:
                            'ÚLTIMA CHANCE: ASSINE HOJE COM VALOR PROMOCIONAL!',
                        body:
                            'Não perca a oportunidade de liberar propostas ilimitadas, contratos com IA e OCR automático.',
                        cta: 'ASSINE AGORA',
                      ),
                    ),
                    _PresetChip(
                      label: '💰 Mais Lucro (Verde)',
                      color: const Color(0xFF10B981),
                      onTap: () => _applyPreset(
                        color: PromoThemeColor.green,
                        badge: 'OPORTUNIDADE PRO',
                        pushTitle: '💰 Turbine suas vendas solares!',
                        pushBody:
                            'Veja como integradores estão fechando 3x mais propostas.',
                        headline: 'MULTIPLIQUE SEUS FECHAMENTOS NO SOLAR!',
                        body:
                            'Ative seu plano agora e tenha o ecossistema completo TAOS CRM rodando na sua empresa.',
                        cta: 'QUERO ASSINAR AGORA',
                      ),
                    ),
                    _PresetChip(
                      label: '⚡ Aviso Urgente (Amarelo)',
                      color: const Color(0xFFEAB308),
                      onTap: () => _applyPreset(
                        color: PromoThemeColor.yellow,
                        badge: 'AVISO IMPORTANTE',
                        pushTitle: '⚡ Comunicado Importante TAOS CRM',
                        pushBody: 'Confira as novidades e condições disponíveis.',
                        headline: 'NOVIDADE LIBERADA NA SUA CONTA!',
                        body:
                            'Confira o vídeo rápido abaixo e aproveite as condições especiais deste mês.',
                        cta: 'VER PLANOS DISPONÍVEIS',
                      ),
                    ),
                    _PresetChip(
                      label: '🚀 Lançamento / Bônus (Laranja)',
                      color: const Color(0xFFF97316),
                      onTap: () => _applyPreset(
                        color: PromoThemeColor.orange,
                        badge: 'BÔNUS EXCLUSIVO',
                        pushTitle: '🚀 Bônus Especial para Você!',
                        pushBody: 'Toque para desbloquear sua vantagem hoje.',
                        headline: 'DESBLOQUEIE SEU ACESSO COMPLETO AGORA!',
                        body:
                            'Assine qualquer plano hoje e garanta acesso total às ferramentas de IA.',
                        cta: 'ASSINE AGORA',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StreamBuilder<List<PromoCampaignModel>>(
                  stream: _repo.watchSavedTemplates(),
                  builder: (context, snap) {
                    final templates = snap.data ?? const [];
                    if (templates.isEmpty) return const SizedBox.shrink();
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: templates.map((t) {
                        return ActionChip(
                          avatar: CircleAvatar(
                            backgroundColor: t.themeColor.accentColor,
                            radius: 6,
                          ),
                          label: Text(
                            'Modelo: ${t.badgeText}',
                            style: GoogleFonts.inter(fontSize: 11.5),
                          ),
                          onPressed: () => _applyPreset(
                            color: t.themeColor,
                            badge: t.badgeText,
                            pushTitle: t.pushTitle,
                            pushBody: t.pushBody,
                            headline: t.headline,
                            body: t.bodyText,
                            cta: t.ctaLabel,
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. Público-Alvo (Segmentação)
          _sectionCard(
            isDark: isDark,
            title: '2. Para Quem Enviar (Segmentação)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: PromoAudience.values.map((aud) {
                    final selected = _audience == aud;
                    return ChoiceChip(
                      selected: selected,
                      label: Text(aud.label),
                      selectedColor:
                          const Color(0xFF6366F1).withValues(alpha: 0.2),
                      onSelected: (_) => setState(() => _audience = aud),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Builder(builder: (context) {
                  final myUid = widget.currentUser?.uid ?? '';
                  final onlyMe = _audience == PromoAudience.specific &&
                      _selectedUserIds.length == 1 &&
                      _selectedUserIds.contains(myUid);
                  return ChoiceChip(
                    avatar: const Icon(Icons.science_rounded, size: 16),
                    selected: onlyMe,
                    label: const Text('Teste: enviar só para mim'),
                    selectedColor: const Color(0xFF10B981).withValues(alpha: 0.2),
                    onSelected: myUid.isEmpty
                        ? null
                        : (_) => setState(() {
                              _audience = PromoAudience.specific;
                              _selectedUserIds
                                ..clear()
                                ..add(myUid);
                            }),
                  );
                }),
                if (_audience == PromoAudience.specific) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _openUserPicker,
                    icon: const Icon(Icons.people_alt_rounded, size: 18),
                    label: Text(
                      _selectedUserIds.isEmpty
                          ? 'Escolher Usuários Específicos'
                          : '${_selectedUserIds.length} usuário(s) selecionado(s)',
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3. Notificação + Textos & Cores de Impacto
          _sectionCard(
            isDark: isDark,
            title: '3. Texto da Notificação & Página da Promoção',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: PromoThemeColor.values.map((c) {
                    final selected = _themeColor == c;
                    return InkWell(
                      onTap: () => setState(() => _themeColor = c),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: c.gradientColors),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected ? Colors.white : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (selected)
                              Icon(Icons.check_circle_rounded,
                                  size: 16, color: c.foregroundOnAccent),
                            if (selected) const SizedBox(width: 6),
                            Text(
                              c.label,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: c.foregroundOnAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pushTitleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Título da Notificação (Push / Alerta ao vivo)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pushBodyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Texto curto da Notificação',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _badgeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Selo / Badge (ex: OFERTA RELÂMPAGO)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _headlineCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Frase Principal de Impacto',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Texto persuasivo da página promocional',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 4. Mídia (YouTube, Vídeo Stories 9:16 ou Imagem) + Timer Obrigatório
          _sectionCard(
            isDark: isDark,
            title: '4. Vídeo / Imagem & Timer Obrigatório',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    'Melhores formatos recomendados: Stories/Reels vertical 9:16 (1080×1920 MP4 H.264 ou YouTube Shorts) • Horizontal 16:9 (1920×1080 MP4) • Imagens JPG/PNG/WEBP.',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFFC7D2FE)
                          : const Color(0xFF3730A3),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Sem Mídia'),
                      selected: _mediaType == PromoMediaType.none,
                      onSelected: (_) =>
                          setState(() => _mediaType = PromoMediaType.none),
                    ),
                    ChoiceChip(
                      label: const Text('Link do YouTube'),
                      selected: _mediaType == PromoMediaType.youtube,
                      onSelected: (_) =>
                          setState(() => _mediaType = PromoMediaType.youtube),
                    ),
                    ChoiceChip(
                      label: const Text('Upload de Vídeo (MP4)'),
                      selected: _mediaType == PromoMediaType.videoUpload,
                      onSelected: (_) => setState(
                          () => _mediaType = PromoMediaType.videoUpload),
                    ),
                    ChoiceChip(
                      label: const Text('Upload de Imagem'),
                      selected: _mediaType == PromoMediaType.imageUpload,
                      onSelected: (_) => setState(
                          () => _mediaType = PromoMediaType.imageUpload),
                    ),
                  ],
                ),
                if (_mediaType != PromoMediaType.none) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _mediaUrlCtrl,
                          decoration: InputDecoration(
                            labelText: _mediaType == PromoMediaType.youtube
                                ? 'Cole o link do YouTube (normal ou Shorts)'
                                : 'URL da Mídia (ou clique ao lado para enviar)',
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_mediaType == PromoMediaType.videoUpload ||
                          _mediaType == PromoMediaType.imageUpload) ...[
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          onPressed: _isUploadingMedia
                              ? null
                              : () => _pickAndUploadMedia(
                                    isVideo: _mediaType ==
                                        PromoMediaType.videoUpload,
                                  ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F172A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                          ),
                          icon: _isUploadingMedia
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.upload_file_rounded, size: 18),
                          label: Text(
                            _isUploadingMedia ? 'Enviando...' : 'Fazer Upload',
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Formato:',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      for (final asp in const ['9:16', '16:9', '1:1'])
                        ChoiceChip(
                          label: Text(asp == '9:16'
                              ? '9:16 (Stories)'
                              : asp == '16:9'
                                  ? '16:9 (Horizontal)'
                                  : '1:1 (Quadrado)'),
                          selected: _mediaAspect == asp,
                          onSelected: (_) => setState(() => _mediaAspect = asp),
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _isMediaRequired,
                            onChanged: (v) =>
                                setState(() => _isMediaRequired = v ?? false),
                          ),
                          const Text('Mídia obrigatória'),
                        ],
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Timer Obrigatório para liberar o "X" de fechar:',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    for (final sec in const [0, 5, 10, 15, 30])
                      ChoiceChip(
                        label: Text(sec == 0 ? 'Sem trava (0s)' : '${sec}s'),
                        selected: _timerSeconds == sec,
                        onSelected: (_) => setState(() => _timerSeconds = sec),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 5. Botão de Ação (CTA) e Disparo
          _sectionCard(
            isDark: isDark,
            title: '5. Botão de Conversão (CTA) & Disparo',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Abrir Janela de Assinatura'),
                      selected: _ctaAction == PromoCtaAction.openPlans,
                      onSelected: (_) =>
                          setState(() => _ctaAction = PromoCtaAction.openPlans),
                    ),
                    ChoiceChip(
                      label: const Text('Abrir Link Externo'),
                      selected: _ctaAction == PromoCtaAction.externalUrl,
                      onSelected: (_) => setState(
                          () => _ctaAction = PromoCtaAction.externalUrl),
                    ),
                    ChoiceChip(
                      label: const Text('Sem Botão'),
                      selected: _ctaAction == PromoCtaAction.none,
                      onSelected: (_) =>
                          setState(() => _ctaAction = PromoCtaAction.none),
                    ),
                  ],
                ),
                if (_ctaAction != PromoCtaAction.none) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _ctaLabelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Texto do Botão (ex: ASSINE AGORA)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                if (_ctaAction == PromoCtaAction.externalUrl) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _ctaUrlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URL de destino',
                      hintText: 'https://...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saveAsTemplate,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: const Text('Salvar como Modelo'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => PromoCampaignDisplayDialog.show(
                        context,
                        campaign: _buildDraftCampaign(),
                        isPreview: true,
                      ),
                      icon: const Icon(Icons.visibility_rounded, size: 18),
                      label: const Text('Pré-visualizar Promoção'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _isSending ? null : _sendCampaign,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(
                        _isSending
                            ? 'DISPARANDO...'
                            : 'DISPARAR NOTIFICAÇÃO & PROMOÇÃO AGORA',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(bool isDark, bool isMobile) {
    final df = DateFormat('dd/MM/yyyy HH:mm');
    return StreamBuilder<List<PromoCampaignModel>>(
      stream: _repo.watchAllCampaigns(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data ?? const [];
        if (list.isEmpty) {
          return Center(
            child: Text(
              'Nenhuma campanha disparada ainda.',
              style: GoogleFonts.inter(color: const Color(0xFF64748B)),
            ),
          );
        }
        return ListView.separated(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final c = list[i];
            final accent = c.themeColor.accentColor;
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: accent.withValues(alpha: c.isActive ? 0.55 : 0.2),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 54,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.pushTitle,
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            Switch(
                              value: c.isActive,
                              activeThumbColor: const Color(0xFF10B981),
                              onChanged: (v) => _repo.toggleActive(c.id, v),
                            ),
                          ],
                        ),
                        Text(
                          'Público: ${c.audience.label} • Timer: ${c.mandatoryTimerSeconds}s • Visualizações: ${c.viewedByUserIds.length} • ${df.format(c.createdAt)}',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar link direto da campanha',
                    onPressed: () async {
                      final link = '${Uri.base.origin}/#/promo?id=${c.id}';
                      await Clipboard.setData(ClipboardData(text: link));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Link da campanha copiado!'),
                          backgroundColor: Color(0xFF10B981),
                        ),
                      );
                    },
                    icon: const Icon(Icons.link_rounded),
                  ),
                  IconButton(
                    tooltip: 'Visualizar',
                    onPressed: () => PromoCampaignDisplayDialog.show(
                      context,
                      campaign: c,
                      isPreview: true,
                    ),
                    icon: const Icon(Icons.visibility_rounded),
                  ),
                  IconButton(
                    tooltip: 'Excluir',
                    color: const Color(0xFFEF4444),
                    onPressed: () => _repo.deleteCampaign(c.id),
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _sectionCard({
    required bool isDark,
    required String title,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PresetChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide(color: color.withValues(alpha: 0.5)),
      label: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      onPressed: onTap,
    );
  }
}
