import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/utils/file_upload_guard.dart';
import '../../auth/domain/models/user_model.dart';
import '../data/homologation_release.dart';
import '../data/homologation_repository.dart';
import '../domain/homologation_models.dart';
import 'project_detail_page.dart';
import 'project_wizard_page.dart';
import 'widgets/homolog_ui.dart';
import 'widgets/release_switch_card.dart';

/// Módulo "Homologação de Projetos" (Energisa / NDU 013).
///
/// - superAdmin: sempre vê tudo e decide se o módulo está liberado para os outros ([HomologationRelease]).
/// - Admin da conta (engenheiro): ativa o teste de 30 dias, recebe projetos, cria solicitantes e gera arquivos.
/// - Solicitante (ou usuário do CRM da conta): envia projetos e acompanha o status.
class HomologationView extends StatelessWidget {
  final UserModel? currentUser;
  const HomologationView({super.key, required this.currentUser});

  @override
  Widget build(BuildContext context) {
    final user = currentUser;
    if (user == null) return const Center(child: CircularProgressIndicator());
    return ValueListenableBuilder<bool?>(
      valueListenable: HomologationRelease.released,
      builder: (context, released, _) {
        if (HomologationRelease.canAccess(user, released: released)) return _buildModule(user);
        if (released == null) return const Center(child: CircularProgressIndicator());
        return const _Message(
          icon: Icons.lock_clock_rounded,
          title: 'Homologação indisponível',
          text: 'Este módulo ainda não foi liberado.',
        );
      },
    );
  }

  Widget _buildModule(UserModel user) {
    final repo = HomologationRepository.instance;
    return StreamBuilder<HomologationAccess>(
      stream: repo.accessStream(user.effectiveCompanyId),
      builder: (context, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final access = s.data!;
        final active = user.isSuperAdmin || access.isActive;
        if (user.isAdmin) {
          if (!active && !access.hasModule) return _OfferPage(user: user);
          return _EngineerHome(user: user, access: access, expired: !active);
        }
        if (!active) {
          return _Message(
            icon: Icons.lock_clock_rounded,
            title: 'Homologação indisponível',
            text: 'O módulo de homologação não está ativo nesta conta. Fale com o administrador.',
          );
        }
        return _RequesterHome(user: user);
      },
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _Message({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: p.muted),
          const SizedBox(height: 12),
          Text(title, style: AppTheme.font(fontSize: 18, fontWeight: FontWeight.w700, color: p.text)),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: AppTheme.font(fontSize: 13, color: p.textSec)),
        ]),
      ),
    );
  }
}

Widget _header(BuildContext context, String title, String subtitle, {List<Widget> actions = const []}) {
  final p = MonPalette(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.verified_rounded, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: AppTheme.font(fontSize: 20, fontWeight: FontWeight.w800, color: p.text)),
            Text(subtitle, style: AppTheme.font(fontSize: 13, color: p.textSec)),
          ]),
        ]),
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ],
    ),
  );
}

// ───────────────────────── Oferta (admin sem o módulo)

class _OfferPage extends StatefulWidget {
  final UserModel user;
  const _OfferPage({required this.user});
  @override
  State<_OfferPage> createState() => _OfferPageState();
}

class _OfferPageState extends State<_OfferPage> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    Widget item(IconData i, String t, String d) => SizedBox(
          width: 320,
          child: HomologCard(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(i, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
                  const SizedBox(height: 4),
                  Text(d, style: AppTheme.font(fontSize: 12, color: p.textSec)),
                ]),
              ),
            ]),
          ),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _header(context, 'Homologação de Projetos', 'Gere tudo o que a Energisa pede para aprovar uma microgeração'),
        Wrap(spacing: 14, runSpacing: 14, children: [
          item(Icons.auto_awesome_rounded, 'Preenchimento com IA', 'RG/CNH, fatura e cotação do kit preenchem o projeto sozinhos.'),
          item(Icons.picture_as_pdf_rounded, 'Arquivos prontos',
              'Prancha A1 com unifilar, memorial descritivo, formulário, procuração e declarações (NDU 013).'),
          item(Icons.folder_zip_rounded, 'ZIP para o portal', 'Baixe tudo de uma vez ou um por um para enviar no AWGPE.'),
          item(Icons.group_add_rounded, 'Seus solicitantes', 'Crie logins para integradores e clientes mandarem projetos para você.'),
          item(Icons.lock_rounded, 'Você controla', 'Os solicitantes só veem os arquivos quando você liberar.'),
          item(Icons.timeline_rounded, 'Acompanhamento', 'Status do protocolo até a usina ligada.'),
        ]),
        const SizedBox(height: 24),
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16)),
          onPressed: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  try {
                    await HomologationRepository.instance.startTrial(widget.user.effectiveCompanyId);
                  } catch (e) {
                    if (context.mounted) snack(context, 'Não foi possível ativar: $e', error: true);
                  } finally {
                    if (mounted) setState(() => _loading = false);
                  }
                },
          icon: const Icon(Icons.rocket_launch_rounded),
          label: Text(_loading ? 'Ativando…' : 'Testar grátis por 30 dias'),
        ),
        const SizedBox(height: 8),
        Text('Sem cartão. Depois do teste você escolhe um plano.', style: AppTheme.font(fontSize: 12, color: p.muted)),
      ]),
    );
  }
}

// ───────────────────────── Lista de projetos

class _ProjectsList extends StatelessWidget {
  final UserModel user;
  final bool asEngineer;
  const _ProjectsList({required this.user, required this.asEngineer});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final dt = DateFormat('dd/MM/yy HH:mm');
    return StreamBuilder<List<HomologationProject>>(
      stream: HomologationRepository.instance.projectsStream(user: user, asEngineer: asEngineer),
      builder: (context, s) {
        if (s.hasError) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Erro ao carregar: ${s.error}', style: AppTheme.font(color: AppColors.error)),
          );
        }
        if (!s.hasData) return const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator()));
        final list = s.data!;
        if (list.isEmpty) {
          return _Message(
            icon: Icons.inbox_rounded,
            title: 'Nenhum projeto ainda',
            text: asEngineer
                ? 'Crie um projeto ou peça para um solicitante enviar.'
                : 'Toque em "Novo projeto" e mande o RG, a fatura e a cotação.',
          );
        }
        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final pr = list[i];
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => pr.status == HomologationStatus.rascunho && !asEngineer
                  ? ProjectWizardPage.open(context, user, project: pr)
                  : ProjectDetailPage.open(context, user, pr.id, asEngineer: asEngineer),
              child: HomologCard(
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(pr.holderName.isEmpty ? 'Projeto sem nome' : pr.holderName,
                          style: AppTheme.font(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
                      const SizedBox(height: 3),
                      Text(
                        [
                          if (pr.ucNumber.isNotEmpty) 'UC ${pr.ucNumber}',
                          if (pr.moduleKwp > 0) '${pr.moduleKwp.toStringAsFixed(2)} kWp',
                          if (pr.city.isNotEmpty) '${pr.city}-${pr.state}',
                          if (asEngineer && pr.requesterName.isNotEmpty) 'por ${pr.requesterName}',
                        ].join(' • '),
                        style: AppTheme.font(fontSize: 12, color: p.textSec),
                      ),
                      if (pr.statusNote.isNotEmpty && pr.status == HomologationStatus.pendencia)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('Pendência: ${pr.statusNote}',
                              maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: AppTheme.font(fontSize: 12, color: AppColors.warning)),
                        ),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    statusChip(pr.status),
                    const SizedBox(height: 4),
                    Text(dt.format(pr.updatedAt), style: AppTheme.font(fontSize: 11, color: p.muted)),
                  ]),
                ]),
              ),
            );
          },
        );
      },
    );
  }
}

// ───────────────────────── Solicitante

class _RequesterHome extends StatelessWidget {
  final UserModel user;
  const _RequesterHome({required this.user});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _header(context, 'Homologação de Projetos', 'Mande seus projetos para o engenheiro e acompanhe', actions: [
          FilledButton.icon(
            onPressed: () => ProjectWizardPage.open(context, user),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Novo projeto'),
          ),
        ]),
        _ProjectsList(user: user, asEngineer: false),
      ]),
    );
  }
}

// ───────────────────────── Engenheiro (admin)

class _EngineerHome extends StatelessWidget {
  final UserModel user;
  final HomologationAccess access;
  final bool expired;
  const _EngineerHome({required this.user, required this.access, required this.expired});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final trialInfo = user.isSuperAdmin && !access.hasModule
        ? 'Acesso total (superAdmin)'
        : access.paid
            ? 'Plano ativo'
            : expired
                ? 'Teste encerrado'
                : 'Teste grátis: ${access.trialDaysLeft} dia(s) restantes';
    return DefaultTabController(
      length: 3,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _header(context, 'Homologação de Projetos', trialInfo, actions: [
            if (!expired)
              FilledButton.icon(
                onPressed: () => ProjectWizardPage.open(context, user),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Novo projeto'),
              ),
          ]),
          if (user.isSuperAdmin) ...[
            ReleaseSwitchCard(user: user),
            const SizedBox(height: 12),
          ],
          if (expired)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: HomologCard(
                child: Text('O teste de 30 dias terminou. Você ainda vê os projetos; em breve os planos estarão disponíveis.',
                    style: AppTheme.font(fontSize: 13, color: p.text)),
              ),
            ),
          TabBar(
            isScrollable: true,
            labelColor: AppColors.primary,
            unselectedLabelColor: p.textSec,
            indicatorColor: AppColors.primary,
            tabs: const [
              Tab(icon: Icon(Icons.inbox_rounded), text: 'Projetos'),
              Tab(icon: Icon(Icons.group_rounded), text: 'Solicitantes'),
              Tab(icon: Icon(Icons.engineering_rounded), text: 'Responsável técnico'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(children: [
              SingleChildScrollView(child: _ProjectsList(user: user, asEngineer: true)),
              _RequestersTab(user: user),
              _EngineerTab(user: user),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _RequestersTab extends StatelessWidget {
  final UserModel user;
  const _RequestersTab({required this.user});

  Future<void> _create(BuildContext context) async {
    final name = TextEditingController();
    final email = TextEditingController();
    final phone = TextEditingController();
    final pass = TextEditingController();
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Novo solicitante'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'E-mail (login)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: phone, decoration: const InputDecoration(labelText: 'Telefone', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(
                  controller: pass,
                  decoration: const InputDecoration(labelText: 'Senha inicial (mín. 6)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              const Text('Ele verá só o módulo de homologação. Você pode liberar o CRM depois.', style: TextStyle(fontSize: 12)),
            ]),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setD(() => busy = true);
                      try {
                        await HomologationRepository.instance.createRequester(
                          companyId: user.effectiveCompanyId,
                          name: name.text,
                          email: email.text,
                          password: pass.text,
                          phone: phone.text,
                        );
                        if (c.mounted) Navigator.pop(c);
                        if (context.mounted) snack(context, 'Solicitante criado. Envie o e-mail e a senha para ele.');
                      } catch (e) {
                        setD(() => busy = false);
                        if (context.mounted) snack(context, '$e'.replaceAll('Exception: ', ''), error: true);
                      }
                    },
              child: Text(busy ? 'Criando…' : 'Criar login'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final repo = HomologationRepository.instance;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('Logins de quem envia projetos para você. Os custos ficam na sua conta.',
                style: AppTheme.font(fontSize: 13, color: p.textSec)),
          ),
          FilledButton.icon(
            onPressed: () => _create(context),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Novo solicitante'),
          ),
        ]),
        const SizedBox(height: 12),
        StreamBuilder<List<UserModel>>(
          stream: repo.requestersStream(user.effectiveCompanyId),
          builder: (context, s) {
            final list = s.data ?? const <UserModel>[];
            if (s.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (list.isEmpty) {
              return const _Message(
                  icon: Icons.group_add_rounded,
                  title: 'Nenhum solicitante',
                  text: 'Usuários do seu CRM também podem enviar projetos pelo menu Homologação.');
            }
            return Column(children: [
              for (final u in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: HomologCard(
                    child: Row(children: [
                      CircleAvatar(child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase())),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(u.name, style: AppTheme.font(fontSize: 14, fontWeight: FontWeight.w700, color: p.text)),
                          Text('${u.email}${u.isActive ? '' : ' • bloqueado'}',
                              style: AppTheme.font(fontSize: 12, color: p.textSec)),
                        ]),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) async {
                          try {
                            if (v == 'crm') await repo.setRequesterCrmAccess(u, true);
                            if (v == 'block') await repo.setRequesterStatus(u, !u.isActive);
                          } catch (e) {
                            if (context.mounted) snack(context, 'Erro: $e', error: true);
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'crm', child: Text('Liberar o CRM completo')),
                          PopupMenuItem(value: 'block', child: Text(u.isActive ? 'Bloquear acesso' : 'Desbloquear')),
                        ],
                      ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ]),
    );
  }
}

class _EngineerTab extends StatefulWidget {
  final UserModel user;
  const _EngineerTab({required this.user});
  @override
  State<_EngineerTab> createState() => _EngineerTabState();
}

class _EngineerTabState extends State<_EngineerTab> {
  final _repo = HomologationRepository.instance;
  EngineerProfile? _e;
  final _c = <String, TextEditingController>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _repo.getEngineer(widget.user.effectiveCompanyId).then((e) {
      if (!mounted) return;
      final m = e.toMap();
      for (final k in m.keys) {
        _c[k] = TextEditingController(text: '${m[k]}');
      }
      setState(() => _e = e);
    });
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _f(String k, String label, {double width = 300}) => SizedBox(
        width: width,
        child: TextField(
          controller: _c[k],
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
        ),
      );

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final m = {for (final e in _c.entries) e.key: e.value.text.trim()};
      await _repo.saveEngineer(widget.user.effectiveCompanyId, EngineerProfile.fromMap(m));
      if (mounted) snack(context, 'Dados salvos. Eles vão no carimbo e nos documentos.');
    } catch (e) {
      if (mounted) snack(context, 'Erro ao salvar: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logo() async {
    final files = await FileUploadGuard.pickValidatedFiles(context, imagesOnly: true);
    if (files.isEmpty) return;
    setState(() => _saving = true);
    try {
      final f = files.first;
      final url = await _repo.uploadEngineerLogo(widget.user.effectiveCompanyId, f.bytes, f.extension == 'png' ? 'png' : 'jpg');
      _c['logoUrl']!.text = url;
      await _save();
    } catch (e) {
      if (mounted) snack(context, 'Erro no logo: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_e == null) return const Center(child: CircularProgressIndicator());
    final p = MonPalette(context);
    final title = _c['title']!.text;
    return SingleChildScrollView(
      child: HomologCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Responsável técnico', icon: Icons.engineering_rounded,
              subtitle: 'Aparece no carimbo da prancha, no memorial, no formulário e na procuração'),
          Wrap(spacing: 12, runSpacing: 14, children: [
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<String>(
                initialValue: title == 'tecnico' ? 'tecnico' : 'engenheiro',
                decoration: const InputDecoration(labelText: 'Título', isDense: true, border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'engenheiro', child: Text('Engenheiro (CREA → ART)')),
                  DropdownMenuItem(value: 'tecnico', child: Text('Técnico industrial (CRT → TRT)')),
                ],
                onChanged: (v) => setState(() {
                  _c['title']!.text = v ?? 'engenheiro';
                  if (_c['council']!.text.isEmpty || _c['council']!.text.startsWith('CR')) {
                    _c['council']!.text = v == 'tecnico' ? 'CRT-05' : 'CREA-MT';
                  }
                }),
              ),
            ),
            _f('name', 'Nome completo'),
            _f('council', 'Conselho (ex.: CREA-MT, CRT-05)', width: 220),
            _f('registry', 'Nº do registro', width: 200),
            _f('rnp', 'RNP (opcional)', width: 200),
            _f('cpf', 'CPF', width: 200),
            _f('email', 'E-mail'),
            _f('phone', 'Telefone', width: 200),
          ]),
          const SizedBox(height: 20),
          const SectionTitle('Empresa', icon: Icons.business_rounded),
          Wrap(spacing: 12, runSpacing: 14, children: [
            _f('companyName', 'Nome da empresa'),
            _f('companyCnpj', 'CNPJ', width: 220),
            _f('companyAddress', 'Endereço', width: 420),
            _f('city', 'Cidade-UF', width: 200),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            if (_c['logoUrl']!.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Image.network(_c['logoUrl']!.text, height: 44, errorBuilder: (_, __, ___) => const SizedBox()),
              ),
            OutlinedButton.icon(
              onPressed: _saving ? null : _logo,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Logo do carimbo'),
            ),
          ]),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_rounded),
            label: Text(_saving ? 'Salvando…' : 'Salvar'),
          ),
          const SizedBox(height: 8),
          Text('A ${title == 'tecnico' ? 'TRT' : 'ART'} é emitida por você no site do conselho. O TAOS gera a ficha com os dados prontos.',
              style: AppTheme.font(fontSize: 12, color: p.muted)),
        ]),
      ),
    );
  }
}
