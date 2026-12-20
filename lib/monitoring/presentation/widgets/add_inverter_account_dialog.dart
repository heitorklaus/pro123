import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../data/repositories/monitoring_repository.dart';
import '../../domain/models/monitoring_models.dart';
import 'brand_logo.dart';
import 'monitoring_ui.dart';

/// Cadastro de uma conta de portal (cliente ou instalador). O login é testado
/// no fabricante antes de salvar; as usinas da conta são importadas na hora.
class AddInverterAccountDialog extends StatefulWidget {
  final MonitoringRepository repository;
  const AddInverterAccountDialog({super.key, required this.repository});

  static Future<int?> show(BuildContext context, MonitoringRepository repository) => showDialog<int>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AddInverterAccountDialog(repository: repository),
      );

  @override
  State<AddInverterAccountDialog> createState() => _AddInverterAccountDialogState();
}

class _AddInverterAccountDialogState extends State<AddInverterAccountDialog> {
  InverterBrand? _brand;
  final _label = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final Map<String, TextEditingController> _extra = {};
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_label, _user, _pass, ..._extra.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _selectBrand(InverterBrand b) {
    setState(() {
      _brand = b;
      _error = null;
      for (final c in _extra.values) {
        c.dispose();
      }
      _extra
        ..clear()
        ..addEntries(b.extraFields.map((f) => MapEntry(f.key, TextEditingController())));
    });
  }

  Future<void> _submit() async {
    final brand = _brand;
    if (brand == null) return;
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Informe usuário e senha.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final count = await widget.repository.createAccount(
        brand: brand,
        label: _label.text.trim(),
        username: _user.text.trim(),
        password: _pass.text,
        extra: {for (final e in _extra.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()},
      );
      if (mounted) Navigator.of(context).pop(count);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Dialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                const Icon(Icons.solar_power_rounded, color: AppColors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Adicionar conta de inversor',
                      style: AppTheme.font(fontSize: 18, fontWeight: FontWeight.w800, color: p.text)),
                ),
                IconButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: p.muted),
                ),
              ]),
              const SizedBox(height: 4),
              Text(
                'Pode ser o login do cliente ou a sua conta de instalador: todas as usinas da conta são importadas.',
                style: AppTheme.font(fontSize: 13, color: p.textSec),
              ),
              const SizedBox(height: 18),
              Text('1. Marca do inversor',
                  style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final b in InverterBrand.values)
                    _BrandOption(
                      brand: b,
                      selected: _brand == b,
                      onTap: b.comingSoon || _saving ? null : () => _selectBrand(b),
                    ),
                ],
              ),
              if (_brand != null) ...[
                const SizedBox(height: 20),
                Text('2. Acesso ao ${_brand!.portal}',
                    style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.info),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_brand!.helpText, style: AppTheme.font(fontSize: 12, color: p.textSec))),
                  ]),
                ),
                if (_ApiGuide.of(_brand!) case final guide?) ...[
                  const SizedBox(height: 10),
                  guide,
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _label,
                  enabled: !_saving,
                  decoration: monInput(context, 'Apelido da conta (opcional)', hint: 'Ex.: Conta instalador, Fazenda Boa Vista'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _user,
                  enabled: !_saving,
                  autocorrect: false,
                  decoration: monInput(context, _brand!.usernameLabel),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pass,
                  enabled: !_saving,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  onSubmitted: (_) => _submit(),
                  decoration: monInput(
                    context,
                    _brand!.passwordLabel,
                    suffix: IconButton(
                      icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                for (final f in _brand!.extraFields) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _extra[f.key],
                    enabled: !_saving,
                    decoration: monInput(context, f.label, hint: f.hint),
                  ),
                ],
                const SizedBox(height: 10),
                Row(children: [
                  Icon(Icons.lock_rounded, size: 14, color: p.muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('A senha é criptografada no servidor e nunca fica visível no CRM.',
                        style: AppTheme.font(fontSize: 11, color: p.muted)),
                  ),
                ]),
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(_error!, style: AppTheme.font(fontSize: 12, color: AppColors.error)),
                ),
              ],
              const SizedBox(height: 20),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('CANCELAR'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _brand == null || _saving ? null : _submit,
                  icon: _saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.link_rounded, size: 18),
                  label: Text(_saving ? 'TESTANDO LOGIN...' : 'CONECTAR E IMPORTAR USINAS'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandOption extends StatelessWidget {
  final InverterBrand brand;
  final bool selected;
  final VoidCallback? onTap;
  const _BrandOption({required this.brand, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    final disabled = brand.comingSoon;
    return Opacity(
      opacity: disabled ? 0.45 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 116,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? brand.color.withValues(alpha: 0.12) : p.input,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? brand.color : p.border, width: selected ? 2 : 1),
          ),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              BrandLogo(brand, size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: Text(brand.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.font(
                        fontSize: 14, fontWeight: FontWeight.w800, color: selected ? brand.color : p.text)),
              ),
            ]),
            const SizedBox(height: 2),
            Text(disabled ? 'em breve' : brand.portal,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.font(fontSize: 10, color: p.muted)),
          ]),
        ),
      ),
    );
  }
}

/// Passo a passo para liberar a API de uma marca (uma vez por conta).
class _ApiGuide extends StatelessWidget {
  final InverterBrand brand;
  final String title;
  final String subtitle;
  final List<String> steps;
  final List<(IconData, String, String)> links;

  /// Print opcional por passo (índice do passo › asset).
  final Map<int, String> images;
  const _ApiGuide({
    required this.brand,
    required this.title,
    required this.subtitle,
    required this.steps,
    required this.links,
    this.images = const {},
  });

  /// Guia da marca, ou null se ela não precisa de liberação.
  static _ApiGuide? of(InverterBrand b) {
    switch (b) {
      case InverterBrand.solis:
        return const _ApiGuide(
          brand: InverterBrand.solis,
          title: 'Como liberar a API da Solis (uma vez por conta)',
          subtitle: 'Com a conta de instalador liberada, uma única chave traz todas as usinas dela. Não é preciso pedir por cliente.',
          steps: [
            'Entre (ou crie uma conta grátis) no Service Center da Solis e abra "Submit a ticket". '
                'Em ① escolha "Service Support Request" e em ② coloque uma referência (ex.: TAOS CRM - API) e "N/A" no Plant ID.',
            'Preencha: ① Product Type "Monitoring Platform" › "Solis Cloud Web", ② Country "Brazil", '
                '③ Tickets Type "API Request - Installer" (ou "API Request - System Owner" se for a conta do cliente), '
                '④ API Account Email = e-mail da sua conta SolisCloud e ⑤ as três permissões como "No".',
            'Na descrição, escreva em inglês que é para monitoramento somente leitura no seu CRM e envie. '
                'A Solis responde por e-mail, de 1 dia a algumas semanas.',
            'Aprovado: saia e entre de novo na SolisCloud › Conta › Configurações básicas › Gerenciamento de API › Ativar. '
                'Copie o KeyId e o KeySecret e cole nos campos abaixo.',
          ],
          images: {
            0: 'assets/images/guides/solis/1_ticket.jpg',
            1: 'assets/images/guides/solis/2_campos.jpg',
          },
          links: [
            (Icons.support_agent_rounded, 'Abrir ticket na Solis',
                'https://solis-service.solisinverters.com/en/support/tickets/new?ticket_form=service_support_request'),
            (Icons.open_in_new_rounded, 'Abrir SolisCloud', 'https://www.soliscloud.com/'),
          ],
        );
      case InverterBrand.growatt:
        return const _ApiGuide(
          brand: InverterBrand.growatt,
          title: 'Como gerar o API token da Growatt (uma vez por conta)',
          subtitle: 'A Growatt bloqueia o acesso pelo login do app; o token oficial é gerado na hora, '
              'sem pedido por e-mail. Com a conta de instalador, todas as usinas entram de uma vez.',
          steps: [
            'Entre no ShineServer pelo computador (server.growatt.com) com a sua conta e abra qualquer usina.',
            'No topo, clique em ① Setting. A aba ② Account Management abre sozinha.',
            'Role até "API Secret Key token" e clique em ① Open. Copie o token que aparecer (é um texto longo) e clique em Save.',
            'Aqui embaixo, informe o seu usuário do ShineServer e cole o token no segundo campo. O servidor pode ficar vazio.',
          ],
          images: {
            1: 'assets/images/guides/growatt/1_setting.jpg',
            2: 'assets/images/guides/growatt/2_token.jpg',
          },
          links: [
            (Icons.open_in_new_rounded, 'Abrir ShineServer', 'https://server.growatt.com/'),
          ],
        );
      case InverterBrand.huawei:
        return const _ApiGuide(
          brand: InverterBrand.huawei,
          title: 'Como criar o usuário de API no FusionSolar (uma vez por empresa)',
          subtitle: 'O login normal do app não funciona aqui: a Huawei exige um usuário de API próprio. '
              'Com ele, todas as usinas da empresa (inclusive as futuras) entram de uma vez. Leva 2 minutos.',
          steps: [
            'Entre no FusionSolar pelo computador com a conta de instalador (administrador da empresa). Contas do Brasil ficam em la5.fusionsolar.huawei.com.',
            'No menu do topo, passe o mouse em Mais › Sistema e clique em Gerenciamento de empresa.',
            'Abra a aba "Gestão de API" e clique em Criar.',
            'Preencha: ① um nome de usuário novo (ex.: taoscrm_api), uma senha nova só para a API, a Conta associada (seu usuário de instalador) e uma data de vencimento distante (ex.: daqui a 5 anos). '
                '② Marque a empresa inteira na árvore, ③ clique na seta » para enviá-la à "Empresa selecionada" e ④ ligue "APIs básicas".',
            'Clique em OK. No aviso "Antes de fornecer a conta Northbound…", clique em OK de novo. O usuário aparece na lista com o estado "Ligar".',
            'Cole aqui embaixo esse usuário e essa senha de API e deixe o campo Servidor vazio. Se der "senha inválida" logo após criar, espere 3 a 5 minutos e tente de novo.',
          ],
          images: {
            1: 'assets/images/guides/huawei/1_menu.jpg',
            2: 'assets/images/guides/huawei/2_gestao_api.jpg',
            3: 'assets/images/guides/huawei/3_formulario.jpg',
          },
          links: [
            (Icons.open_in_new_rounded, 'Abrir FusionSolar', 'https://la5.fusionsolar.huawei.com/'),
          ],
        );
      case InverterBrand.apsystems:
        return const _ApiGuide(
          brand: InverterBrand.apsystems,
          title: 'Como liberar a OpenAPI da APsystems (uma vez por conta)',
          subtitle: 'Com a chave de instalador, todos os sistemas da sua conta EMA entram de uma vez. A APsystems pode cobrar conforme o volume de acessos.',
          steps: [
            'Envie um e-mail ao suporte da APsystems pedindo uma conta OpenAPI de instalador, com: quem você é (empresa e usuário EMA), por que quer a API e o que fará com os dados (monitoramento somente leitura no seu CRM).',
            'Aprovado, a APsystems responde por e-mail com o App Id e o App Secret.',
            'Cole o App Id e o App Secret nos campos abaixo. Se a chave for de usuário final (não de instalador), informe também o ID do sistema (SID), que aparece no EMA.',
          ],
          links: [
            (Icons.open_in_new_rounded, 'Abrir EMA', 'https://www.apsystemsema.com/'),
          ],
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
          const SizedBox(height: 4),
          Text(subtitle, style: AppTheme.font(fontSize: 12, color: p.textSec)),
          const SizedBox(height: 10),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: brand.color.withValues(alpha: 0.15), shape: BoxShape.circle),
                  child: Text('${i + 1}',
                      style: AppTheme.font(fontSize: 11, fontWeight: FontWeight.w800, color: brand.color)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(steps[i], style: AppTheme.font(fontSize: 12, color: p.textSec)),
                    if (images[i] case final img?) ...[
                      const SizedBox(height: 8),
                      _GuideImage(asset: img),
                    ],
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (icon, label, url) in links)
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
                icon: Icon(icon, size: 16),
                label: Text(label),
              ),
          ]),
        ],
      ),
    );
  }
}

/// Print do passo a passo; clique para ampliar.
class _GuideImage extends StatelessWidget {
  final String asset;
  const _GuideImage({required this.asset});

  @override
  Widget build(BuildContext context) {
    final p = MonPalette(context);
    return MouseRegion(
      cursor: SystemMouseCursors.zoomIn,
      child: GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => Dialog(
            insetPadding: const EdgeInsets.all(24),
            clipBehavior: Clip.antiAlias,
            child: GestureDetector(
              onTap: () => Navigator.of(ctx).pop(),
              child: InteractiveViewer(maxScale: 4, child: Image.asset(asset, fit: BoxFit.contain)),
            ),
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            Image.asset(asset, fit: BoxFit.fitWidth, width: double.infinity),
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.zoom_in_rounded, size: 14, color: Colors.white),
                  SizedBox(width: 3),
                  Text('ampliar', style: TextStyle(fontSize: 11, color: Colors.white)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
